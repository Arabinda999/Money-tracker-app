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

    // Tap amount row to show keypad, then type "125".
    await tester.tap(find.textContaining('₹ 0'));
    await tester.pump();
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('Food'));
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
