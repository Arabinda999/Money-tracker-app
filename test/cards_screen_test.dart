import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/card_math.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/cards/card_detail_screen.dart';
import 'package:dhan_diary/features/loans/loans_cards_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Phase 6 Cards screen: the tab renders the cards section with owed/limit
/// strip and bill pills, rows open the detail screen, privacy masks every
/// amount, the pay-bill sheet settles statements, the editor creates cards
/// (auto-creating the card account) and delete→Undo restores everything.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late CardRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
    repo = CardRepository(db);
  });

  tearDown(() => db.close());

  /// Card on the Cash account (statement on the 5th, due on the 25th),
  /// created 200 days ago, with a ₹3,869 closed-cycle bill and ₹1,299 of
  /// open-cycle spending.
  Future<int> seedCardWithBill() async {
    final id = await repo.createCard(
      nickname: 'HDFC Millennia',
      bank: 'HDFC Bank',
      last4: '4821',
      limitMinor: 15000000,
      statementDay: 5,
      dueDay: 25,
      accountId: 1,
      createdAt: DateTime.now().subtract(const Duration(days: 200)),
    );
    final card = (await repo.cardById(id))!;
    final last = CardMath.lastStatementDate(AppDate.civil(DateTime.now()), 5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 386900,
        accountId: 1,
        dateKey: AppDate.dateKey(last),
        note: 'Amazon order');
    await repo.refreshStatements(card);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 129900,
        accountId: 1,
        dateKey: AppDate.dateKey(last.add(const Duration(days: 1))),
        note: 'Swiggy dinner');
    return id;
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: Scaffold(body: LoansCardsScreen())),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    // Cards live on the second tab of the Loans & Cards destination.
    await tester.tap(find.text('Cards'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  /// Expires any auto-dismissing snackbars so no timer leaks into teardown.
  Future<void> clearSnackbars(WidgetTester tester) async {
    // Create confirmations keep their Undo action visible for 8 seconds.
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  testWidgets('cards section renders owed strip and bill pill',
      (tester) async {
    await seedCardWithBill();
    await pumpScreen(tester);

    expect(find.text('Your cards'), findsOneWidget);
    expect(find.text('HDFC Millennia'), findsOneWidget);
    expect(find.textContaining('HDFC Bank ·•• 4821'), findsOneWidget);
    // ₹5,168 owed (₹3,869 bill + ₹1,299 open cycle) on the strip and row.
    expect(find.text('₹5,168'), findsNWidgets(2));
    expect(find.textContaining('% used'), findsOneWidget);
    // The unpaid bill shows up as a pill, however the dates land.
    expect(find.textContaining('Bill ·'), findsOneWidget);
    expect(find.textContaining('No cards yet'), findsNothing);

    await unmount(tester);
  });

  testWidgets('tapping a card row opens the detail screen', (tester) async {
    await seedCardWithBill();
    await pumpScreen(tester);

    await tester.tap(find.text('HDFC Millennia'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.byType(CardDetailScreen), findsOneWidget);
    expect(find.text('You owe'), findsOneWidget);
    expect(find.text('₹5,168'), findsOneWidget);
    expect(find.text('Pay bill'), findsOneWidget);
    expect(find.textContaining('Min '), findsOneWidget); // minimum due
    // The section header and the cycle card both carry the label.
    expect(find.textContaining('This cycle'), findsNWidgets(2));
    expect(find.text('Swiggy dinner'), findsOneWidget); // open-cycle txn
    expect(find.textContaining('Past statements'), findsOneWidget);
    expect(find.text('All bills paid'), findsNothing);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('privacy mode masks card amounts', (tester) async {
    await seedCardWithBill();
    await pumpScreen(tester);
    expect(find.text('₹5,168'), findsNWidgets(2));

    final ctx = tester.element(find.byType(LoansCardsScreen));
    ProviderScope.containerOf(ctx)
        .read(themeControllerProvider.notifier)
        .setPrivacy(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('₹5,168'), findsNothing);
    expect(find.text('₹••••'), findsWidgets);
    // Bill pill amount is masked too.
    expect(find.text('3,869'), findsNothing);

    await unmount(tester);
  });

  testWidgets('pay-bill sheet settles the statement with a transfer',
      (tester) async {
    final cardId = await seedCardWithBill();
    await pumpScreen(tester);

    await tester.tap(find.text('HDFC Millennia'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.tap(find.text('Pay bill'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    // The full remaining amount is prefilled.
    expect(find.text('Full ₹3,869'), findsOneWidget);
    final amountField = find.widgetWithText(TextField, 'Amount');
    expect(tester.widget<TextField>(amountField).controller!.text, '3869');

    await tester.ensureVisible(find.byKey(const Key('card-paybill-apply')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('card-paybill-apply')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.textContaining('Bill payment recorded'), findsOneWidget);

    // The statement is settled in the db…
    final stmts = await repo.statementsOnce(cardId);
    expect(stmts.single.isPaid, isTrue);
    expect(stmts.single.paidAmountMinor, 386900);

    // …and a transfer into the card account was recorded.
    final transfers = await (db.select(db.transactions)
          ..where((t) => t.kind.equalsValue(TxKind.transfer)))
        .get();
    expect(transfers, hasLength(1));
    expect(transfers.single.amountMinor, 386900);
    expect(transfers.single.toAccountId, 1);
    expect(transfers.single.cardId, cardId);

    // The detail screen flips to "All bills paid" once the stream lands.
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('All bills paid'), findsOneWidget);
    expect(find.text('Pay bill'), findsNothing);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('editor creates a card and auto-creates its account',
      (tester) async {
    // One plain card so the sections (and their Add buttons) render.
    await repo.createCard(
      nickname: 'Seed Card',
      bank: 'Seed Bank',
      last4: '1111',
      limitMinor: 1000000,
      statementDay: 5,
      dueDay: 25,
      accountId: 1,
    );
    await pumpScreen(tester);

    // Add via the FAB chooser (the screen's single primary add action).
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.text('Credit card'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Add card'), findsWidgets);
    expect(find.textContaining('Next statement'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextField, 'Card name'), 'Axis Ace');
    await tester.enterText(
        find.widgetWithText(TextField, 'Last 4'), '7734');
    await tester.enterText(
        find.widgetWithText(TextField, 'Bank'), 'Axis Bank');
    await tester.enterText(
        find.widgetWithText(TextField, 'Credit limit'), '200000');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    await tester.ensureVisible(find.byKey(const Key('card-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('card-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Card added'), findsOneWidget);
    expect(find.text('Axis Ace'), findsOneWidget);

    final cards = await repo.cardsOnce();
    expect(cards, hasLength(2));
    final created = cards.singleWhere((c) => c.nickname == 'Axis Ace');
    // No card-type accounts existed — one was created for the card.
    final account = await (db.select(db.accounts)
          ..where((a) => a.id.equals(created.accountId)))
        .getSingle();
    expect(account.name, 'Axis Ace');
    expect(account.type, AccountType.card);
    expect(account.isDemo, isFalse);

    // Reopening the editor must see the freshly created account — the
    // accounts snapshot is invalidated on save, not only after a restart.
    await clearSnackbars(tester); // the "Card added" snackbar covers the FAB
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.text('Credit card'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Add card'), findsWidgets);
    // The new card account is offered (and is the only card account, so it
    // becomes the dropdown's initial value).
    expect(find.text('Axis Ace'), findsWidgets);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('created card Undo removes the card and its fresh account',
      (tester) async {
    await pumpScreen(tester);
    final accountsBefore = await (db.select(db.accounts).get());

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    await tester.tap(find.text('Credit card'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.enterText(
        find.widgetWithText(TextField, 'Card name'), 'Undo Card');
    await tester.enterText(
        find.widgetWithText(TextField, 'Last 4'), '4242');
    await tester.enterText(
        find.widgetWithText(TextField, 'Bank'), 'Test Bank');
    await tester.enterText(
        find.widgetWithText(TextField, 'Credit limit'), '50000');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    await tester.ensureVisible(find.byKey(const Key('card-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('card-editor-save')));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Card added'), findsOneWidget);
    expect(await repo.cardsOnce(), hasLength(1));
    expect((await db.select(db.accounts).get()),
        hasLength(accountsBefore.length + 1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('Card removed'), findsOneWidget);
    expect(await repo.cardsOnce(), isEmpty);
    // The auto-created card account was unused, so Undo removes it too.
    expect((await db.select(db.accounts).get()),
        hasLength(accountsBefore.length));

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('delete shows Undo and restoring brings the card back',
      (tester) async {
    final cardId = await seedCardWithBill();
    await pumpScreen(tester);

    await tester.ensureVisible(find.byTooltip('Delete card'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete card'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('HDFC Millennia deleted'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('HDFC Millennia'), findsNothing); // gone from the tab

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Card restored'), findsOneWidget);
    expect(find.text('HDFC Millennia'), findsOneWidget);
    final cards = await repo.cardsOnce();
    expect(cards, hasLength(1));
    expect(cards.single.id, isNot(cardId)); // fresh id, same history
    expect(await repo.statementsOnce(cards.single.id), hasLength(1));

    await clearSnackbars(tester);
    await unmount(tester);
  });
}
