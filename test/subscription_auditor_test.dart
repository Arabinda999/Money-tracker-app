import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/recurring_detection_service.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/services/subscription_auditor.dart';

import 'db_helper.dart';

void main() {
  group('SubscriptionAuditor', () {
    late AppDatabase db;
    late TransactionRepository txRepo;
    late SubscriptionAuditor auditor;

    setUp(() {
      db = createTestDb();
      txRepo = TransactionRepository(db);
      auditor = SubscriptionAuditor();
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

    Future<int> createCategory(String name, {CategoryKind kind = CategoryKind.expense}) {
      return db.into(db.categories).insert(CategoriesCompanion.insert(
            name: name,
            kind: kind,
            emoji: '🧾',
            colorValue: 0xFF90A4AE,
          ));
    }

    Future<void> addTransaction({
      required int accountId,
      required int categoryId,
      required int amountMinor,
      required DateTime date,
      required String merchant,
      TxKind kind = TxKind.expense,
    }) {
      return txRepo.insert(TransactionsCompanion.insert(
        kind: kind,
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

    // Helper to create a subscription pattern from DB transactions
    Future<RecurringPattern> createSubscriptionPattern({
      required String merchant,
      required int amountMinor,
      required List<Transaction> sourceTransactions,
      Frequency frequency = Frequency.monthly,
      int interval = 1,
    }) async {
      return RecurringPattern(
        merchant: merchant,
        categoryId: 1,
        amountMinor: amountMinor,
        kind: TxKind.expense,
        frequency: frequency,
        interval: interval,
        firstDate: sourceTransactions.first.dateKey.isNotEmpty
            ? AppDateKeys.parse(sourceTransactions.first.dateKey)
            : DateTime.now().subtract(const Duration(days: 120)),
        lastDate: sourceTransactions.last.dateKey.isNotEmpty
            ? AppDateKeys.parse(sourceTransactions.last.dateKey)
            : DateTime.now(),
        occurrenceCount: sourceTransactions.length,
        confidence: 0.8,
        predictedDates: [],
        sourceTransactions: sourceTransactions,
      );
    }

    // Helper to create transactions with dates
    Future<List<Transaction>> createTransactions({
      required int accountId,
      required int categoryId,
      required String merchant,
      required List<int> amountsMinor,
      required List<DateTime> dates,
      TxKind kind = TxKind.expense,
    }) async {
      final transactions = <Transaction>[];
      for (var i = 0; i < amountsMinor.length; i++) {
        await addTransaction(
          accountId: accountId,
          categoryId: categoryId,
          amountMinor: amountsMinor[i],
          date: dates[i],
          merchant: merchant,
          kind: kind,
        );
        // Fetch the inserted transaction
        final allTx = await txRepo.inRange(
          AppDateKeys.of(dates[i].subtract(const Duration(days: 1))),
          AppDateKeys.of(dates[i].add(const Duration(days: 1))),
        );
        final tx = allTx.firstWhere((t) => t.tx.merchant == merchant && t.tx.amountMinor == amountsMinor[i]);
        transactions.add(tx.tx);
      }
      return transactions;
    }

    test('identifies subscription merchants correctly', () async {
      final now = DateTime.now();
      // Use the 1st of the month so all dates are safely in the past.
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [99900, 99900, 99900, 99900],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Netflix',
        amountMinor: 99900,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.subscriptions.length, 1);
      expect(audit.subscriptions.first.merchant, 'Netflix');
    });

    test('does not identify non-subscription merchants as subscriptions', () async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Food');

      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Swiggy',
        amountsMinor: [50000, 50000, 50000, 50000],
        dates: [
          now.subtract(const Duration(days: 28)),
          now.subtract(const Duration(days: 21)),
          now.subtract(const Duration(days: 14)),
          now.subtract(const Duration(days: 7)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Swiggy',
        amountMinor: 50000,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.subscriptions, isEmpty);
    });

    test('calculates total monthly cost correctly for monthly subscriptions', () async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      final netflixTx = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [99900, 99900, 99900],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
        ],
      );

      final spotifyTx = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Spotify',
        amountsMinor: [11900, 11900, 11900],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
        ],
      );

      final patterns = [
        await createSubscriptionPattern(
          merchant: 'Netflix',
          amountMinor: 99900,
          sourceTransactions: netflixTx,
        ),
        await createSubscriptionPattern(
          merchant: 'Spotify',
          amountMinor: 11900,
          sourceTransactions: spotifyTx,
        ),
      ];

      final audit = auditor.audit(patterns);
      expect(audit.count, 2);
      // 99900 + 11900 = 111800 monthly
      expect(audit.totalMonthlyMinor, 111800);
    });

    test('calculates monthly cost for yearly subscriptions', () async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      final primeTx = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Amazon Prime',
        amountsMinor: [149900, 149900, 149900],
        dates: [
          now.subtract(const Duration(days: 1095)),
          now.subtract(const Duration(days: 730)),
          now.subtract(const Duration(days: 365)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Amazon Prime',
        amountMinor: 149900, // ₹1499 per year
        sourceTransactions: primeTx,
        frequency: Frequency.yearly,
        interval: 1,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.count, 1);
      // 149900 / 12 = 12491 per month (rounded)
      expect(audit.totalMonthlyMinor, 12492);
    });

    test('detects price hike > 5% (warning)', () async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // 4 transactions: 1000, 1000, 1000, 1100 (10% increase)
      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [100000, 100000, 100000, 110000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Netflix',
        amountMinor: 110000,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.alerts.length, 1);
      expect(audit.alerts.first.severity, 'warning');
      expect(audit.alerts.first.percentIncrease, closeTo(0.10, 0.01));
      expect(audit.alerts.first.baselineAmountMinor, 100000);
      expect(audit.alerts.first.hikeAmountMinor, 110000);
    });

    test('detects critical price hike > 15%', () async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // 4 transactions: 1000, 1000, 1000, 1200 (20% increase)
      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Spotify',
        amountsMinor: [100000, 100000, 100000, 120000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Spotify',
        amountMinor: 120000,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.alerts.length, 1);
      expect(audit.alerts.first.severity, 'critical');
      expect(audit.alerts.first.percentIncrease, closeTo(0.20, 0.01));
    });

    test('does not alert for price increase < 5%', () async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // 4 transactions: 1000, 1000, 1000, 1030 (3% increase)
      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [100000, 100000, 100000, 103000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Netflix',
        amountMinor: 103000,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.alerts, isEmpty);
    });

    test('does not alert when fewer than 4 transactions', () async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // Only 3 transactions - not enough for comparison
      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [100000, 100000, 110000],
        dates: [
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Netflix',
        amountMinor: 110000,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.alerts, isEmpty);
    });

    test('sorts alerts by severity (critical first) then by percent', () async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // Netflix: 10% increase (warning)
      final netflixTx = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [100000, 100000, 100000, 110000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      // Spotify: 20% increase (critical)
      final spotifyTx = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Spotify',
        amountsMinor: [100000, 100000, 100000, 120000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      // Prime: 30% increase (critical, higher than Spotify)
      final primeTx = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Amazon Prime',
        amountsMinor: [100000, 100000, 100000, 130000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      final patterns = [
        await createSubscriptionPattern(
          merchant: 'Netflix',
          amountMinor: 110000,
          sourceTransactions: netflixTx,
        ),
        await createSubscriptionPattern(
          merchant: 'Spotify',
          amountMinor: 120000,
          sourceTransactions: spotifyTx,
        ),
        await createSubscriptionPattern(
          merchant: 'Amazon Prime',
          amountMinor: 130000,
          sourceTransactions: primeTx,
        ),
      ];

      final audit = auditor.audit(patterns);
      expect(audit.alerts.length, 3);
      // Critical alerts first, sorted by percent desc
      expect(audit.alerts[0].pattern.merchant, 'Amazon Prime');
      expect(audit.alerts[0].severity, 'critical');
      expect(audit.alerts[1].pattern.merchant, 'Spotify');
      expect(audit.alerts[1].severity, 'critical');
      // Then warning
      expect(audit.alerts[2].pattern.merchant, 'Netflix');
      expect(audit.alerts[2].severity, 'warning');
    });

    test('ignores income patterns', () async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Income', kind: CategoryKind.income);

      final incomeTx = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Salary',
        amountsMinor: [5000000, 5000000, 5000000, 5000000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
        kind: TxKind.income,
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Salary',
        amountMinor: 5000000,
        sourceTransactions: incomeTx,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.subscriptions, isEmpty);
    });

    test('ignores patterns with fewer than 3 occurrences', () async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [99900, 99900],
        dates: [
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Netflix',
        amountMinor: 99900,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.subscriptions, isEmpty);
    });

    test('empty patterns returns empty audit', () {
      final audit = auditor.audit([]);
      expect(audit.subscriptions, isEmpty);
      expect(audit.count, 0);
      expect(audit.totalMonthlyMinor, 0);
      expect(audit.alerts, isEmpty);
      expect(audit.hasAlerts, false);
    });

    test('multiple hikes in same subscription creates multiple alerts', () async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // 5 transactions: 1000, 1000, 1000, 1100 (10%), 1200 (20% from baseline of 1000)
      final transactions = await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Netflix',
        amountsMinor: [100000, 100000, 100000, 110000, 120000],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 120)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      final pattern = await createSubscriptionPattern(
        merchant: 'Netflix',
        amountMinor: 120000,
        sourceTransactions: transactions,
      );

      final audit = auditor.audit([pattern]);
      expect(audit.alerts.length, 2);
      // Both should be warnings (10% and 20% from baseline of 1000)
      // Wait, the 5th compares to 2nd-4th average = (1000+1000+1100)/3 = 1033, so 1200/1033 = 16% = critical
      expect(audit.alerts.any((a) => a.severity == 'critical'), true);
    });
  });
}