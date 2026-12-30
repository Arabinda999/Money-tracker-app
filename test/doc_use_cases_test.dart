import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/doc_import/attachment_store.dart';
import 'package:dhan_diary/features/doc_import/doc_models.dart';
import 'package:dhan_diary/features/doc_import/doc_use_cases.dart';

import 'db_helper.dart';

class _FakeAttachmentStore extends AttachmentStore {
  final deleted = <String>[];

  _FakeAttachmentStore()
      : super(supportDirectory: () async => Directory.systemTemp);

  @override
  Future<void> delete(String path) async {
    deleted.add(path);
  }
}

/// Scan-to-create: a confirmed [LoanDraft] becomes a real loan in one
/// transaction, duplicates are rejected, and Undo removes every side effect.
void main() {
  late AppDatabase db;
  late LoanRepository repo;
  late _FakeAttachmentStore store;
  late CreateLoanFromScanUseCase useCase;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    repo = LoanRepository(db);
    store = _FakeAttachmentStore();
    useCase = CreateLoanFromScanUseCase(
      db: db,
      repo: repo,
      attachmentStore: store,
    );
  });

  tearDown(() => db.close());

  const attachment = StoredAttachment(
    path: 'C:/fake/scanned-loan.pdf.enc',
    mimeType: 'application/pdf',
    byteSize: 2048,
    fileName: 'scanned-loan.pdf.enc',
  );

  LoanDraft draft({
    String? lender = 'HDFC Personal',
    int? principalMinor = 10000000,
    double? annualRatePct = 12,
    int? tenureMonths = 12,
    int? dueDay = 5,
    DateTime? startDate,
    DateTime? firstEmiDate,
  }) {
    return LoanDraft(
      lender: lender,
      type: LoanType.personal,
      principalMinor: principalMinor,
      annualRatePct: annualRatePct,
      rateKind: RateKind.reducing,
      tenureMonths: tenureMonths,
      dueDay: dueDay,
      startDate: startDate,
      firstEmiDate: firstEmiDate,
      processingFeeMinor: 250000,
      gstMinor: 45000,
      foreclosurePct: 4,
      minPrepayMinor: 500000,
      borrowerName: 'A Borrower',
      accountLast4: '4321',
    );
  }

  Future<List<Loan>> allLoans() => db.select(db.loans).get();

  test('execute creates the loan, schedule and document metadata', () async {
    final id = await useCase.execute(
      draft(startDate: DateTime(2026, 11, 10)),
    );

    final loan = (await repo.loanById(id))!;
    expect(loan.name, 'HDFC Personal');
    expect(loan.type, LoanType.personal);
    expect(loan.principalMinor, 10000000);
    expect(loan.annualRatePct, 12);
    expect(loan.rateKind, RateKind.reducing);
    expect(loan.tenureMonths, 12);
    expect(loan.emiMinor, 888500);
    expect(loan.startDate, '2026-11-10');
    expect(loan.dueDay, 5);
    expect(loan.upfrontChargesMinor, 250000);
    expect(loan.upfrontGstMinor, 45000);
    expect(loan.foreclosureChargesPct, 4);
    expect(loan.minPrepayMinor, 500000);
    expect(
      loan.notes,
      'Borrower: A Borrower\nLoan account ending 4321',
    );

    final rows = await repo.installmentsOnce(id);
    expect(rows, hasLength(12));
    expect(rows.first.dueDate, '2026-12-05');
    expect(rows.last.dueDate, '2027-11-05');
    expect(rows.fold<int>(0, (s, r) => s + r.principalPartMinor),
        10000000);
  });

  test('execute aligns the schedule to a printed first EMI date', () async {
    final id = await useCase.execute(
      draft(
        startDate: DateTime(2026, 11, 10),
        firstEmiDate: DateTime(2026, 12, 15),
        dueDay: 5,
      ),
    );

    final rows = await repo.installmentsOnce(id);
    // The document's "First EMI Date" wins over the start-date derivation.
    expect(rows.first.dueDate, '2026-12-15');
    expect(rows[1].dueDate, '2027-01-15');
    expect(rows.last.dueDate, '2027-11-15');
    // The stored loan start date is still the real disbursal date.
    expect((await repo.loanById(id))!.startDate, '2026-11-10');
  });

  test('first EMI on the 31st clamps to short months', () async {
    final id = await useCase.execute(
      draft(firstEmiDate: DateTime(2026, 1, 31), tenureMonths: 3),
    );

    final rows = await repo.installmentsOnce(id);
    expect(rows.map((r) => r.dueDate), [
      '2026-01-31',
      '2026-02-28',
      '2026-03-31',
    ]);
  });

  test('execute links the scanned attachment inside the transaction',
      () async {
    final without = await useCase.execute(draft(lender: 'No Copy'));
    final withoutRows = await (db.select(db.attachments)
          ..where((a) => a.loanId.equals(without)))
        .get();
    expect(withoutRows, isEmpty);

    final id = await useCase.execute(
      draft(lender: 'With Copy'),
      attachment: attachment,
    );
    final rows = await (db.select(db.attachments)
          ..where((a) => a.loanId.equals(id)))
        .get();
    expect(rows, hasLength(1));
    expect(rows.single.filePath, attachment.path);
    expect(rows.single.mimeType, 'application/pdf');
    expect(rows.single.byteSize, 2048);
    expect(rows.single.kind, 3);
    expect(rows.single.label, 'Scanned loan document');
  });

  test('execute rejects a duplicate of an active loan', () async {
    final first = await useCase.execute(draft());

    await expectLater(
      useCase.execute(draft()),
      throwsA(isA<LoanScanException>().having(
        (e) => e.message,
        'message',
        contains('already exists'),
      )),
    );

    expect(await allLoans(), hasLength(1));
    expect(await repo.installmentsOnce(first), hasLength(12));
  });

  test('a deleted loan does not block scanning the same document again',
      () async {
    final first = await useCase.execute(draft());
    await repo.deleteLoan(first);

    final second = await useCase.execute(draft());
    expect(second, isNot(first));
    // Only one active loan is visible; the old one is a tombstone.
    expect(await repo.loansOnce(), hasLength(1));
  });

  test('a different tenure or principal is not treated as a duplicate',
      () async {
    await useCase.execute(draft());
    final otherTenure =
        await useCase.execute(draft(tenureMonths: 24));
    final otherPrincipal =
        await useCase.execute(draft(principalMinor: 5000000));

    expect((await repo.loansOnce()).map((l) => l.id).toSet(),
        {1, otherTenure, otherPrincipal});
  });

  test('validation failures throw LoanScanException and write nothing',
      () async {
    final cases = <LoanDraft>[
      draft(lender: '  '),
      draft(principalMinor: 0),
      draft(principalMinor: null),
      draft(annualRatePct: null),
      draft(annualRatePct: -1),
      draft(tenureMonths: 0),
      draft(tenureMonths: 361),
    ];
    for (final bad in cases) {
      await expectLater(
        useCase.execute(bad),
        throwsA(isA<LoanScanException>()),
      );
    }
    expect(await allLoans(), isEmpty);
    final installments = await db.select(db.loanInstallments).get();
    expect(installments, isEmpty);
  });

  test('defaults: missing optional fields fall back sensibly', () async {
    final id = await useCase.execute(
      LoanDraft(
        lender: '  SBI  ',
        principalMinor: 5000000,
        annualRatePct: 10,
        tenureMonths: 6,
      ),
    );

    final loan = (await repo.loanById(id))!;
    expect(loan.name, 'SBI');
    expect(loan.type, LoanType.personal);
    expect(loan.rateKind, RateKind.reducing);
    expect(loan.dueDay, 5);
    expect(loan.notes, isNull);
    expect(loan.upfrontChargesMinor, 0);
    expect(loan.foreclosureChargesPct, 0);
    expect(loan.minPrepayMinor, 0);
    expect(await repo.installmentsOnce(id), hasLength(6));
  });

  test('flat-rate drafts keep flat interest', () async {
    final id = await useCase.execute(
      LoanDraft(
        lender: 'Flat Lender',
        type: LoanType.vehicle,
        principalMinor: 12000000,
        annualRatePct: 9,
        rateKind: RateKind.flat,
        tenureMonths: 12,
      ),
    );

    final loan = (await repo.loanById(id))!;
    expect(loan.type, LoanType.vehicle);
    expect(loan.rateKind, RateKind.flat);
    // Flat: (12000000 + 12000000*9%*1) / 12 = 1090000 minor.
    expect(loan.emiMinor, 1090000);
  });

  test('undo hard-deletes the loan, schedule, attachment, reminder and links',
      () async {
    final id = await useCase.execute(
      draft(lender: 'Undo Me', startDate: DateTime(2026, 11, 10)),
      attachment: attachment,
    );
    // A reminder linked to the loan (future flows may add one automatically).
    final reminderId = await db.into(db.reminders).insert(
          RemindersCompanion.insert(
            title: 'Undo Me EMI',
            kind: ReminderKind.loanEmi,
            dueDate: '2026-12-05',
            linkType: const Value('loan'),
            linkId: Value(id),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    // A transaction already linked to the loan must survive, just unlinked.
    final txId = await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 888500,
      accountId: 1,
      categoryId: 1,
    );
    await (db.update(db.transactions)..where((t) => t.id.equals(txId)))
        .write(TransactionsCompanion(loanId: Value(id)));

    expect(await useCase.undo(id), isTrue);

    expect(await repo.loanById(id), isNull);
    expect(await repo.deletedLoanById(id), isNull);
    expect(await db.select(db.loans).get(), isEmpty);
    expect(await db.select(db.loanInstallments).get(), isEmpty);
    expect(await db.select(db.attachments).get(), isEmpty);
    expect(
      await (db.select(db.reminders)..where((r) => r.id.equals(reminderId)))
          .get(),
      isEmpty,
    );
    final tx = await (db.select(db.transactions)
          ..where((t) => t.id.equals(txId)))
        .getSingle();
    expect(tx.loanId, isNull);
    expect(store.deleted, [attachment.path]);

    // Undoing twice is a harmless no-op.
    expect(await useCase.undo(id), isFalse);
    expect(store.deleted, [attachment.path]);
  });

  test('undo keeps the attachment blob when the database rollback fails',
      () async {
    final id = await useCase.execute(draft(), attachment: attachment);
    // Close the database so deleting fails before files are touched.
    await db.close();
    await expectLater(useCase.undo(id), throwsA(anything));
    expect(store.deleted, isEmpty);

    // Re-open a fresh db for tearDown safety.
    db = createTestDb();
  });
}
