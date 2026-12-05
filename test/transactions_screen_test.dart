import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';
import 'package:arabinda_money/features/transactions/transactions_screen.dart';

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
    final base = DateTime.now().subtract(Duration(minutes: count));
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
    final oldest = DateTime.now().subtract(const Duration(days: 1));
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
}
