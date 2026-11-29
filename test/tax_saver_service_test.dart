import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/tax_saver_service.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';

import 'db_helper.dart';

void main() {
  late AppDatabase db;
  late TransactionRepository repo;
  late TaxSaverService service;
  late int accountId;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    repo = TransactionRepository(db);
    service = TaxSaverService(repo);
    accountId = await idOfAccount(db, 'HDFC');
  });

  tearDown(() => db.close());

  Future<Transaction> insertTx({
    required int amountMinor,
    required String dateKey,
    String? merchant,
    String? note,
    int? categoryId,
    TxKind kind = TxKind.expense,
    int? deletedAt,
  }) async {
    final id = await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            kind: kind,
            amountMinor: amountMinor,
            categoryId: Value(categoryId),
            accountId: accountId,
            dateKey: dateKey,
            occurredAt: DateTime.parse(dateKey).millisecondsSinceEpoch,
            merchant: Value(merchant),
            note: Value(note),
            currency: 'INR',
            createdAt: DateTime.parse(dateKey).millisecondsSinceEpoch,
            updatedAt: DateTime.parse(dateKey).millisecondsSinceEpoch,
            deletedAt: Value(deletedAt),
          ),
        );
    return (db.select(db.transactions)..where((t) => t.id.equals(id)))
        .getSingle();
  }

  group('financial-year helpers', () {
    test('currentFyStartYear switches at April 1', () {
      expect(TaxSaverService.currentFyStartYear(DateTime(2026, 4, 1)), 2026);
      expect(TaxSaverService.currentFyStartYear(DateTime(2026, 3, 31)), 2025);
      expect(TaxSaverService.currentFyStartYear(DateTime(2026, 1, 15)), 2025);
      expect(TaxSaverService.currentFyStartYear(DateTime(2026, 12, 31)), 2026);
    });

    test('labels and date keys are formatted correctly', () {
      expect(TaxSaverService.fyLabel(2026), '2026-27');
      expect(TaxSaverService.fyLabel(2099), '2099-00');
      expect(TaxSaverService.fyStartKey(2026), '2026-04-01');
      expect(TaxSaverService.fyEndKey(2026), '2027-04-01');
    });
  });

  group('classification', () {
    test('80C savings keywords map to sec80c', () async {
      for (final merchant in ['LIC premium', 'PPF deposit', 'ELSS fund']) {
        final tx = await insertTx(
          amountMinor: 100000,
          dateKey: '2026-06-01',
          merchant: merchant,
        );
        expect(TaxSaverService.classify(tx, null), TaxSection.sec80c,
            reason: merchant);
      }
    });

    test('80D health keywords map to sec80d', () async {
      for (final merchant in [
        'Star Health insurance',
        'Mediclaim premium',
        'HDFC Ergo',
      ]) {
        final tx = await insertTx(
          amountMinor: 100000,
          dateKey: '2026-06-01',
          merchant: merchant,
        );
        expect(TaxSaverService.classify(tx, null), TaxSection.sec80d,
            reason: merchant);
      }
    });

    test('home-loan interest maps to 24(b)', () async {
      final tx = await insertTx(
        amountMinor: 2000000,
        dateKey: '2026-06-01',
        note: 'Home loan interest paid',
      );
      expect(TaxSaverService.classify(tx, null), TaxSection.sec24b);
    });

    test('home-loan principal maps to 80C', () async {
      final tx = await insertTx(
        amountMinor: 1000000,
        dateKey: '2026-06-01',
        note: 'Home loan principal repayment',
      );
      expect(TaxSaverService.classify(tx, null), TaxSection.sec80c);
    });

    test('unrelated merchants are ignored', () async {
      final tx = await insertTx(
        amountMinor: 45000,
        dateKey: '2026-06-01',
        merchant: 'Swiggy',
        note: 'dinner',
      );
      expect(TaxSaverService.classify(tx, null), isNull);
    });

    test('category name is considered when merchant is blank', () async {
      final catId = await idOfCategory(db, 'Food');
      final tx = await insertTx(
        amountMinor: 50000,
        dateKey: '2026-06-01',
        categoryId: catId,
        note: 'tuition fee',
      );
      expect(TaxSaverService.classify(tx, null), TaxSection.sec80c);
    });
  });

  group('summarize', () {
    test('groups contributions and ignores income + deleted rows', () async {
      await insertTx(
        amountMinor: 1000000, // ₹10,000
        dateKey: '2026-05-10',
        merchant: 'LIC',
      );
      await insertTx(
        amountMinor: 2000000, // ₹20,000
        dateKey: '2026-07-10',
        merchant: 'PPF',
      );
      // Income should not count.
      await insertTx(
        amountMinor: 500000,
        dateKey: '2026-06-10',
        merchant: 'LIC',
        kind: TxKind.income,
      );
      // Soft-deleted should not count.
      await insertTx(
        amountMinor: 900000,
        dateKey: '2026-06-10',
        merchant: 'LIC',
        deletedAt: DateTime(2026, 6, 11).millisecondsSinceEpoch,
      );

      final rows = await repo.inRange('2026-04-01', '2027-04-01');
      final summary = service.summarize(rows, fyStartYear: 2026);

      final sec80c = summary.section(TaxSection.sec80c);
      expect(sec80c.contributedMinor, 3000000);
      expect(sec80c.contributions.length, 2);
      expect(sec80c.contributions.first.label, 'PPF');
      expect(sec80c.contributions.first.amountMinor, 2000000);

      expect(summary.section(TaxSection.sec80d).contributedMinor, 0);
      expect(summary.section(TaxSection.sec24b).contributedMinor, 0);
      expect(summary.hasAnyContribution, isTrue);
    });

    test('claim is capped at each section limit', () async {
      // 80D cap is ₹25,000.
      await insertTx(
        amountMinor: 3000000, // ₹30,000
        dateKey: '2026-05-10',
        merchant: 'Star Health insurance',
      );
      final rows = await repo.inRange('2026-04-01', '2027-04-01');
      final summary = service.summarize(rows, fyStartYear: 2026);

      final sec80d = summary.section(TaxSection.sec80d);
      expect(sec80d.contributedMinor, 3000000);
      expect(sec80d.limitMinor, 25000 * 100);
      expect(sec80d.claimedMinor, 25000 * 100);
      expect(sec80d.remainingMinor, 0);
      expect(sec80d.isOverLimit, isTrue);
    });

    test('aggregates multiple transactions for the same merchant', () async {
      await insertTx(
        amountMinor: 500000,
        dateKey: '2026-05-10',
        merchant: 'LIC',
      );
      await insertTx(
        amountMinor: 700000,
        dateKey: '2026-11-10',
        merchant: 'LIC',
      );
      final rows = await repo.inRange('2026-04-01', '2027-04-01');
      final summary = service.summarize(rows, fyStartYear: 2026);

      final sec80c = summary.section(TaxSection.sec80c);
      expect(sec80c.contributedMinor, 1200000);
      expect(sec80c.contributions.length, 1);
      expect(sec80c.contributions.first.count, 2);
    });
  });

  group('compute (end-to-end)', () {
    test('only counts transactions inside the requested financial year',
        () async {
      // FY 2026-27.
      await insertTx(
        amountMinor: 1000000,
        dateKey: '2026-05-10',
        merchant: 'LIC',
      );
      // FY 2025-26 — must be excluded.
      await insertTx(
        amountMinor: 2000000,
        dateKey: '2025-05-10',
        merchant: 'PPF',
      );

      final summary = await service.compute(fyStartYear: 2026);
      expect(summary.fyStartYear, 2026);
      expect(summary.fyLabel, '2026-27');
      expect(summary.section(TaxSection.sec80c).contributedMinor, 1000000);
    });

    test('empty year yields zero everywhere', () async {
      final summary = await service.compute(fyStartYear: 2020);
      expect(summary.hasAnyContribution, isFalse);
      expect(summary.totalClaimedMinor, 0);
      expect(summary.sections.length, TaxSection.values.length);
    });
  });
}
