import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/dashboard/dashboard_providers.dart';
import 'package:dhan_diary/features/dashboard/dashboard_section.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Phase 3 dashboard section: renders, reacts to the period switcher, and
/// masks every amount in privacy mode.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  Future<void> pumpSection(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: DashboardSection()),
        ),
      ),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('renders headline, donut, top categories and insights',
      (tester) async {
    final today = DateTime.now();
    // Keep both rows inside the current month even when this runs on the 1st.
    final earlierThisMonth = today.day > 1
        ? today.subtract(const Duration(days: 1))
        : today;
    await addTx(db,
        kind: TxKind.expense, amountMinor: 12500, accountId: 1, categoryId: 1);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 3400,
        accountId: 1,
        categoryId: 1,
        at: earlierThisMonth);

    await pumpSection(tester);

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Spent this month'), findsOneWidget);
    expect(find.text('₹159'), findsWidgets); // headline, donut, top list
    expect(find.text('Daily spend'), findsOneWidget);
    expect(find.text('Top categories'), findsOneWidget);
    expect(find.text('Food'), findsWidgets); // donut legend + top list
    expect(find.text('Biggest expense'), findsOneWidget);
    expect(find.text('Busiest day'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('savings-rate insight uses income and spending for the period',
      (tester) async {
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.income,
      amountMinor: 500000, // ₹5,000
      accountId: 2,
      categoryId: 3,
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 200000, // ₹2,000
      accountId: 1,
      categoryId: 1,
      at: now,
    );

    await pumpSection(tester);

    expect(find.text('Savings rate'), findsOneWidget);
    expect(find.text('You kept 60% of your income'), findsOneWidget);
    expect(find.text('₹3,000 kept from ₹5,000 income'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('savings-rate insight masks its figures in privacy mode',
      (tester) async {
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.income,
      amountMinor: 500000,
      accountId: 2,
      categoryId: 3,
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 200000,
      accountId: 1,
      categoryId: 1,
      at: now,
    );

    await pumpSection(tester);
    final ctx = tester.element(find.byType(DashboardSection));
    ProviderScope.containerOf(ctx)
        .read(themeControllerProvider.notifier)
        .setPrivacy(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('You kept 60% of your income'), findsOneWidget);
    expect(find.text('₹3,000 kept from ₹5,000 income'), findsNothing);
    expect(find.text('₹•••• kept from ₹•••• income'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('switching to Today filters to today only', (tester) async {
    await addTx(db,
        kind: TxKind.expense, amountMinor: 12500, accountId: 1, categoryId: 1);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 9900,
        accountId: 1,
        categoryId: 1,
        at: DateTime.now().subtract(const Duration(days: 1)));

    await pumpSection(tester);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('Spent today'), findsOneWidget);
    expect(find.text('₹125'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('privacy mode masks every amount', (tester) async {
    await addTx(db,
        kind: TxKind.expense, amountMinor: 12500, accountId: 1, categoryId: 1);

    await pumpSection(tester);
    expect(find.text('₹125'), findsWidgets);

    final ctx = tester.element(find.byType(DashboardSection));
    ProviderScope.containerOf(ctx)
        .read(themeControllerProvider.notifier)
        .setPrivacy(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('₹125'), findsNothing);
    expect(find.text('₹••••'), findsWidgets);

    await unmount(tester);
  });

  testWidgets(
      'period switch keeps the title and selected segment in sync on every '
      'frame (no skeleton flash)', (tester) async {
    await addTx(db,
        kind: TxKind.expense, amountMinor: 12500, accountId: 1, categoryId: 1);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 9900,
        accountId: 1,
        categoryId: 1,
        at: DateTime.now().subtract(const Duration(days: 1)));

    await pumpSection(tester);

    const headline = {
      DashPeriod.today: 'Spent today',
      DashPeriod.week: 'Spent this week',
      DashPeriod.month: 'Spent this month',
    };

    // Every card on screen must have its selected segment match its headline.
    // During the cross-fade two cards can coexist; each is self-consistent.
    void expectNoMismatch(String frame) {
      final segments = tester
          .widgetList<SegmentedButton<DashPeriod>>(
              find.byType(SegmentedButton<DashPeriod>))
          .toList();
      expect(segments, isNotEmpty, reason: 'no dashboard card at $frame');
      for (final seg in segments) {
        final selected = seg.selected.single;
        expect(
          find.text(headline[selected]!),
          findsWidgets,
          reason: 'selected ${selected.label} must show its own headline '
              '($frame)',
        );
      }
    }

    Future<void> tapSegment(String label) async {
      await tester.tap(find.descendant(
        of: find.byType(SegmentedButton<DashPeriod>),
        matching: find.text(label),
      ));
      // Frame-by-frame through the reload + 180 ms cross-fade.
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          find.byType(CircularProgressIndicator),
          findsNothing,
          reason: 'period switch must not flash a loading skeleton',
        );
        expectNoMismatch('$label frame $i');
      }
      await tester.pumpAndSettle(const Duration(milliseconds: 200));
      expectNoMismatch('$label settled');
    }

    await tapSegment('Today');
    await tapSegment('Week');
    await tapSegment('Month');

    await unmount(tester);
  });
}
