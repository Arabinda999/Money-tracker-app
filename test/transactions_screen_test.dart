import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';
import 'package:dhan_diary/features/transactions/transactions_screen.dart';
import 'package:dhan_diary/features/transactions/tx_period.dart';

import 'db_helper.dart';

/// Sprint 3 Item 3: Transactions search, paging UI and row menus.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  Future<void> addMany({int count = 60}) async {
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    // Anchor at noon today so the rows always land inside the default
    // "This month" period, even when run on the 1st shortly after midnight.
    final now = DateTime.now();
    final anchor = DateTime(now.year, now.month, now.day, 12);
    final base = anchor.subtract(Duration(minutes: count));
    for (var i = 0; i < count; i++) {
      final at = base.add(Duration(minutes: i));
      await addTx(
        db,
        kind: TxKind.expense,
        amountMinor: 100 + i,
        accountId: cash,
        categoryId: food,
        note: 'item $i',
        at: at,
        dateKey: AppDate.dateKey(at),
      );
    }
  }

  Future<void> pumpScreen(
    WidgetTester tester, {
    Size size = const Size(420, 1400),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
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
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const TransactionsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('shows "Showing 50 of 60" and Load more appends page 2',
      (tester) async {
    await addMany();
    await pumpScreen(tester);

    expect(find.text('Showing 50 of 60 entries'), findsOneWidget);
    expect(find.text('Load more'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Showing 60 of 60 entries'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);

    // Earlier pages stay on screen — the append reached page 2 but page 1's
    // newest row is still rendered.
    expect(find.textContaining('item 59'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('sticky search hits rows beyond the first page', (tester) async {
    // The match is the oldest row, outside the initial 50-row page.
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    // Keep the oldest row inside the default "This month" window even on
    // the 1st (where yesterday would fall into the previous month).
    final now = DateTime.now();
    final noon = DateTime(now.year, now.month, now.day, 12);
    final oldest = now.day > 1
        ? noon.subtract(const Duration(days: 1))
        : noon.subtract(const Duration(hours: 2));
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 999,
      accountId: cash,
      categoryId: food,
      note: 'zomato order',
      at: oldest,
      dateKey: AppDate.dateKey(oldest),
    );
    await addMany();

    await pumpScreen(tester);
    expect(find.textContaining('zomato order'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zomato');
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.textContaining('zomato order'), findsOneWidget);
    expect(find.text('1 entry'), findsOneWidget);
    expect(find.text('Showing 50 of 60 entries'), findsNothing);

    await unmount(tester);
  });

  testWidgets('row overflow menu exposes Edit, Duplicate and Delete',
      (tester) async {
    await addMany(count: 3);
    await pumpScreen(tester);

    await tester.tap(find.byTooltip('Entry actions').first);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Duplicate'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets(
      'rows span the full width: menu hugs the right edge and amount sits '
      'beside it at 360/411 dp with large text', (tester) async {
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 12345600, // ₹1,23,456
      accountId: cash,
      categoryId: food,
      note: 'a very long merchant name that must ellipsize, never overflow',
      at: now,
      dateKey: AppDate.dateKey(now),
    );

    for (final width in const [360.0, 411.0]) {
      for (final scale in const [1.0, 1.6]) {
        await pumpScreen(
          tester,
          size: Size(width, 800),
          textScale: scale,
        );

        // The swipe row is the whole row, edge to edge inside list padding.
        final row = tester.getRect(find.byType(Dismissible).first);
        expect(
          row.right,
          greaterThanOrEqualTo(width - 16 - 0.5),
          reason: 'row must span the full width at ${width}dp',
        );

        final menu = tester.getRect(find.byTooltip('Entry actions').first);
        expect(
          menu.right,
          greaterThanOrEqualTo(width - 24),
          reason: 'menu must sit at the row right edge at ${width}dp',
        );

        final amount = tester.getRect(find.descendant(
          of: find.byType(Dismissible),
          matching: find.text('₹1,23,456'),
        ));
        // Amount is immediately left of the menu (right-aligned), not mid-row.
        expect(amount.right, lessThanOrEqualTo(menu.left + 1));
        expect(amount.center.dx, greaterThan(width * 0.6));

        await unmount(tester);
      }
    }
  });

  testWidgets(
      'filter chips: 40 dp pill, centred label, 48 dp tap target, no overflow '
      'at 360 dp and 200% text', (tester) async {
    await addMany(count: 3);

    for (final scale in const [1.0, 2.0]) {
      await pumpScreen(
        tester,
        size: const Size(360, 800),
        textScale: scale,
      );

      final label = find.text('All');
      expect(label, findsOneWidget);

      final pill = find.ancestor(
        of: label,
        matching: find.byType(AnimatedContainer),
      );
      final tapArea = find.ancestor(
        of: label,
        matching: find.byType(GestureDetector),
      );

      final pillRect = tester.getRect(pill.first);
      final labelRect = tester.getRect(label);
      final tapRect = tester.getRect(tapArea.first);

      expect(pillRect.height, moreOrLessEquals(40, epsilon: 0.5),
          reason: 'pill must be 40 dp at ${scale}x');
      expect((labelRect.center.dy - pillRect.center.dy).abs(),
          lessThanOrEqualTo(1.0),
          reason: 'label must be vertically centred at ${scale}x');
      expect(tapRect.height, greaterThanOrEqualTo(48 - 0.5),
          reason: 'tap target must be at least 48 dp at ${scale}x');

      // The whole bar (search + chips + period control + summary) must fit
      // without a RenderFlex overflow at 360 dp / 200% text.
      expect(tester.takeException(), isNull);
      await unmount(tester);
    }
  });

  testWidgets('period chips list every period and select without a sheet',
      (tester) async {
    await addMany(count: 3);
    await pumpScreen(tester);

    // Default is this month: the concrete range is spelled out below the
    // strip (the selected chip also carries the "This month" label).
    expect(find.textContaining('–'), findsWidgets);
    expect(find.textContaining('This month · '), findsOneWidget);

    // Every period is offered as a compact chip in the horizontal strip —
    // no bottom sheet of ListTiles any more.
    final en = AppStrings('en');
    for (final p in TxPeriod.values) {
      expect(
        find.text(en.text(txPeriodNameKey(p))),
        findsWidgets,
        reason: 'missing ${p.name}',
      );
    }
    expect(find.widgetWithText(ListTile, 'Today'), findsNothing);

    // Tapping a chip switches the period immediately.
    final last7 = find.text('Last 7 days').first;
    await tester.ensureVisible(last7);
    await tester.pumpAndSettle();
    await tester.tap(last7);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.textContaining('Last 7 days · '), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('honest empty state when the whole database is empty',
      (tester) async {
    await pumpScreen(tester);

    expect(find.text('Nothing here yet'), findsOneWidget);
    expect(find.textContaining('No entries for'), findsNothing);

    await unmount(tester);
  });

  testWidgets(
      'empty month explains itself and "Show all time" reveals older entries',
      (tester) async {
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    final old = DateTime.now().subtract(const Duration(days: 40));
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 45000,
      accountId: cash,
      categoryId: food,
      note: 'older entry',
      at: old,
      dateKey: AppDate.dateKey(old),
    );

    await pumpScreen(tester);

    expect(find.textContaining('No entries for This month'), findsOneWidget);
    expect(find.text('Clear filters'), findsOneWidget);
    expect(find.text('Show all time'), findsOneWidget);

    await tester.tap(find.text('Show all time'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.textContaining('older entry'), findsOneWidget);
    expect(find.textContaining('No entries for'), findsNothing);

    await unmount(tester);
  });

  testWidgets('filter summary counts the whole window, not just one page',
      (tester) async {
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    final salary = await idOfCategory(db, 'Salary');
    final now = DateTime.now();
    for (var i = 0; i < 3; i++) {
      await addTx(
        db,
        kind: TxKind.expense,
        amountMinor: 10000,
        accountId: cash,
        categoryId: food,
        note: 'lunch $i',
        at: now,
      );
    }
    await addTx(
      db,
      kind: TxKind.income,
      amountMinor: 5000000,
      accountId: cash,
      categoryId: salary,
      note: 'salary',
      at: now,
    );

    await pumpScreen(tester);

    expect(find.text('4 entries'), findsOneWidget);
    expect(find.textContaining('₹50,000'), findsWidgets);
    expect(find.textContaining('₹300'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('period summary updates after a transaction is saved',
      (tester) async {
    // Regression: the count/totals used to be one-shot futures, so the header
    // kept saying "0 entries" and "Nothing here yet" after the first save
    // until the screen was rebuilt from scratch.
    await pumpScreen(tester);
    expect(find.text('0 entries'), findsOneWidget);
    expect(find.text('Nothing here yet'), findsOneWidget);

    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 45000,
      accountId: cash,
      categoryId: food,
      note: 'saved while mounted',
      at: now,
      dateKey: AppDate.dateKey(now),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('1 entry'), findsOneWidget);
    expect(find.text('0 entries'), findsNothing);
    expect(find.text('Nothing here yet'), findsNothing);
    expect(find.textContaining('saved while mounted'), findsOneWidget);

    await unmount(tester);
  });
}
