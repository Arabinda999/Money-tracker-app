import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/loans/loan_delete_service.dart';
import 'package:dhan_diary/features/reminders/reminder_notifications.dart';

import 'db_helper.dart';

class _RecordingScheduler extends NoopReminderScheduler {
  List<Reminder> lastRows = const [];
  int syncs = 0;

  @override
  Future<void> sync(
    List<Reminder> reminders, {
    required bool privacy,
    required bool notificationsEnabled,
    DateTime? now,
  }) async {
    syncs++;
    lastRows = List.of(reminders);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late LoanRepository repo;
  late Directory tempDir;
  late _RecordingScheduler scheduler;
  late LoanDeleteService service;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    repo = LoanRepository(db);
    tempDir = await Directory.systemTemp.createTemp('loan-delete-test-');
    scheduler = _RecordingScheduler();
    service = LoanDeleteService(
      db: db,
      repo: repo,
      onRemindersChanged: () async {
        final rows = await ReminderRepository(db).allOnce();
        await scheduler.sync(rows, privacy: false, notificationsEnabled: true);
      },
    );
  });

  tearDown(() async {
    await db.close();
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<int> seedLoan({bool account = true}) => repo.createLoan(
        name: 'ICICI Personal',
        type: LoanType.personal,
        principalMinor: 5000000,
        annualRatePct: 11.5,
        rateKind: RateKind.reducing,
        tenureMonths: 24,
        startDate: DateTime(2026, 1, 10),
        dueDay: 10,
        accountId: account ? 1 : null,
      );

  Future<String> writeAttachment(int loanId, String name) async {
    final file = File('${tempDir.path}/$name');
    await file.writeAsBytes([1, 2, 3, 4, 5], flush: true);
    await db.into(db.attachments).insert(AttachmentsCompanion.insert(
          loanId: Value(loanId),
          filePath: file.path,
          kind: const Value(3),
          label: const Value('Scanned loan document'),
          createdAt: 1,
        ));
    return file.path;
  }

  test('preview lists every linked thing that will be removed', () async {
    final id = await seedLoan();
    await repo.markPaid(id, 1);
    await repo.applyPrepay(id, 100000);
    await writeAttachment(id, 'doc.enc');
    await ReminderRepository(db).create(
      title: 'ICICI EMI',
      kind: ReminderKind.loanEmi,
      dueDate: DateTime(2026, 2, 10),
      linkType: 'loan',
      linkId: id,
    );

    final p = await service.preview(id);
    expect(p, isNotNull);
    expect(p!.loan.name, 'ICICI Personal');
    expect(p.incomplete, isFalse);
    expect(p.installmentCount, 24);
    expect(p.attachmentCount, 1);
    expect(p.reminderCount, 1);
    expect(p.chargeRecordCount, 1);
    expect(p.transactionCount, 2); // EMI expense + prepayment expense
  });

  test('delete removes files, cancels alarms off the loan, undo restores all',
      () async {
    final id = await seedLoan();
    await repo.markPaid(id, 1);
    final path = await writeAttachment(id, 'doc.enc');
    final reminders = ReminderRepository(db);
    await reminders.create(
      title: 'ICICI EMI',
      kind: ReminderKind.loanEmi,
      dueDate: DateTime(2026, 2, 10),
      linkType: 'loan',
      linkId: id,
    );
    final otherId = await reminders.create(
      title: 'Rent',
      kind: ReminderKind.rent,
      dueDate: DateTime(2026, 2, 5),
    );

    final payload = await service.delete(id);
    expect(payload, isNotNull);
    // Visible encrypted blob is gone (quarantined), DB rows are gone.
    expect(File(path).existsSync(), isFalse);
    expect(File('$path.deleted').existsSync(), isTrue);
    expect(await db.select(db.attachments).get(), isEmpty);
    expect(await db.select(db.reminders).get(), hasLength(1));
    // Scheduled alarms re-synced without the deleted loan's reminder.
    expect(scheduler.syncs, 1);
    expect(scheduler.lastRows.map((r) => r.id), [otherId]);

    // Undo: file is back at its original path and all links restored.
    await service.undo(payload!);
    expect(File(path).existsSync(), isTrue);
    expect(File('$path.deleted').existsSync(), isFalse);
    expect(await db.select(db.attachments).get(), hasLength(1));
    expect(await db.select(db.reminders).get(), hasLength(2));
    expect(await repo.loansOnce(), hasLength(1));
    expect(await repo.installmentsOnce(id), hasLength(24));
    expect(scheduler.syncs, 2);
    expect(scheduler.lastRows, hasLength(2));
  });

  test('purge after undo window permanently deletes tombstone + blob',
      () async {
    final id = await seedLoan();
    final path = await writeAttachment(id, 'doc.enc');
    final payload = await service.delete(id);
    expect(payload, isNotNull);

    final purged = await service.purge(id);
    expect(purged, isTrue);
    expect(await repo.deletedLoanById(id), isNull);
    expect(File(path).existsSync(), isFalse);
    expect(File('$path.deleted').existsSync(), isFalse);
    // Undo after purge fails loudly instead of half-restoring.
    await expectLater(service.undo(payload!), throwsStateError);
  });

  test('purgeStale removes tombstones older than 30 days only', () async {
    final oldId = await seedLoan();
    await writeAttachment(oldId, 'old.enc');
    final now = DateTime(2026, 12, 19, 10);
    await service.delete(oldId, now: now.subtract(const Duration(days: 31)));
    final freshId = await repo.createLoan(
      name: 'Fresh',
      type: LoanType.personal,
      principalMinor: 1000000,
      annualRatePct: 10,
      rateKind: RateKind.reducing,
      tenureMonths: 6,
      startDate: DateTime(2026, 6, 1),
      dueDay: 5,
    );
    await service.delete(freshId, now: now.subtract(const Duration(days: 1)));

    final purged = await service.purgeStale(now: now);
    expect(purged, 1);
    expect(await repo.deletedLoanById(oldId), isNull);
    expect(await repo.deletedLoanById(freshId), isNotNull);
  });
}
