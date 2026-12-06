import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/core/theme/app_theme.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/gold_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/models/gold_holding.dart';
import 'package:arabinda_money/features/assets/assets_screen.dart';
import 'package:arabinda_money/features/gold/gold_providers.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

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

    expect(find.text('Return'), findsOneWidget);
    expect(find.text('P&L'), findsOneWidget);
    expect(find.text('Invested'), findsOneWidget);

    // Purity chip format: "22K - 10.0 g".
    expect(find.text('22K - 10.0 g'), findsOneWidget);

    // Rate source + last-updated.
    expect(find.textContaining('· manual'), findsOneWidget);
    expect(find.textContaining('updated '), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
