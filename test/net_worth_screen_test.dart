import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/net_worth/net_worth_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Item 2: automatic net worth.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
  });

  tearDown(() => db.close());

  Future<void> pumpScreen(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: NetWorthScreen()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> seedAsset({
    required String name,
    required AssetType type,
    required int valueMinor,
  }) =>
      db.into(db.assets).insert(
            AssetsCompanion.insert(
              name: name,
              type: type,
              currentValueMinor: Value(valueMinor),
              startDateKey: '2024-01-01',
              createdAt: DateTime.now().millisecondsSinceEpoch,
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );

  testWidgets('empty state invites adding an asset', (tester) async {
    await pumpScreen(tester);
    expect(find.text('Net worth'), findsWidgets);
    expect(find.text('Nothing to show yet'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('auto-calculates assets minus liabilities', (tester) async {
    await seedAsset(
      name: 'SBI FD',
      type: AssetType.fixedDeposit,
      valueMinor: 50000000, // ₹5,00,000
    );
    await db.into(db.loans).insert(
          LoansCompanion.insert(
            name: 'Home loan',
            type: LoanType.home,
            principalMinor: 10000000, // ₹1,00,000
            tenureMonths: 24,
            startDate: '2024-01-01',
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );

    await pumpScreen(tester);

    expect(find.text('Net worth'), findsWidgets);
    expect(find.text('SBI FD'), findsOneWidget);
    expect(find.text('Home loan'), findsOneWidget);
    // ₹5,00,000 − ₹1,00,000 = ₹4,00,000.
    expect(find.text('₹4,00,000'), findsWidgets);
    expect(find.text('Debt-to-asset'), findsOneWidget);
    expect(find.text('Liquid ratio'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('privacy mode masks the net-worth figure', (tester) async {
    SharedPreferences.setMockInitialValues({'privacy_mode': true});
    await seedAsset(
      name: 'SBI FD',
      type: AssetType.fixedDeposit,
      valueMinor: 50000000,
    );
    await pumpScreen(tester);
    expect(find.text('₹••••'), findsWidgets);
    expect(find.text('₹5,00,000'), findsNothing);
    await unmount(tester);
  });

  testWidgets('customise sheet toggles categories and presets', (tester) async {
    await seedAsset(
      name: 'Zerodha',
      type: AssetType.stocks,
      valueMinor: 10000000,
    );
    await pumpScreen(tester);

    await tester.tap(find.byTooltip('Customise'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Customise net worth'), findsOneWidget);
    expect(find.text('Liquid'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(find.text('Custom'), findsOneWidget);
    expect(find.text('Market'), findsWidgets);

    // Switch to the Liquid preset: the hero chip reflects it immediately.
    await tester.tap(find.text('Liquid'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('Liquid assets'), findsWidgets);

    await unmount(tester);
  });
}
