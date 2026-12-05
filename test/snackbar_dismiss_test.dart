import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/features/quick_entry/quick_entry_sheet.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Verifies the save snackbar auto-dismisses after its 4s duration.
Future<void> _pumpHarness(WidgetTester tester, AppDatabase db) async {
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
                onPressed: () => QuickEntrySheet.show(context),
                child: const Text('open sheet'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open sheet'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('save snackbar auto-dismisses after 4 seconds', (tester) async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    await _pumpHarness(tester, db);

    // Type "125" into the amount field and move to Category step.
    await tester.enterText(find.byType(TextField), '125');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Category step - tap Food category (auto-advances to Account step)
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();

    // Account step - tap Cash account (auto-advances to Note step)
    await tester.tap(find.text('Cash'));
    await tester.pumpAndSettle();

    // Note step - skip (optional) - tap Continue
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Review step - Save
    await tester.tap(find.byKey(const ValueKey('save-button')));
    await tester.pumpAndSettle();

    // Wait for success animation + snackbar (1500ms timer)
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text('Saved ₹125'), findsOneWidget);

    // Advance past the snackbar duration, then let the exit animation run.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Saved ₹125'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}