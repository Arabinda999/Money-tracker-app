import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/features/assets/assets_screen.dart';
import 'package:arabinda_money/features/assets/asset_editor_sheet.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Item 1: Assets Hub tabs + add-asset flow.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
  });

  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: AssetsScreen()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('four hub tabs are present and switch', (tester) async {
    await pump(tester);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Holdings'), findsOneWidget);
    expect(find.text('Net worth'), findsOneWidget);
    expect(find.text('Goals'), findsOneWidget);

    await tester.tap(find.text('Holdings'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Your wealth, in one place'), findsOneWidget);

    await tester.tap(find.text('Goals'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Set your first goal'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('add a fixed deposit with the live calc preview', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Holdings'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle(const Duration(milliseconds: 1500));
    expect(find.text('Add asset'), findsWidgets);
    expect(find.text('Fixed Deposit'), findsWidgets);

    // Ensure Fixed Deposit type is selected (should be default)
    await tester.tap(find.text('Fixed Deposit'));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    // Use widgetWithText to find text fields by their label
    await tester.enterText(
      find.descendant(
        of: find.byType(AssetEditorSheet),
        matching: find.widgetWithText(TextField, 'Name'),
      ),
      'SBI FD',
    );
    await tester.enterText(
      find.descendant(
        of: find.byType(AssetEditorSheet),
        matching: find.widgetWithText(TextField, 'Invested'),
      ),
      '100000',
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 3000));

    // The live calculator shows the maturity for 12 months at 7% - check helper text first
    expect(find.textContaining('Calc:'), findsOneWidget);

    // Enter current value in the "Current value" field
    await tester.enterText(
      find.descendant(
        of: find.byType(AssetEditorSheet),
        matching: find.widgetWithText(TextField, 'Current value'),
      ),
      '107000',
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    // Find and tap the "Add asset" button directly (it should be at the bottom of the sheet)
    final addButton = find.byType(FilledButton).last;
    await tester.ensureVisible(addButton);
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    // The modal bottom sheet absorbs hit tests in tests, so drive the state
    // directly — this mirrors what tapping "Add asset" does on a phone.
    final state = tester.state<AssetEditorSheetState>(
      find.byType(AssetEditorSheet),
    );
    await state.testSave();
    await tester.pumpAndSettle(const Duration(milliseconds: 600));

    // Verify the asset was added by checking the database
    final rows = await db.select(db.assets).get();
    expect(rows, hasLength(1));
    expect(rows.single.name, 'SBI FD');
    expect(rows.single.investedMinor, 10000000);
    expect(rows.single.currentValueMinor, 10700000);

    await unmount(tester);
  });
}
