import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/features/assets/assets_screen.dart';
import 'package:dhan_diary/features/assets/asset_editor_sheet.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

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

  /// The asset sheet contains continuously animating decorations in some
  /// states, so advancing a bounded number of frames is more reliable (and
  /// much faster) than pumpAndSettle.
  Future<void> settle(WidgetTester tester, [int frames = 6]) async {
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  Finder labeledField(String label) => find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == label,
      );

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
    await settle(tester);

    await tester.tap(find.byType(FloatingActionButton));
    await settle(tester, 12);
    expect(find.byType(AssetEditorSheet), findsOneWidget);
    expect(find.text('Fixed Deposit'), findsWidgets);

    // The type list scrolls; Fixed Deposit is the default, so no chip tap is
    // needed. The form fields live in a lazy ListView, so scroll them into
    // existence before typing.
    final nameField = labeledField('Name');
    await tester.dragUntilVisible(
      nameField,
      find.byType(ListView).last,
      const Offset(0, -80),
    );
    await settle(tester);
    await tester.enterText(nameField, 'SBI FD');
    await tester.enterText(labeledField('Invested'), '100000');
    await settle(tester);

    // The live calculator shows the maturity for 12 months at 7%.
    expect(find.textContaining('Calc:'), findsOneWidget);

    await tester.enterText(labeledField('Current value'), '107000');
    await settle(tester);

    // The modal bottom sheet absorbs hit tests in tests, so drive the state
    // directly — this mirrors what tapping "Add asset" does on a phone.
    final state = tester.state<AssetEditorSheetState>(
      find.byType(AssetEditorSheet),
    );
    await state.testSave();
    await settle(tester, 10);

    // Verify the asset was added by checking the database.
    final rows = await db.select(db.assets).get();
    expect(rows, hasLength(1));
    expect(rows.single.name, 'SBI FD');
    expect(rows.single.investedMinor, 10000000);
    expect(rows.single.currentValueMinor, 10700000);

    await unmount(tester);
  });
}
