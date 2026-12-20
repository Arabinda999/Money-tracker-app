import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';

import 'db_helper.dart';

/// Phase 5 loan repository: schedule generation on create/edit, mark-paid
/// (with expense side-effects), prepayment application and delete/restore.
void main() {
  late AppDatabase db;
  late LoanRepository repo;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    repo = LoanRepository(db);
  });

  tearDown(() => db.close());

  /// ₹1,00,000 @ 12% reducing, 12 months, starting this month, due on 5th.
  Future<int> seedLoan({int? accountId, String name = 'HDFC Personal'}) =>
      repo.createLoan(
        name: name,
        type: LoanType.personal,
        principalMinor: 10000000,
        annualRatePct: 12,
        rateKind: RateKind.reducing,
        tenureMonths: 12,
        startDate: DateTime.now(),
        dueDay: 5,
        accountId: accountId,
      );

  test('create auto-computes the EMI and writes a full schedule', () async {
    final id = await seedLoan();
    final loan = (await repo.loanById(id))!;
    // Bank EMI for 1L @ 12%/12m → ₹8,884.88, rounded half-up to ₹8,885.
    expect(loan.emiMinor, 888500);

    final rows = await repo.installmentsOnce(id);
    expect(rows, hasLength(12));
    expect(rows.map((r) => r.seq), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]);
    // First EMI is due on the 5th of NEXT month (loan taken this month).
    final now = DateTime.now();
    final nextY = now.month == 12 ? now.year + 1 : now.year;
    final nextM = now.month == 12 ? 1 : now.month + 1;
    expect(rows.first.dueDate,
        '$nextY-${nextM.toString().padLeft(2, '0')}-05');
    // Principal parts sum to the principal; interest shrinks.
    expect(rows.fold<int>(0, (s, r) => s + r.principalPartMinor), 10000000);
    expect(rows.first.interestPartMinor,
        greaterThan(rows.last.interestPartMinor));
  });

  test('summaryOnce derives outstanding, paid counts and next EMI',
      () async {
    final id = await seedLoan(accountId: 1);
    await repo.markPaid(id, 1);

    final loan = (await repo.loanById(id))!;
    final s = await repo.summaryOnce(loan);
    expect(s.paidCount, 1);
    expect(s.totalCount, 12);
    expect(s.paidAmountMinor, loan.emiMinor);
    expect(s.nextInstallment!.seq, 2);
    // Outstanding = 100000 − (first principal part).
    final rows = await repo.installmentsOnce(id);
    expect(
      s.outstandingMinor,
      10000000 - rows.first.principalPartMinor,
    );
  });

  test('markPaid records an expense transaction against the EMI category',
      () async {
    final id = await seedLoan(accountId: 1);
    // No "EMI & Loans" category in the fresh db → uncategorised, still recorded.
    await repo.markPaid(id, 1);
    var txs = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id)))
        .get();
    expect(txs, hasLength(1));
    expect(txs.single.kind, TxKind.expense);
    expect(txs.single.accountId, 1);
    expect(txs.single.categoryId, isNull);

    // With the preset category present it is picked up.
    final emiCat = await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            name: 'EMI & Loans',
            kind: CategoryKind.expense,
            emoji: '🏦',
            colorValue: 0xFF546E7A,
          ),
        );
    await repo.markPaid(id, 2);
    txs = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id) & t.categoryId.equals(emiCat)))
        .get();
    expect(txs, hasLength(1));

    // The installments are paid and dated today.
    final rows = await repo.installmentsOnce(id);
    expect(rows[0].status, InstallmentStatus.paid);
    expect(rows[1].status, InstallmentStatus.paid);
    expect(rows[0].paidOn, isNotNull);
  });

  test('markPaid with extra regenerates the tail and closes at the end',
      () async {
    final id = await seedLoan(accountId: null); // no tx side-effect
    final loan = (await repo.loanById(id))!;

    // Pay the whole remaining balance as an extra with the first EMI.
    await repo.markPaid(id, 1, extraMinor: 10000000);

    final rows = await repo.installmentsOnce(id);
    expect(rows, hasLength(1)); // the tail vanished
    expect(rows.single.status, InstallmentStatus.paid);
    expect(rows.single.extraPaidMinor, 10000000);
    final closed = (await repo.loanById(id))!;
    expect(closed.status, LoanStatus.closed);
    expect(closed.emiMinor, loan.emiMinor); // untouched
  });

  test('applyPrepay records the extra on the next row and shortens the tail',
      () async {
    final id = await seedLoan();
    final before = await repo.installmentsOnce(id);

    await repo.applyPrepay(id, 2000000); // ₹20,000 extra with EMI #1

    final after = await repo.installmentsOnce(id);
    expect(after, hasLength(lessThan(before.length)));
    expect(after.first.seq, 1);
    expect(after.first.extraPaidMinor, 2000000);
    expect(after.first.status, InstallmentStatus.upcoming);
    // Principal parts of the new tail still sum to the full principal.
    expect(
      after.fold<int>(0, (s, r) => s + r.principalPartMinor + r.extraPaidMinor),
      10000000,
    );
  });

  test('updateLoan rewrites the unpaid tail and keeps paid history',
      () async {
    final id = await seedLoan();
    await repo.markPaid(id, 1);

    await repo.updateLoan(
      (await repo.loanById(id))!,
      name: 'HDFC Personal',
      type: LoanType.personal,
      principalMinor: 10000000,
      annualRatePct: 9, // cheaper rate
      rateKind: RateKind.reducing,
      tenureMonths: 12,
      startDate: DateTime.now(),
      dueDay: 5,
    );

    final rows = await repo.installmentsOnce(id);
    expect(rows.first.status, InstallmentStatus.paid); // history intact
    expect(rows, hasLength(12));
    // The regen starting balance was outstanding (100000 − first principal),
    // so the whole loan still settles exactly.
    final principalAfterFirst =
        rows.fold<int>(0, (s, r) => s + r.principalPartMinor + r.extraPaidMinor) -
            rows.first.principalPartMinor -
            rows.first.extraPaidMinor;
    final loan = (await repo.loanById(id))!;
    expect(
      loan.principalMinor -
          rows.first.principalPartMinor -
          rows.first.extraPaidMinor,
      principalAfterFirst,
    );
    // New EMI reflects 9%.
    expect(loan.emiMinor, lessThan(888488));
  });

  test('applyPrepay records history, books an expense and can lower the EMI',
      () async {
    final id = await seedLoan(accountId: 1);
    final loan0 = (await repo.loanById(id))!;

    await repo.applyPrepay(id, 2000000,
        mode: PrepayMode.reduceEmi, chargesPct: 2);

    final records = await repo.prepaymentsOnce(id);
    expect(records, hasLength(1));
    expect(records.single.amountMinor, 2000000);
    expect(records.single.chargesMinor, 40000);
    expect(records.single.gstMinor, 7200);
    expect(records.single.mode, PrepayMode.reduceEmi);

    final loan1 = (await repo.loanById(id))!;
    expect(loan1.emiMinor, lessThan(loan0.emiMinor));

    final txs = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id)))
        .get();
    expect(txs, hasLength(1));
    expect(txs.single.kind, TxKind.expense);
    expect(txs.single.amountMinor, 2000000 + 40000 + 7200);
  });

  test('undoMarkPaid reverses the status, expense and regenerated tail',
      () async {
    final id = await seedLoan(accountId: 1);
    final before = await repo.installmentsOnce(id);

    await repo.markPaid(id, 1);
    expect((await repo.installmentsOnce(id)).first.status,
        InstallmentStatus.paid);

    await repo.undoMarkPaid(id, 1);
    final after = await repo.installmentsOnce(id);
    expect(after.first.status, InstallmentStatus.upcoming);
    expect(after.first.paidOn, isNull);
    expect(after, hasLength(before.length));
    expect(
      after.fold<int>(0, (s, r) => s + r.principalPartMinor),
      10000000,
    );
    final txs = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id)))
        .get();
    expect(txs, isEmpty);
    expect((await repo.loanById(id))!.status, LoanStatus.active);
  });

  test('deleteLoan soft-deletes, cascades and restore brings all back',
      () async {
    final id = await seedLoan(accountId: 1);
    await repo.markPaid(id, 1); // creates a linked EMI expense
    await repo.applyPrepay(id, 200000); // creates prepayment + expense
    await db.into(db.attachments).insert(AttachmentsCompanion.insert(
          loanId: Value(id),
          filePath: '/tmp/fake-encrypted-doc.enc',
          kind: const Value(3),
          label: const Value('Scanned loan document'),
          createdAt: 1,
        ));
    await db.into(db.reminders).insert(RemindersCompanion.insert(
          title: 'EMI reminder',
          kind: ReminderKind.loanEmi,
          linkType: const Value('loan'),
          linkId: Value(id),
          dueDate: '2026-12-05',
          createdAt: 1,
        ));
    final beforeRows = await repo.installmentsOnce(id);
    final beforePrepay = await repo.prepaymentsOnce(id);
    final beforeTx = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id) & t.deletedAt.isNull()))
        .get();
    expect(beforeTx, hasLength(2));

    final payload = await repo.deleteLoan(id);
    expect(payload, isNotNull);
    expect(payload!.transactionsDeleted, isFalse);
    expect(payload.installments, hasLength(beforeRows.length));
    expect(await repo.loanById(id), isNull); // hidden immediately
    expect(await repo.loansOnce(), isEmpty);
    expect(await repo.installmentsOnce(id), isEmpty);
    expect(await repo.prepaymentsOnce(id), isEmpty);
    expect(await (db.select(db.attachments)).get(), isEmpty);
    expect(await (db.select(db.reminders)).get(), isEmpty);
    // Kept expenses stay in history, unlinked from the deleted loan.
    final kept = await (db.select(db.transactions)
          ..where((t) => t.deletedAt.isNull()))
        .get();
    expect(kept, hasLength(2));
    expect(kept.every((t) => t.loanId == null), isTrue);
    // Tombstone is still there for sync/undo.
    expect(await repo.deletedLoanById(id), isNotNull);

    final restored = await repo.restoreLoan(payload);
    expect(restored, isTrue);
    expect(await repo.loansOnce(), hasLength(1));
    expect(await repo.installmentsOnce(id), hasLength(beforeRows.length));
    expect(await repo.prepaymentsOnce(id), hasLength(beforePrepay.length));
    expect(await (db.select(db.attachments)).get(), hasLength(1));
    expect(await (db.select(db.reminders)).get(), hasLength(1));
    final relinked = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id) & t.deletedAt.isNull()))
        .get();
    expect(relinked, hasLength(2));
  });

  test('deleteLinkedTransactions soft-deletes them; undo revives them',
      () async {
    final id = await seedLoan(accountId: 1);
    await repo.markPaid(id, 1);
    final payload = await repo.deleteLoan(id, deleteLinkedTransactions: true);
    expect(payload!.transactionsDeleted, isTrue);
    // Still present as tombstones, hidden by deleted_at.
    final all = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id)))
        .get();
    expect(all, hasLength(1));
    expect(all.single.deletedAt, isNotNull);
    expect(await repo.loansOnce(), isEmpty);

    await repo.restoreLoan(payload);
    final revived = await (db.select(db.transactions)
          ..where((t) => t.loanId.equals(id)))
        .get();
    expect(revived, hasLength(1));
    expect(revived.single.deletedAt, isNull);
  });

  test('broken loan (no schedule) can be deleted and its schedule repaired',
      () async {
    final brokenId = await db.into(db.loans).insert(LoansCompanion.insert(
          name: 'Broken ICICI',
          type: LoanType.personal,
          principalMinor: 5000000,
          annualRatePct: const Value(11.5),
          rateKind: const Value(RateKind.reducing),
          tenureMonths: 24,
          emiMinor: const Value(235000),
          startDate: '2026-01-10',
          dueDay: const Value(10),
          createdAt: 1,
        ));
    final broken = (await repo.loanById(brokenId))!;
    final summary = await repo.summaryOnce(broken);
    expect(summary.incomplete, isTrue);
    expect(summary.totalCount, 0);
    expect(summary.allPaid, isFalse);

    // Broken loan is deletable even with zero installments.
    final payload = await repo.deleteLoan(brokenId);
    expect(payload, isNotNull);
    expect(payload!.installments, isEmpty);
    expect(await repo.loansOnce(), isEmpty);
    await repo.restoreLoan(payload);
    expect((await repo.loansOnce()).single.name, 'Broken ICICI');

    // Fix path: saving the editor calls updateLoan -> rebuilds schedule.
    await repo.updateLoan(
      (await repo.loanById(brokenId))!,
      name: 'Broken ICICI',
      type: LoanType.personal,
      principalMinor: 5000000,
      annualRatePct: 11.5,
      rateKind: RateKind.reducing,
      tenureMonths: 24,
      startDate: DateTime(2026, 1, 10),
      dueDay: 10,
    );
    final repairedRows = await repo.installmentsOnce(brokenId);
    expect(repairedRows, hasLength(24));
    expect((await repo.loanById(brokenId))!.emiMinor, greaterThan(0));
    final repairedSummary =
        await repo.summaryOnce((await repo.loanById(brokenId))!);
    expect(repairedSummary.incomplete, isFalse);
    expect(repairedSummary.totalCount, 24);
  });

  test('failed delete rolls back every change (no partial delete)', () async {
    final id = await seedLoan(accountId: 1);
    await repo.markPaid(id, 1);
    await db.into(db.attachments).insert(AttachmentsCompanion.insert(
          loanId: Value(id),
          filePath: '/tmp/fake.enc',
          createdAt: 1,
        ));
    await db.customStatement(
      "CREATE TRIGGER fail_attachment_delete BEFORE DELETE ON attachments "
      "BEGIN SELECT RAISE(ABORT, 'forced attachment failure'); END;",
    );
    await expectLater(repo.deleteLoan(id), throwsA(isA<Exception>()));
    // Everything is exactly as before.
    expect(await repo.loansOnce(), hasLength(1));
    expect(await repo.installmentsOnce(id), hasLength(12));
    expect(await (db.select(db.attachments)).get(), hasLength(1));
    expect(await (db.select(db.transactions)).get(), hasLength(1));
    expect(await (db.select(db.prefs)).get(), isEmpty);
    expect((await repo.loansOnce()).single.deletedAt, isNull);
  });

  test('purgeDeletedLoans only removes tombstones older than 30 days',
      () async {
    final id = await seedLoan();
    final now = DateTime(2026, 12, 19, 12);
    await repo.deleteLoan(id, now: now.subtract(const Duration(days: 31)));
    expect(await repo.loansOnce(), isEmpty);
    final purged = await repo.purgeDeletedLoans(now: now);
    expect(purged, [id]);
    expect(await repo.deletedLoanById(id), isNull);

    final id2 = await seedLoan(name: 'Second');
    await repo.deleteLoan(id2, now: now.subtract(const Duration(days: 2)));
    // purge helper default, explicit now 30-day cutoff
    final purged2 = await repo.purgeDeletedLoans(now: now);
    expect(purged2, isEmpty);
    expect(await repo.deletedLoanById(id2), isNotNull);
    expect(await repo.purgeDeletedLoan(id2), isTrue);
    expect(await repo.purgeDeletedLoan(id2), isFalse);
  });

  test('watchLoans emits on writes', () async {
    final stream = repo.watchLoans();
    expect(await stream.first, isEmpty);
    await seedLoan();
    final loans = await stream.first;
    expect(loans, hasLength(1));
    expect(loans.single.name, 'HDFC Personal');
  });
}
