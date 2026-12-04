import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/quick_entry/merchant_learning_store.dart';
import 'package:arabinda_money/features/quick_entry/quick_entry_sheet.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Production-faithful harness: the sheet opens as a modal bottom-sheet
/// route, so `Navigator.pop` closes only the sheet (not the app).
///
/// [editing] opens the sheet in edit mode. Returns the prefs so tests can
/// inspect the learned corrections store.
Future<SharedPreferences> _pumpHarness(
  WidgetTester tester,
  AppDatabase db, {
  TxWithRefs? editing,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () =>
                    QuickEntrySheet.show(context, editing: editing),
                child: const Text('open sheet'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open sheet'));
  await tester.pumpAndSettle(); // modal entrance + provider streams
  return prefs;
}

/// Ends a widget test cleanly: unmounts the tree (disposing autoDispose
/// providers) and advances the fake clock so drift's stream-cleanup
/// zero-duration timers fire before the framework's pending-timer check.
Future<void> _teardownTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 10));
}

void main() {
  testWidgets(
    'the 3-tap hero path: keypad amount → category chip saves → Undo removes',
    (tester) async {
      final db = createTestDb();
      addTearDown(db.close);
      await seedBasic(db);
      final food = await idOfCategory(db, 'Food');
      final cash = await idOfAccount(db, 'Cash');

      await _pumpHarness(tester, db);

      // Tap amount row to show keypad, then type "125".
      await tester.tap(find.textContaining('₹ 0'));
      await tester.pump();
      await tester.tap(find.text('1'));
      await tester.pump();
      await tester.tap(find.text('2'));
      await tester.pump();
      await tester.tap(find.text('5'));
      await tester.pump();
      expect(find.textContaining('₹ 125'), findsOneWidget); // amount display

      // The hero shortcut: tapping a category chip with an amount on screen
      // saves immediately.
      await tester.tap(find.text('Food'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final rows = await db.select(db.transactions).get();
      expect(rows, hasLength(1));
      expect(rows.single.amountMinor, 12500);
      expect(rows.single.kind, TxKind.expense);
      expect(rows.single.categoryId, food);
      expect(rows.single.accountId, cash);
      expect(rows.single.currency, 'INR');

      // Snackbar with Undo should be up.
      await tester.pumpAndSettle();
      expect(find.text('Saved ₹125'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      final afterUndo = await db.select(db.transactions).get();
      expect(afterUndo.single.deletedAt, isNotNull);

      await _teardownTree(tester);
    },
  );

  testWidgets('note text drives the smart suggestion; Save path works',
      (tester) async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final food = await idOfCategory(db, 'Food');

    await _pumpHarness(tester, db);

    await tester.enterText(find.byType(TextField), 'swiggy biryani');
    await tester.pump();

    // Tap amount row to show keypad, then type "200".
    await tester.tap(find.textContaining('₹ 0'));
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();

    // Save button reflects the amount and is enabled.
    final saveBtn = find.widgetWithText(FilledButton, 'Save expense • ₹200');
    expect(saveBtn, findsOneWidget);
    await tester.tap(saveBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final rows = await db.select(db.transactions).get();
    expect(rows, hasLength(1));
    expect(rows.single.amountMinor, 20000);
    expect(rows.single.categoryId, food); // suggestion applied
    expect(rows.single.note, 'swiggy biryani');

    await _teardownTree(tester);
  });

  testWidgets('Income kind picks income categories and stores kind',
      (tester) async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final salary = await idOfCategory(db, 'Salary');

    await _pumpHarness(tester, db);

    // Tap amount row to show keypad, then type 500.
    await tester.tap(find.textContaining('₹ 0'));
    await tester.pump();
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();

    await tester.tap(find.text('Income'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'salary credited');
    await tester.pump();

    await tester.tap(find.widgetWithText(FilledButton, 'Save income • ₹500'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final rows = await db.select(db.transactions).get();
    expect(rows, hasLength(1));
    expect(rows.single.kind, TxKind.income);
    expect(rows.single.categoryId, salary);

    await _teardownTree(tester);
  });

  testWidgets(
      'edit: changing the category learns merchant → category correction',
      (tester) async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final food = await idOfCategory(db, 'Food');
    final transport = await idOfCategory(db, 'Transport');
    final cash = await idOfAccount(db, 'Cash');

    // A prior entry "swiggy lunch" filed under Food.
    final txId = await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 12500,
      accountId: cash,
      categoryId: food,
      note: 'swiggy lunch',
    );
    final txRow = await (db.select(db.transactions)
          ..where((t) => t.id.equals(txId)))
        .getSingle();

    final prefs = await _pumpHarness(tester, db,
        editing: TxWithRefs(txRow, null, null));

    // Re-file the entry under Transport.
    await tester.tap(find.text('Transport'));
    await tester.pump();
    await tester.pumpAndSettle();

    final updated = await (db.select(db.transactions)
          ..where((t) => t.id.equals(txId)))
        .getSingle();
    expect(updated.categoryId, transport);

    // The correction was learned: "swiggy" (the merchant key) → Transport.
    final store = MerchantLearningStore(prefs);
    expect(store.read(), {'swiggy': {transport: 1}});

    await _teardownTree(tester);
  });

  testWidgets(
      'insert: manually overriding the suggestion learns the correction',
      (tester) async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final transport = await idOfCategory(db, 'Transport');

    final prefs = await _pumpHarness(tester, db);

    // Note drives the auto-suggestion (Food via "swiggy").
    await tester.enterText(find.byType(TextField), 'swiggy lunch');
    await tester.pump();

    // Tap amount row to show keypad, then type "200".
    await tester.tap(find.textContaining('₹ 0'));
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();

    // Override the suggestion with Transport — category list is scrollable.
    await tester.ensureVisible(find.text('Transport'));
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();

    final store = MerchantLearningStore(prefs);
    expect(store.read(), {'swiggy': {transport: 1}});

    await _teardownTree(tester);
  });

  testWidgets('insert: accepting the suggestion does not learn a correction',
      (tester) async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final prefs = await _pumpHarness(tester, db);

    await tester.enterText(find.byType(TextField), 'swiggy lunch');
    await tester.pump();

    // Tap amount row to show keypad, then type "200".
    await tester.tap(find.textContaining('₹ 0'));
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();
    await tester.tap(find.text('0'));
    await tester.pump();

    // Save via the button (no category chip tapped) — accept the suggestion.
    await tester.tap(find.widgetWithText(FilledButton, 'Save expense • ₹200'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    final store = MerchantLearningStore(prefs);
    expect(store.read(), isEmpty);

    await _teardownTree(tester);
  });
}
