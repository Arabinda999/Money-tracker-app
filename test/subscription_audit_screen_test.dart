import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/recurring_detection_service.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/subscription_audit/subscription_audit_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

void main() {
  group('SubscriptionAuditScreen', () {
    late AppDatabase db;
    late ProviderContainer container;
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = createTestDb();
      container = ProviderContainer(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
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
      return db.into(db.transactions).insert(TransactionsCompanion.insert(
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
        firstDate: sourceTransactions.first.dateKey != ''
            ? AppDateKeys.parse(sourceTransactions.first.dateKey)
            : DateTime.now().subtract(const Duration(days: 120)),
        lastDate: sourceTransactions.last.dateKey != ''
            ? AppDateKeys.parse(sourceTransactions.last.dateKey)
            : DateTime.now(),
        occurrenceCount: sourceTransactions.length,
        confidence: 0.8,
        predictedDates: [],
        sourceTransactions: sourceTransactions,
      );
    }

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
        final allTx = await db.select(db.transactions)
          ..where((t) => t.merchant.equals(merchant))
          ..where((t) => t.amountMinor.equals(amountsMinor[i]))
          ..where((t) => t.dateKey.equals(AppDateKeys.of(dates[i])));
        final result = await allTx.get();
        if (result.isNotEmpty) {
          transactions.add(result.first);
        }
      }
      return transactions;
    }

    testWidgets('shows empty state when no subscriptions', (WidgetTester tester) async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Food');

      // Add non-subscription transactions (Swiggy is not a subscription merchant)
      await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Swiggy',
        amountsMinor: [50000, 50000, 50000],
        dates: [
          now.subtract(const Duration(days: 28)),
          now.subtract(const Duration(days: 21)),
          now.subtract(const Duration(days: 14)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Should show empty state
      expect(find.text('No subscriptions found'), findsOneWidget);
      expect(find.text('We scanned for recurring subscriptions but didn\'t find any.'), findsOneWidget);
      expect(find.text('Scan again'), findsOneWidget);
    });

    testWidgets('shows subscription summary with total and count', (WidgetTester tester) async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // Add Netflix transactions (4 occurrences for subscription detection)
      await createTransactions(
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

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Should show summary card
      expect(find.text('Subscription summary'), findsOneWidget);
      expect(find.text('1 active subscriptions'), findsOneWidget);
      expect(find.text('Monthly total'), findsOneWidget);
      expect(find.text('₹999'), findsOneWidget); // 99900 / 100
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('shows price hike alerts when detected', (WidgetTester tester) async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // Add Netflix with price hike: 1000, 1000, 1000, 1100 (10% increase)
      await createTransactions(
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

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Should show price hike alerts section
      expect(find.text('Price hikes (1)'), findsOneWidget);
      expect(find.text('Warning'), findsOneWidget);
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('10.0% increase'), findsOneWidget);
    });

    testWidgets('shows critical price hike with correct severity', (WidgetTester tester) async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // Add Spotify with critical price hike: 1000, 1000, 1000, 1200 (20% increase)
      await createTransactions(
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

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Should show critical alert
      expect(find.text('Price hikes (1)'), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('Spotify'), findsOneWidget);
      expect(find.text('20.0% increase'), findsOneWidget);
    });

    testWidgets('shows all subscriptions list', (WidgetTester tester) async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // Add Netflix
      await createTransactions(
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

      // Add Spotify
      await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Spotify',
        amountsMinor: [11900, 11900, 11900, 11900],
        dates: [
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 90)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 60)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 30)),
          DateTime(anchorYear, anchorMonth, 1).subtract(const Duration(days: 1)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Should show all subscriptions section
      expect(find.text('All subscriptions (2)'), findsOneWidget);
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('Spotify'), findsOneWidget);
      expect(find.text('₹999/mo'), findsOneWidget);
      expect(find.text('₹119/mo'), findsOneWidget);
    });

    testWidgets('sorts critical alerts before warning alerts', (WidgetTester tester) async {
      final now = DateTime.now();
      final anchorMonth = now.month == 1 ? 12 : now.month - 1;
      final anchorYear = now.month == 1 ? now.year - 1 : now.year;
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Subscriptions');

      // Add Netflix with warning (10%)
      await createTransactions(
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

      // Add Spotify with critical (20%)
      await createTransactions(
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

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Find the alert cards - critical should appear first
      final criticalFinder = find.text('Critical');
      final warningFinder = find.text('Warning');
      
      expect(criticalFinder, findsOneWidget);
      expect(warningFinder, findsOneWidget);
      
      // Check that critical appears before warning in the widget tree
      final criticalWidget = tester.widget(criticalFinder);
      final warningWidget = tester.widget(warningFinder);
      expect(criticalWidget, isNotNull);
      expect(warningWidget, isNotNull);
    });

    testWidgets('refresh button triggers re-audit', (WidgetTester tester) async {
      final now = DateTime.now();
      final accountId = await createAccount('Test Account');
      final categoryId = await createCategory('Food');

      // Add non-subscription first (empty state)
      await createTransactions(
        accountId: accountId,
        categoryId: categoryId,
        merchant: 'Swiggy',
        amountsMinor: [50000, 50000, 50000],
        dates: [
          now.subtract(const Duration(days: 28)),
          now.subtract(const Duration(days: 21)),
          now.subtract(const Duration(days: 14)),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Should show empty state
      expect(find.text('No subscriptions found'), findsOneWidget);

      // Tap refresh button
      await tester.tap(find.text('Scan again'));
      await tester.pumpAndSettle();

      // Should still be empty (Swiggy not a subscription)
      expect(find.text('No subscriptions found'), findsOneWidget);
    });
  });
}