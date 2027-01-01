import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/repositories/gold_repository.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/gold_holding.dart';
import 'package:dhan_diary/features/assets/assets_screen.dart';
import 'package:dhan_diary/features/gold/gold_providers.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Fix First #1: the gold summary must label the third tile "Return" (not
/// repeat the percentage as its own label), render the purity chip as
/// "22K - 10 g", and state that the rate is manual plus when it was updated.
void main() {
  testWidgets('gold summary tiles are labelled correctly', (tester) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    SharedPreferences.setMockInitialValues({
      kGoldRateCacheKey: 720000, // ₹7,200/g
      kGoldRateCacheTimeKey: nowMs,
    });
    final prefs = await SharedPreferences.getInstance();
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final cashId = await idOfAccount(db, 'Cash');
    await GoldRepository(db).insert(
      GoldHolding(
        id: 0,
        dateKey: '2024-01-15',
        purity: GoldPurity.k22,
        grams: 10,
        purchasePricePerGramMinor: 520000,
        makingChargesMinor: 0,
        accountId: cashId,
        isSold: false,
        createdAt: nowMs,
        updatedAt: nowMs,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const AssetsScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Use findsWidgets for tiles that might appear twice (e.g. summary + card)
    expect(find.text('Return'), findsWidgets);
    expect(find.text('Gain / loss'), findsWidgets);
    expect(find.text('Total invested'), findsWidgets);

    // Purity chip format: "22K - 10.0 g".
    expect(find.text('22K - 10.0 g'), findsOneWidget);

    // Rate source + last-updated.
    expect(find.textContaining('· manual'), findsOneWidget);
    expect(find.textContaining('updated '), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
