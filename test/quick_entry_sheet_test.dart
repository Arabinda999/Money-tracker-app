import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/repositories/transaction_repository.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/quick_entry/merchant_learning_store.dart';
import 'package:dhan_diary/features/quick_entry/quick_entry_sheet.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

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

/// Helper to tap the Continue/Back/Save button in the pinned bar
Future<void> _tapPinnedButton(WidgetTester tester, String buttonText) async {
  await tester.tap(find.widgetWithText(FilledButton, buttonText));
  await tester.pumpAndSettle();
}

/// Helper to tap the Back button in the pinned bar
Future<void> _tapBack(WidgetTester tester) async {
  await tester.tap(find.widgetWithText(OutlinedButton, 'Back'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'the step-by-step path: amount → category → account → note → review → save → Undo removes',
    (tester) async {
      final db = createTestDb();
      addTearDown(db.close);
      await seedBasic(db);
      final food = await idOfCategory(db, 'Food');
      final cash = await idOfAccount(db, 'Cash');

      await _pumpHarness(tester, db);
      await tester.pumpAndSettle(); // ensure provider streams have resolved

      // Step 0 (Amount): Enter amount
      await tester.enterText(find.byType(TextField).first, '125');
      await tester.pump();

      // Tap Continue to go to Category step
      await _tapPinnedButton(tester, 'Continue');

      // Step 1 (Category): Tap Food category chip - auto advances to Account step
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();

      // Step 2 (Account): Tap Cash account chip - auto advances to Note step
      await tester.tap(find.text('Cash'));
      await tester.pumpAndSettle();

      // Step 3 (Note): Enter note and press Done on keyboard to advance to Review
      await tester.enterText(find.byType(TextField).first, 'lunch');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // Step 4 (Review): Tap Save button in pinned bar
      final saveBtn = find.widgetWithText(FilledButton, 'Save expense • ₹125');
      expect(saveBtn, findsOneWidget);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final rows = await db.select(db.transactions).get();
      expect(rows, hasLength(1));
      expect(rows.single.amountMinor, 12500);
      expect(rows.single.kind, TxKind.expense);
      expect(rows.single.categoryId, food);
      expect(rows.single.accountId, cash);
      expect(rows.single.currency, 'INR');
      expect(rows.single.note, 'lunch');

      // Wait for success animation (1500ms) then snackbar appears
      await tester.pump(const Duration(milliseconds: 1600));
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

    // Step 0 (Amount): Enter amount
    await tester.enterText(find.byType(TextField).first, '200');
    await tester.pump();

    // Tap Continue to go to Category step
    await _tapPinnedButton(tester, 'Continue');

    // Step 1 (Category): Tap Food category - auto advances
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();

    // Step 2 (Account): Tap Cash account - auto advances
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();

    // Step 3 (Note): Enter note (which drives suggestion) and press Done
    await tester.enterText(find.byType(TextField).first, 'swiggy biryani');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Step 4 (Review): Save
    final saveBtn = find.widgetWithText(FilledButton, 'Save expense • ₹200');
    expect(saveBtn, findsOneWidget);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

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

    // Step 0: Enter amount
    await tester.enterText(find.byType(TextField).first, '500');
    await tester.pump();

    // Change to Income using segmented button (in Amount step)
    await tester.tap(find.text('Income').last); // The segment button label
    await tester.pump();

    // Tap Continue to go to Category step
    await _tapPinnedButton(tester, 'Continue');

    // Step 1 (Category): Select Salary category - auto advances
    await tester.tap(find.text('Salary'));
    await tester.pumpAndSettle();

    // Step 2 (Account): Select Cash - auto advances
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();

    // Step 3 (Note): Enter note and press Done
    await tester.enterText(find.byType(TextField).first, 'salary credited');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Step 4 (Review): Save
    await tester.tap(find.widgetWithText(FilledButton, 'Save income • ₹500'));
    await tester.pumpAndSettle();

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

    // In edit mode, we start at review step (step 4)
    // Tap Back to go to note step (step 3)
    await _tapBack(tester);

    // Back to account step (step 2)
    await _tapBack(tester);

    // Back to category step (step 1)
    await _tapBack(tester);

    // Now at category step - select Transport
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();

    // Continue through account step
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();

    // Note step - press Done
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Review step - Save
    await tester.tap(find.widgetWithText(FilledButton, 'Save expense • ₹125'));
    await tester.pumpAndSettle();

    // In edit mode, the old transaction is soft-deleted and a new one is inserted
    // Query for the non-deleted transaction with the same amount
    final updated = await (db.select(db.transactions)
          ..where((t) => t.amountMinor.equals(12500) & t.deletedAt.isNull()))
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

    // Step 0: Amount
    await tester.enterText(find.byType(TextField).first, '200');
    await tester.pump();
    
    // Tap Continue to go to Category step
    await _tapPinnedButton(tester, 'Continue');

    // Step 1: Category - select Food (default)
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    
    // Step 2: Account
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    
    // Step 3: Note - enter "swiggy lunch"
    await tester.enterText(find.byType(TextField).first, 'swiggy lunch');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    
    // Step 4: Review - go back to category to override
    await _tapBack(tester); // Note step
    
    await _tapBack(tester); // Account step
    
    await _tapBack(tester); // Category step
    
    // Now at category step again - override with Transport
    await tester.ensureVisible(find.text('Transport'));
    await tester.tap(find.text('Transport'));
    await tester.pumpAndSettle();
    
    // Continue through remaining steps
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    
    await tester.tap(find.widgetWithText(FilledButton, 'Save expense • ₹200'));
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

    // Step 0: Amount
    await tester.enterText(find.byType(TextField).first, '200');
    await tester.pump();
    
    // Tap Continue to go to Category step
    await _tapPinnedButton(tester, 'Continue');

    // Step 1: Category - select Food (accepting suggestion)
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    
    // Step 2: Account
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    
    // Step 3: Note
    await tester.enterText(find.byType(TextField).first, 'swiggy lunch');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    
    // Step 4: Review - Save
    await tester.tap(find.widgetWithText(FilledButton, 'Save expense • ₹200'));
    await tester.pumpAndSettle();

    final store = MerchantLearningStore(prefs);
    expect(store.read(), isEmpty);

    await _teardownTree(tester);
  });

  testWidgets(
      'quick amount chips update the field and save the right paise; long-press adds',
      (tester) async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    await _pumpHarness(tester, db);
    final field = find.byKey(const Key('quick-amount-field'));
    expect(field, findsOneWidget);

    // Tapping each preset sets the field to exactly that amount.
    for (final preset in const [10, 20, 50, 100, 200, 500]) {
      await tester.tap(find.text('₹$preset'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field).controller!.text,
        '$preset',
        reason: 'chip ₹$preset should set the amount field',
      );
    }

    // Long-press adds to the current amount: 500 + 50 = 550.
    await tester.longPress(find.text('₹50'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, '550');

    // The cursor sits at the end after a chip tap.
    expect(
      tester.widget<TextField>(field).controller!.selection.baseOffset,
      3,
    );

    // Complete the flow and verify the amount is stored in paise.
    await _tapPinnedButton(tester, 'Continue');
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Save expense • ₹550'));
    await tester.pumpAndSettle();

    final rows = await db.select(db.transactions).get();
    expect(rows, hasLength(1));
    expect(rows.single.amountMinor, 55000);

    await _teardownTree(tester);
  });
}
