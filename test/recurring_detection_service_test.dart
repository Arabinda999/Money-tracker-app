import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/repositories/recurring_detection_service.dart';
import 'package:dhan_diary/data/repositories/transaction_repository.dart';
import 'package:dhan_diary/domain/models/enums.dart';

import 'db_helper.dart';

void main() {
  group('RecurringDetectionService', () {
    late AppDatabase db;
    late TransactionRepository txRepo;
    late RecurringDetectionService service;

    setUp(() {
      db = createTestDb();
      txRepo = TransactionRepository(db);
      service = RecurringDetectionService(txRepo);
    });

    tearDown(() async {
      await db.close();
    });

    Future<int> createAccount(String name) {
      return db.into(db.accounts).insert(AccountsCompanion.insert(
            name: name,
            type: AccountType.bank,
            emoji: '🏦',
            colorValue: 0xFF5B63F3,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ));
    }

    Future<int> createCategory(String name) {
      return db.into(db.categories).insert(CategoriesCompanion.insert(
            name: name,
            kind: CategoryKind.expense,
            emoji: '🧾',
            colorValue: 0xFF90A4AE,
          ));
    }

    Future<void> addExpense({
      required int accountId,
      required int categoryId,
      required int amountMinor,
      required DateTime date,
      required String merchant,
    }) {
      return txRepo.insert(TransactionsCompanion.insert(
        kind: TxKind.expense,
        amountMinor: amountMinor,
        categoryId: Value(categoryId),
        accountId: accountId,
        dateKey: AppDateKeys.of(date),
        occurredAt: date.millisecondsSinceEpoch,
        merchant: Value(merchant),
        currency: 'INR',
        source: const Value(DataSource.manual),
        createdAt: date.millisecondsSinceEpoch,
        updatedAt: date.millisecondsSinceEpoch,
      ));
    }

    test('detects monthly recurring expense with consistent amount', () async {
      final now = DateTime.now();
      // Use the 1st of the month so all dates are safely in the past.
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      for (var i = 0; i < 4; i++) {
        int m = anchorMonth - i;
        int y = anchorYear;
        while (m < 1) { m += 12; y -= 1; }
        final date = DateTime(y, m, 1);
        await addExpense(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: 99900, // ₹999
          date: date,
          merchant: 'Netflix',
        );
      }

      final patterns = await service.detectPatterns(
        lookbackDays: 365,
        minOccurrences: 3,
      );

      expect(patterns, isNotEmpty);
      final pattern = patterns
          .firstWhere((p) => p.merchant.toLowerCase().contains('netflix'));
      expect(pattern.frequency, Frequency.monthly);
      expect(pattern.interval, 1);
      expect(pattern.occurrenceCount, 4);
      expect(pattern.confidence, greaterThan(0.7));
    });

    test('detects weekly recurring expense', () async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Food');

      for (var i = 1; i <= 5; i++) {
        await addExpense(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: 50000, // ₹500
          date: now.subtract(Duration(days: i * 7)),
          merchant: 'Swiggy',
        );
      }

      final patterns = await service.detectPatterns(
        lookbackDays: 60,
        minOccurrences: 3,
      );

      expect(patterns, isNotEmpty);
      final pattern = patterns
          .firstWhere((p) => p.merchant.toLowerCase().contains('swiggy'));
      expect(pattern.frequency, Frequency.weekly);
      expect(pattern.interval, 1);
      expect(pattern.occurrenceCount, 5);
      expect(pattern.confidence, greaterThan(0.7));
    });

    test('handles small amount variations within tolerance', () async {
      final now = DateTime.now();
      // Use the 1st of the month so all dates are safely in the past.
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Utilities');

      final amounts = [100000, 100500, 100200, 100800];
      for (var i = 0; i < 4; i++) {
        int m = anchorMonth - i;
        int y = anchorYear;
        while (m < 1) { m += 12; y -= 1; }
        final date = DateTime(y, m, 1);
        await addExpense(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: amounts[i],
          date: date,
          merchant: 'Electric Bill',
        );
      }

      final patterns = await service.detectPatterns(
        lookbackDays: 365,
        minOccurrences: 3,
        maxAmountVariance: 0.02,
      );

      expect(patterns, isNotEmpty);
      final pattern = patterns
          .firstWhere((p) => p.merchant.toLowerCase().contains('electric'));
      expect(pattern.frequency, Frequency.monthly);
      expect(pattern.amountMinor, closeTo(100375, 1000));
    });

    test('rejects patterns with too few occurrences', () async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Shopping');

      for (var i = 0; i < 2; i++) {
        await addExpense(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: 200000,
          date: DateTime(now.year, now.month - i, 10),
          merchant: 'Amazon',
        );
      }

      final patterns = await service.detectPatterns(
        lookbackDays: 60,
        minOccurrences: 3,
      );

      expect(
        patterns.where((p) => p.merchant.toLowerCase().contains('amazon')),
        isEmpty,
      );
    });

    test('rejects patterns with inconsistent intervals', () async {
      final now = DateTime.now();
      // Use anchor day 1 and go back
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Misc');

      final dates = [
        DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 100)),
        DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 80)),
        DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 45)),
        DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
      ];
      for (final date in dates) {
        await addExpense(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: 150000,
          date: date,
          merchant: 'Irregular Service',
        );
      }

      final patterns = await service.detectPatterns(
        lookbackDays: 365,
        minOccurrences: 3,
      );

      expect(
        patterns
            .where((p) => p.merchant.toLowerCase().contains('irregular')),
        isEmpty,
      );
    });

    test('predicts next occurrence dates correctly', () async {
      final now = DateTime.now();
      // Use the 1st of the month so all dates are safely in the past.
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Rent');

      for (var i = 0; i < 4; i++) {
        int m = anchorMonth - i;
        int y = anchorYear;
        while (m < 1) { m += 12; y -= 1; }
        final date = DateTime(y, m, 1);
        await addExpense(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: 2500000, // ₹25,000
          date: date,
          merchant: 'House Rent',
        );
      }

      // 365 days keeps all four monthly occurrences inside the window no
      // matter what day of the month the test runs (120 days dropped the
      // oldest occurrence late in a 31-day month).
      final patterns = await service.detectPatterns(
        lookbackDays: 365,
        minOccurrences: 3,
      );

      expect(patterns, isNotEmpty);
      final pattern =
          patterns.firstWhere((p) => p.merchant.toLowerCase().contains('rent'));
      expect(pattern.predictedDates, isNotEmpty);
      final nextPredicted = pattern.nextPredictedDate;
      expect(nextPredicted, isNotNull);
      expect(nextPredicted!.day, 1);
    });

    test('maps merchant to appropriate reminder kind', () async {
      final now = DateTime.now();
      // Use the 1st of the month so all dates are safely in the past.
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Bills');

      for (var i = 0; i < 3; i++) {
        int m = anchorMonth - i;
        int y = anchorYear;
        while (m < 1) { m += 12; y -= 1; }
        final date = DateTime(y, m, 1);
        await addExpense(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: 100000,
          date: date,
          merchant: 'House Rent Payment',
        );
      }

      final patterns =
          await service.detectPatterns(lookbackDays: 365, minOccurrences: 3);
      final pattern =
          patterns.firstWhere((p) => p.merchant.toLowerCase().contains('rent'));
      final params = service.patternToReminderParams(pattern);
      expect(params['kind'], ReminderKind.rent);
    });
  });
}
