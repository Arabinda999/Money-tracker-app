import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/repositories.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/budgets/budgets_screen.dart';
import 'package:arabinda_money/features/home/home_screen.dart';
import 'package:arabinda_money/features/quick_entry/quick_entry_sheet.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Sprint 3 Item 2: Home "Safe to spend" hero + Tools row.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  Future<void> seedMonth() async {
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.income,
      amountMinor: 5000000, // ₹50,000
      accountId: await idOfAccount(db, 'HDFC'),
      categoryId: await idOfCategory(db, 'Salary'),
      note: 'Salary',
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 1000000, // ₹10,000
      accountId: await idOfAccount(db, 'Cash'),
      categoryId: await idOfCategory(db, 'Food'),
      note: 'Groceries',
      at: now,
    );
  }

  Future<void> setOverallBudget(int minor) =>
      BudgetRepository(db).upsert(
        categoryId: null,
        amountMinor: minor,
        rollover: false,
      );

  Future<void> pumpHome(WidgetTester tester, {double textScale = 1.0}) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('hero shows safe-to-spend and the four tools', (tester) async {
    await seedMonth();
    await setOverallBudget(3000000); // ₹30,000

    await pumpHome(tester);

    // Hero headline + per-day suffix.
    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.text('/day'), findsOneWidget);
    expect(find.textContaining('days left'), findsOneWidget);

    // Mini stats: budget set ⇒ the "Budget left" stat appears too.
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    expect(find.text('Budget left'), findsOneWidget);

    // Tools row.
    expect(find.text('Add expense'), findsOneWidget);
    expect(find.text('Add income'), findsOneWidget);
    expect(find.text('Scan SMS'), findsOneWidget);
    expect(find.text('Budgets'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('without a budget the hero hides the days-left chip and '
      'Budget-left stat', (tester) async {
    await seedMonth();

    await pumpHome(tester);

    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.textContaining('days left'), findsNothing);
    expect(find.text('Budget left'), findsNothing);

    // Income-only fallback still shows the three core stats.
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('empty month still renders the hero and the tools row',
      (tester) async {
    await pumpHome(tester);

    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.text('/day'), findsOneWidget);
    expect(find.text('Budgets'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('compact header: greeting and long name on one line each at '
      '200% text, no overflow', (tester) async {
    const longName = 'Arabinda Kumar Mohapatra Panigrahi';
    await ProfileRepository(db).create(
      name: longName,
      monthlyIncomeMinor: 5000000,
      incomeDay: 1,
      currency: 'INR',
    );

    await pumpHome(tester, textScale: 2.0);

    // Greeting and name are separate single-line rows (not "$greeting, $name").
    expect(find.textContaining('$longName,'), findsNothing);
    expect(find.text(longName), findsOneWidget);
    // Exactly one of the greetings is shown, ending with a comma.
    final greeting = [
      'Good morning,',
      'Good afternoon,',
      'Good evening,',
      'Good night,',
    ].where((g) => find.text(g).evaluate().isNotEmpty).toList();
    expect(greeting, hasLength(1));

    // No RenderFlex overflow or layout exceptions.
    expect(tester.takeException(), isNull);

    await unmount(tester);
  });

  testWidgets('Tapping "Add expense" opens Quick Entry, "Budgets" opens '
      'Budgets', (tester) async {
    await pumpHome(tester);

    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.byType(QuickEntrySheet), findsOneWidget);

    // Close the sheet before checking the second tool.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.tap(find.text('Budgets'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.byType(BudgetsScreen), findsOneWidget);

    await unmount(tester);
  });
}
