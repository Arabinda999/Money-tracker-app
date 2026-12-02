import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/dashboard/dashboard_section.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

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
}
