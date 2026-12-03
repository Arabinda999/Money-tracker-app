import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/reports/report_search_screen.dart';
import 'package:arabinda_money/features/reports/report_widgets.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Sprint 4 Item 2: natural-language local query in the report search screen.
///
/// Covers the pure parser separately in `natural_query_test.dart`; here we
/// verify the screen turns a phrase like "rent > 5000" into structured
/// filters, renders the understood chips, and keeps plain-word search working.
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
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const ReportSearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> search(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<int> cash() => idOfAccount(db, 'Cash');
  Future<int> food() => idOfCategory(db, 'Food');

  testWidgets('"rent > 5000" applies an amount floor and keeps only the match',
      (tester) async {
    final c = await cash();
    final f = await food();
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1, 15);
    await addTx(db, kind: TxKind.expense, amountMinor: 700000,
        accountId: c, categoryId: f, note: 'Rent', at: lastMonth,
        dateKey: AppDate.dateKey(lastMonth));
    await addTx(db, kind: TxKind.expense, amountMinor: 300000,
        accountId: c, categoryId: f, note: 'Rent small', at: lastMonth,
        dateKey: AppDate.dateKey(lastMonth));
    await addTx(db, kind: TxKind.expense, amountMinor: 900000,
        accountId: c, categoryId: f, note: 'Misc', at: lastMonth,
        dateKey: AppDate.dateKey(lastMonth));

    await pumpScreen(tester);
    await search(tester, 'rent > 5000');

    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('Rent small'), findsNothing);
    expect(find.text('Misc'), findsNothing);
    // The understood amount filter is surfaced as a chip.
    expect(find.text('> ₹5,000'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('"swiggy last month" narrows to the previous month',
      (tester) async {
    final c = await cash();
    final f = await food();
    final now = DateTime.now();
    final lastMonth = DateTime(now.year, now.month - 1, 10);
    final thisMonth = DateTime(now.year, now.month, 5);
    await addTx(db, kind: TxKind.expense, amountMinor: 300,
        accountId: c, categoryId: f, note: 'swiggy order', at: lastMonth,
        dateKey: AppDate.dateKey(lastMonth));
    await addTx(db, kind: TxKind.expense, amountMinor: 400,
        accountId: c, categoryId: f, note: 'swiggy this month', at: thisMonth,
        dateKey: AppDate.dateKey(thisMonth));

    await pumpScreen(tester);
    await search(tester, 'swiggy last month');

    expect(find.text('swiggy order'), findsOneWidget);
    expect(find.text('swiggy this month'), findsNothing);
    expect(find.text('Last month'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('"expenses this year" applies kind + year together',
      (tester) async {
    final c = await cash();
    final f = await food();
    final now = DateTime.now();
    final salary = await idOfCategory(db, 'Salary');
    await addTx(db, kind: TxKind.expense, amountMinor: 100,
        accountId: c, categoryId: f, note: 'groceries',
        at: DateTime(now.year, 6, 10),
        dateKey: AppDate.dateKey(DateTime(now.year, 6, 10)));
    await addTx(db, kind: TxKind.income, amountMinor: 50,
        accountId: c, categoryId: salary, note: 'salary',
        at: DateTime(now.year, 6, 11),
        dateKey: AppDate.dateKey(DateTime(now.year, 6, 11)));
    await addTx(db, kind: TxKind.expense, amountMinor: 100,
        accountId: c, categoryId: f, note: 'old expense',
        at: DateTime(now.year - 1, 6, 10),
        dateKey: AppDate.dateKey(DateTime(now.year - 1, 6, 10)));

    await pumpScreen(tester);
    await search(tester, 'expenses this year');

    expect(find.text('groceries'), findsOneWidget);
    expect(find.text('salary'), findsNothing);
    expect(find.text('old expense'), findsNothing);
    expect(find.text('Expense'), findsOneWidget);
    expect(find.text('This year'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('a plain word still searches and shows no natural chips',
      (tester) async {
    final c = await cash();
    final f = await food();
    final now = DateTime.now();
    await addTx(db, kind: TxKind.expense, amountMinor: 100,
        accountId: c, categoryId: f, note: 'zomato', at: now,
        dateKey: AppDate.dateKey(now));
    await addTx(db, kind: TxKind.expense, amountMinor: 200,
        accountId: c, categoryId: f, note: 'other', at: now,
        dateKey: AppDate.dateKey(now));

    await pumpScreen(tester);
    await search(tester, 'zomato');

    // The typed query also appears in the TextField's editable text, so target
    // the result tile specifically.
    expect(
      find.descendant(
        of: find.byType(ReportTxTile),
        matching: find.text('zomato'),
      ),
      findsOneWidget,
    );
    expect(find.text('other'), findsNothing);
    expect(find.byIcon(Icons.auto_awesome_rounded), findsNothing);

    await unmount(tester);
  });

  testWidgets('an impossible amount query shows the no-matches state',
      (tester) async {
    final c = await cash();
    final f = await food();
    final now = DateTime.now();
    await addTx(db, kind: TxKind.expense, amountMinor: 100,
        accountId: c, categoryId: f, note: 'rent', at: now,
        dateKey: AppDate.dateKey(now));

    await pumpScreen(tester);
    await search(tester, 'rent > 99999999');

    expect(find.textContaining('No matches'), findsOneWidget);

    await unmount(tester);
  });
}
