import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/net_worth_repository.dart';
import 'package:arabinda_money/features/net_worth/net_worth_screen.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

import 'db_helper.dart';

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

  testWidgets('empty state invites the first snapshot', (tester) async {
    await pumpScreen(tester);

    expect(find.text('Track your wealth'), findsOneWidget);
    expect(find.text('Add first snapshot'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('renders summary, trend and history for seeded snapshots',
      (tester) async {
    final repo = NetWorthRepository(db);
    await repo.upsert(
      dateKey: '2026-10-01',
      assetsMinor: 50000000, // ₹5,00,000
      liabilitiesMinor: 12000000, // ₹1,20,000
    );
    await repo.upsert(
      dateKey: '2026-11-01',
      assetsMinor: 60000000, // ₹6,00,000
      liabilitiesMinor: 10000000, // ₹1,00,000
    );

    await pumpScreen(tester);

    expect(find.text('Net worth'), findsWidgets);
    expect(find.text('Assets'), findsOneWidget);
    expect(find.text('Liabilities'), findsOneWidget);
    // History + chart both label the months.
    expect(find.text('November 2026'), findsWidgets);
    expect(find.text('October 2026'), findsWidgets);
    // Net worth = 6,00,000 - 1,00,000 = ₹5,00,000.
    expect(find.text('₹5,00,000'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('privacy mode masks net-worth amounts', (tester) async {
    SharedPreferences.setMockInitialValues({'privacy_mode': true});
    final repo = NetWorthRepository(db);
    await repo.upsert(
      dateKey: '2026-11-01',
      assetsMinor: 60000000,
      liabilitiesMinor: 10000000,
    );

    await pumpScreen(tester);

    expect(find.text('₹••••'), findsWidgets);
    expect(find.text('₹5,00,000'), findsNothing);

    await unmount(tester);
  });

  testWidgets('the FAB opens the add-snapshot sheet', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.text('Snapshot'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Add snapshot'), findsOneWidget);
    expect(find.text('Assets'), findsOneWidget);
    expect(find.text('Liabilities'), findsOneWidget);

    await unmount(tester);
  });
}
