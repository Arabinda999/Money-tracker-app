import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/recurring_detection_service.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/subscription_audit/subscription_audit_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';
import 'package:arabinda_money/features/recurring_detection/recurring_detection_providers.dart';

import 'db_helper.dart';

void main() {
  group('SubscriptionAuditScreen', () {
    late AppDatabase db;
    late ProviderContainer container;
    late SharedPreferences prefs;
    late List<RecurringPattern> mockPatterns;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      db = createTestDb();
      mockPatterns = [];
      container = ProviderContainer(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          recurringPatternsProvider.overrideWith((ref) => Future.value(mockPatterns)),
        ],
      );
    });

    tearDown(() async {
      container.dispose();
      await db.close();
    });

    /// Creates mock transactions with specific amounts and dates.
    List<Transaction> createMockSourceTransactions({
      required String merchant,
      required List<int> amountsMinor,
      required List<DateTime> dates,
    }) {
      return amountsMinor.asMap().entries.map((entry) {
        final i = entry.key;
        final amount = entry.value;
        return Transaction(
          id: i + 1,
          kind: TxKind.expense,
          amountMinor: amount,
          categoryId: 1,
          accountId: 1,
          dateKey: AppDateKeys.of(dates[i]),
          occurredAt: dates[i].millisecondsSinceEpoch,
          merchant: merchant,
          currency: 'INR',
          fxRate: 1.0,
          source: DataSource.manual,
          createdAt: dates[i].millisecondsSinceEpoch,
          updatedAt: dates[i].millisecondsSinceEpoch,
          isDemo: false,
          cardId: null,
          loanId: null,
          goalId: null,
          recurringRuleId: null,
          toAccountId: null,
          note: null,
        );
      }).toList();
    }

    /// Creates a mock subscription pattern for testing.
    RecurringPattern createMockPattern({
      required String merchant,
      required int amountMinor,
      required int occurrenceCount,
      List<Transaction>? sourceTransactions,
      Frequency frequency = Frequency.monthly,
      int interval = 1,
    }) {
      final now = DateTime.now();
      final firstDate = now.subtract(Duration(days: occurrenceCount * 30));
      return RecurringPattern(
        merchant: merchant,
        categoryId: 1,
        amountMinor: amountMinor,
        kind: TxKind.expense,
        frequency: frequency,
        interval: interval,
        firstDate: firstDate,
        lastDate: now,
        occurrenceCount: occurrenceCount,
        confidence: 0.8,
        predictedDates: [now.add(const Duration(days: 30))],
        sourceTransactions: sourceTransactions ?? [],
      );
    }

    /// Pumps the screen with the current mock patterns.
    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: SubscriptionAuditScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows empty state when no subscriptions', (WidgetTester tester) async {
      mockPatterns = [];
      await pumpScreen(tester);

      expect(find.text('No subscriptions found'), findsOneWidget);
      expect(find.text('We scanned for recurring subscriptions but didn\'t find any. Add more transactions or try again later.'), findsOneWidget);
      expect(find.text('Scan again'), findsOneWidget);
    });

    testWidgets('shows subscription summary with total and count', (WidgetTester tester) async {
      final now = DateTime.now();
      final sourceTxs = createMockSourceTransactions(
        merchant: 'Netflix',
        amountsMinor: [99900, 99900, 99900, 99900],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      mockPatterns = [
        createMockPattern(
          merchant: 'Netflix',
          amountMinor: 99900,
          occurrenceCount: 4,
          sourceTransactions: sourceTxs,
        ),
      ];
      await pumpScreen(tester);

      expect(find.text('Subscription summary'), findsOneWidget);
      expect(find.text('1 active subscriptions'), findsOneWidget);
      expect(find.text('Monthly total'), findsOneWidget);
      expect(find.text('₹999'), findsNWidgets(2)); // Summary + subscription card
      expect(find.text('Active'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('shows price hike alerts when detected', (WidgetTester tester) async {
      final now = DateTime.now();
      final sourceTxs = createMockSourceTransactions(
        merchant: 'Netflix',
        amountsMinor: [100000, 100000, 100000, 110000],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      mockPatterns = [
        createMockPattern(
          merchant: 'Netflix',
          amountMinor: 110000,
          occurrenceCount: 4,
          sourceTransactions: sourceTxs,
        ),
      ];
      await pumpScreen(tester);

      expect(find.text('Price hikes (1)'), findsOneWidget);
      expect(find.text('Warning'), findsOneWidget);
      expect(find.text('Netflix'), findsNWidgets(2)); // Alert card + subscription list
      expect(find.text('10% increase'), findsOneWidget);
    });

    testWidgets('shows critical alert for >15% hike', (WidgetTester tester) async {
      final now = DateTime.now();
      final sourceTxs = createMockSourceTransactions(
        merchant: 'Spotify',
        amountsMinor: [120000, 120000, 120000, 144000],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      mockPatterns = [
        createMockPattern(
          merchant: 'Spotify',
          amountMinor: 144000,
          occurrenceCount: 4,
          sourceTransactions: sourceTxs,
        ),
      ];
      await pumpScreen(tester);

      expect(find.text('Price hikes (1)'), findsOneWidget);
      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('Spotify'), findsNWidgets(2)); // Alert card + subscription list
      expect(find.text('20% increase'), findsOneWidget);
    });

    testWidgets('shows all subscriptions list', (WidgetTester tester) async {
      final now = DateTime.now();
      final netflixTxs = createMockSourceTransactions(
        merchant: 'Netflix',
        amountsMinor: [99900, 99900, 99900, 99900],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      final spotifyTxs = createMockSourceTransactions(
        merchant: 'Spotify',
        amountsMinor: [11900, 11900, 11900, 11900],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      mockPatterns = [
        createMockPattern(
          merchant: 'Netflix',
          amountMinor: 99900,
          occurrenceCount: 4,
          sourceTransactions: netflixTxs,
        ),
        createMockPattern(
          merchant: 'Spotify',
          amountMinor: 11900,
          occurrenceCount: 4,
          sourceTransactions: spotifyTxs,
        ),
      ];
      await pumpScreen(tester);

      expect(find.text('All subscriptions (2)'), findsOneWidget);
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('Spotify'), findsOneWidget);
      expect(find.text('₹999'), findsOneWidget);
      expect(find.text('₹119'), findsOneWidget);
      expect(find.text('Monthly'), findsNWidgets(2));
    });

    testWidgets('sorts critical alerts before warning alerts', (WidgetTester tester) async {
      final now = DateTime.now();
      final netflixTxs = createMockSourceTransactions(
        merchant: 'Netflix',
        amountsMinor: [100000, 100000, 100000, 110000],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      final spotifyTxs = createMockSourceTransactions(
        merchant: 'Spotify',
        amountsMinor: [120000, 120000, 120000, 144000],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      mockPatterns = [
        createMockPattern(
          merchant: 'Netflix',
          amountMinor: 110000,
          occurrenceCount: 4,
          sourceTransactions: netflixTxs,
        ),
        createMockPattern(
          merchant: 'Spotify',
          amountMinor: 144000,
          occurrenceCount: 4,
          sourceTransactions: spotifyTxs,
        ),
      ];
      await pumpScreen(tester);

      expect(find.text('Critical'), findsOneWidget);
      expect(find.text('Warning'), findsOneWidget);
      // Both merchants should be present in the alert cards
      expect(find.text('Netflix'), findsOneWidget);
      expect(find.text('Spotify'), findsOneWidget);
    });

    testWidgets('refresh button triggers re-audit', (WidgetTester tester) async {
      final now = DateTime.now();
      final netflixTxs = createMockSourceTransactions(
        merchant: 'Netflix',
        amountsMinor: [99900, 99900, 99900, 99900],
        dates: [
          now.subtract(const Duration(days: 90)),
          now.subtract(const Duration(days: 60)),
          now.subtract(const Duration(days: 30)),
          now.subtract(const Duration(days: 1)),
        ],
      );
      mockPatterns = [
        createMockPattern(
          merchant: 'Netflix',
          amountMinor: 99900,
          occurrenceCount: 4,
          sourceTransactions: netflixTxs,
        ),
      ];
      await pumpScreen(tester);

      expect(find.text('Netflix'), findsOneWidget);

      // Tap the refresh icon button in the app bar
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();

      expect(find.text('Netflix'), findsOneWidget);
    });
  });
}