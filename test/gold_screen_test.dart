import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/features/gold/gold_providers.dart';
import 'package:arabinda_money/features/gold/gold_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

void main() {
  testWidgets('shows a per-gram manual rate and saves an edited rate', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = createTestDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const GoldScreen(),
        ),
      ),
    );
    // Avoid pumpAndSettle here: the initial loading spinner animates forever
    // if the stream has not emitted yet, and a focused field blinks later.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The old build rendered "₹6.50L/gram" — a fabricated lakh figure.
    expect(find.textContaining('L/gram'), findsNothing);
    expect(find.textContaining('/g (24K) · manual'), findsOneWidget);

    await tester.tap(find.byTooltip('Set gold rate'));
    // A focused text field's cursor blink keeps scheduling frames, so
    // pumpAndSettle would never settle here.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Set 24K gold rate'), findsOneWidget);
    expect(
      find.textContaining('cannot fetch live bullion rates'),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), '7200');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(prefs.getInt(kGoldRateCacheKey), 720000);
    expect(find.textContaining('₹7,200/g (24K) · manual'), findsOneWidget);

    await _flushAndUnmount(tester);
  });

  testWidgets('rejects a zero rate without changing the valuation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = createTestDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const GoldScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byTooltip('Set gold rate'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Enter a rate greater than zero'), findsOneWidget);
    expect(prefs.getInt(kGoldRateCacheKey), isNull);
    expect(find.textContaining('/g (24K) · manual'), findsOneWidget);

    await _flushAndUnmount(tester);
  });
}

/// Clears the snackbar auto-dismiss timer, then unmounts so drift's
/// stream-cancel timers fire before the fake-async test ends.
Future<void> _flushAndUnmount(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 10));
}
