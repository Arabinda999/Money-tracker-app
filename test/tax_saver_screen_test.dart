import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/tax_saver_service.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';
import 'package:arabinda_money/features/tax_saver/tax_saver_screen.dart';

import 'db_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late int accountId;
  final fy = TaxSaverService.currentFyStartYear(DateTime.now());

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
    accountId = await idOfAccount(db, 'HDFC');
  });

  tearDown(() => db.close());

  Future<void> seedTx({
    required int amountMinor,
    required String merchant,
    String? note,
  }) async {
    final key = '$fy-06-15';
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            kind: TxKind.expense,
            amountMinor: amountMinor,
            categoryId: const Value(null),
            accountId: accountId,
            dateKey: key,
            occurredAt: DateTime.parse(key).millisecondsSinceEpoch,
            merchant: Value(merchant),
            note: Value(note),
            currency: 'INR',
            createdAt: DateTime.parse(key).millisecondsSinceEpoch,
            updatedAt: DateTime.parse(key).millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> pumpScreen(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: TaxSaverScreen()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('empty year shows the hint and all three sections',
      (tester) async {
    await pumpScreen(tester);

    expect(find.text('No tax-relevant entries yet'), findsOneWidget);
    expect(find.text('Total deduction'), findsOneWidget);
    expect(find.text('80C'), findsOneWidget);
    expect(find.text('80D'), findsOneWidget);
    // FY selector reflects the current financial year.
    expect(find.text('FY ${TaxSaverService.fyLabel(fy)}'), findsOneWidget);

    // 24(b) sits below the fold — scroll it into view before asserting.
    await tester.scrollUntilVisible(find.text('24(b)'), 240);
    expect(find.text('24(b)'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('renders contributions and the deductible total', (tester) async {
    await seedTx(amountMinor: 1000000, merchant: 'LIC'); // ₹10,000
    await seedTx(amountMinor: 500000, merchant: 'Star Health insurance'); // ₹5,000
    await seedTx(amountMinor: 2000000, merchant: 'Home loan interest'); // ₹20,000

    await pumpScreen(tester);

    expect(find.text('LIC'), findsWidgets);
    expect(find.text('Star Health insurance'), findsWidgets);
    expect(find.text('80C'), findsOneWidget);
    // Total claimed = 10,000 + 5,000 + 20,000 = ₹35,000.
    expect(find.text('₹35,000'), findsWidgets);
    // The empty hint is gone once there are contributions.
    expect(find.text('No tax-relevant entries yet'), findsNothing);

    await unmount(tester);
  });

  testWidgets('privacy mode masks every amount', (tester) async {
    SharedPreferences.setMockInitialValues({'privacy_mode': true});
    await seedTx(amountMinor: 1000000, merchant: 'LIC');

    await pumpScreen(tester);

    expect(find.text('₹••••'), findsWidgets);
    expect(find.text('₹10,000'), findsNothing);

    await unmount(tester);
  });

  testWidgets('switching financial year reloads the rollup', (tester) async {
    // Seed only last year — visible when the previous FY is selected.
    final lastYear = fy - 1;
    await db.into(db.transactions).insert(
          TransactionsCompanion.insert(
            kind: TxKind.expense,
            amountMinor: 1000000,
            categoryId: const Value(null),
            accountId: accountId,
            dateKey: '$lastYear-06-15',
            occurredAt: DateTime.parse('$lastYear-06-15').millisecondsSinceEpoch,
            merchant: const Value('PPF'),
            note: const Value(null),
            currency: 'INR',
            createdAt: DateTime.parse('$lastYear-06-15').millisecondsSinceEpoch,
            updatedAt: DateTime.parse('$lastYear-06-15').millisecondsSinceEpoch,
          ),
        );

    await pumpScreen(tester);
    // Current FY is empty.
    expect(find.text('No tax-relevant entries yet'), findsOneWidget);

    // Open the FY menu and pick the previous year.
    await tester.tap(find.text('FY ${TaxSaverService.fyLabel(fy)}'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FY ${TaxSaverService.fyLabel(lastYear)}').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('PPF'), findsWidgets);
    expect(find.text('₹10,000'), findsWidgets);

    await unmount(tester);
  });
}
