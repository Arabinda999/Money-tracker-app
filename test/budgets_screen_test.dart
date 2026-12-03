import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/repositories.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/budgets/budgets_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Phase 4 Budgets screen: renders the status card + envelopes from a seeded
/// db, masks in privacy mode, deletes with Undo, and creates an overall
/// budget through the editor sheet.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  Future<void> pumpScreen(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: Scaffold(body: BudgetsScreen())),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  /// Expires any auto-dismissing snackbars so no timer leaks into teardown.
  Future<void> clearSnackbars(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  testWidgets('renders status card, envelope rows and health labels',
      (tester) async {
    final budgetRepo = BudgetRepository(db);
    await budgetRepo.upsert(
        categoryId: null, amountMinor: 3000000, rollover: false);
    final food = await idOfCategory(db, 'Food');
    final transport = await idOfCategory(db, 'Transport');
    // Food ₹100 limit, ₹159 spent → over by ₹59.
    await budgetRepo.upsert(
        categoryId: food, amountMinor: 10000, rollover: false);
    // Transport ₹1,200 limit with rollover; ₹1,000 spent last window →
    // +₹200 rolled → effective ₹1,400; ₹1,200 spent now → 86% = watch.
    await budgetRepo.upsert(
        categoryId: transport, amountMinor: 120000, rollover: true);

    // Spend in the current window (no profile → calendar month).
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 15900,
        accountId: 1,
        categoryId: food);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 120000,
        accountId: 1,
        categoryId: transport);
    // Previous window spend for Transport.
    final prevStart = AppDate.addMonths(
        MonthWindow.fromCustomStart(1, DateTime.now()).start, -1);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 100000,
        accountId: 1,
        categoryId: transport,
        at: prevStart.add(const Duration(days: 5)));

    await pumpScreen(tester);

    expect(find.textContaining('This month •'), findsOneWidget);
    expect(find.text('Overall monthly budget'), findsOneWidget);
    expect(find.text('Category envelopes'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('Transport'), findsOneWidget);
    expect(find.text('₹30,000'), findsWidgets); // overall card + Budgeted
    expect(find.text('₹159'), findsOneWidget); // Food row spent
    expect(find.textContaining('days left'), findsOneWidget);
    // Food is over: "Over ₹59"; Transport is at 86% → watch.
    expect(find.text('Over '), findsOneWidget);
    expect(find.text('₹59'), findsOneWidget);
    expect(find.textContaining('1 envelope over budget'), findsOneWidget);
    expect(find.textContaining('1 close to the limit'), findsOneWidget);
    // Transport rolled over ₹200 and has ₹200 left.
    expect(find.text('↻ +'), findsOneWidget);
    expect(find.text('₹200'), findsNWidgets(2));
    expect(find.text('rolled'), findsOneWidget);
    expect(find.text('Budgeted '), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('privacy mode masks every amount', (tester) async {
    final budgetRepo = BudgetRepository(db);
    await budgetRepo.upsert(
        categoryId: null, amountMinor: 3000000, rollover: false);
    final food = await idOfCategory(db, 'Food');
    await budgetRepo.upsert(
        categoryId: food, amountMinor: 300000, rollover: false);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 15900,
        accountId: 1,
        categoryId: food);

    await pumpScreen(tester);
    expect(find.text('₹159'), findsWidgets);

    final ctx = tester.element(find.byType(BudgetsScreen));
    ProviderScope.containerOf(ctx)
        .read(themeControllerProvider.notifier)
        .setPrivacy(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('₹159'), findsNothing);
    expect(find.text('₹30,000'), findsNothing);
    expect(find.text('₹••••'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('delete shows Undo and restoring brings the row back',
      (tester) async {
    final budgetRepo = BudgetRepository(db);
    final food = await idOfCategory(db, 'Food');
    await budgetRepo.upsert(
        categoryId: food, amountMinor: 300000, rollover: false);
    final transport = await idOfCategory(db, 'Transport');
    await budgetRepo.upsert(
        categoryId: transport, amountMinor: 120000, rollover: false);

    await pumpScreen(tester);
    expect(find.text('Food'), findsOneWidget);

    // First delete button = Food (categories ordered by sort order).
    await tester.tap(find.byTooltip('Delete budget').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('Food budget deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Food'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('Budget restored'), findsOneWidget);
    expect(find.text('Food'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('add-envelope sheet opens with the free categories',
      (tester) async {
    final budgetRepo = BudgetRepository(db);
    final food = await idOfCategory(db, 'Food');
    await budgetRepo.upsert(
        categoryId: food, amountMinor: 300000, rollover: false);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 15900,
        accountId: 1,
        categoryId: food);

    await pumpScreen(tester);

    // 'Add' sits below the fold on the default 800x600 test surface.
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('New envelope'), findsOneWidget);
    expect(find.text('Monthly limit'), findsOneWidget);
    expect(find.text('Create budget'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('editor sheet creates the overall budget', (tester) async {
    await pumpScreen(tester);

    // Empty state: two CTAs, no envelopes section.
    expect(find.text('Set monthly budget'), findsWidgets);
    expect(find.text('Category envelopes'), findsNothing);

    await tester.tap(find.text('Set monthly budget').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    await tester.enterText(find.byType(TextField), '30000');
    await tester.tap(find.text('Create budget'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('Budget saved'), findsOneWidget);
    expect(find.text('Overall monthly budget'), findsOneWidget);
    expect(find.text('₹30,000'), findsWidgets);
    expect(find.text('Category envelopes'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets(
      'without an overall budget the ring uses envelope spend and '
      'unbudgeted spend is called out separately', (tester) async {
    final budgetRepo = BudgetRepository(db);
    final food = await idOfCategory(db, 'Food');
    await budgetRepo.upsert(
        categoryId: food, amountMinor: 10000, rollover: false);
    final transport = await idOfCategory(db, 'Transport');
    // ₹50 inside the envelope, ₹100 outside it.
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 5000,
        accountId: 1,
        categoryId: food);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 10000,
        accountId: 1,
        categoryId: transport);

    await pumpScreen(tester);

    // Headline = envelope spend only (50% of ₹100), not ₹150 of ₹100.
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('₹150'), findsNothing);
    expect(find.textContaining('outside envelopes'), findsOneWidget);
    expect(find.text('₹100'), findsWidgets); // budget + unbudgeted
    expect(find.text('Over '), findsNothing);

    await unmount(tester);
  });

  testWidgets('rollover headline uses the effective limit and explains carry',
      (tester) async {
    final budgetRepo = BudgetRepository(db);
    await budgetRepo.upsert(
        categoryId: null, amountMinor: 3000000, rollover: true);
    // Last window spend ₹10,000 → +₹20,000 carries into this window.
    final prevStart = AppDate.addMonths(
        MonthWindow.fromCustomStart(1, DateTime.now()).start, -1);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 1000000,
        accountId: 1,
        at: prevStart.add(const Duration(days: 5)));
    await addTx(db,
        kind: TxKind.expense, amountMinor: 100000, accountId: 1);

    await pumpScreen(tester);

    // ₹1,000 of ₹50,000 = 2%, and the base + carry are both visible.
    expect(find.text('2%'), findsOneWidget);
    expect(find.text('₹50,000'), findsOneWidget); // effective Budgeted
    expect(find.textContaining('carried over'), findsOneWidget);
    expect(find.text('₹20,000'), findsNWidgets(2)); // hero note + card
    expect(find.text('₹30,000'), findsWidgets); // base limit on the card

    await unmount(tester);
  });

  testWidgets('editing preserves paise and the hint rounds to nearest ₹100',
      (tester) async {
    final budgetRepo = BudgetRepository(db);
    final food = await idOfCategory(db, 'Food');
    await budgetRepo.upsert(
        categoryId: food, amountMinor: 123450, rollover: false);

    // ₹1,234.56 spent last window → nearest ₹100 hint is ₹1,200, not ₹1,300.
    final prevStart = AppDate.addMonths(
        MonthWindow.fromCustomStart(1, DateTime.now()).start, -1);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 123456,
        accountId: 1,
        categoryId: food,
        at: prevStart.add(const Duration(days: 5)));

    await pumpScreen(tester);
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '1234.50');
    expect(find.text('Last month: ₹1,200'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    final rows = await budgetRepo.activeWithCategoriesOnce();
    final saved = rows.firstWhere((r) => r.$1.categoryId == food).$1;
    expect(saved.amountMinor, 123450);

    await clearSnackbars(tester);
    await unmount(tester);
  });
}
