import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/asset_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/services/net_worth_service.dart';

import 'db_helper.dart';

void main() {
  late AppDatabase db;
  late int hdfcId;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    hdfcId = await idOfAccount(db, 'HDFC');
  });

  tearDown(() => db.close());

  Future<int> seedAsset({
    required String name,
    required AssetType type,
    required int currentValueMinor,
    bool include = true,
  }) =>
      db.into(db.assets).insert(
            AssetsCompanion.insert(
              name: name,
              type: type,
              currentValueMinor: Value(currentValueMinor),
              startDateKey: '2024-01-01',
              includeInNetWorth: Value(include),
              createdAt: DateTime.now().millisecondsSinceEpoch,
              updatedAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );

  test('assets − liabilities, with cash from account balances', () async {
    await addTx(
      db,
      kind: TxKind.income,
      amountMinor: 5000000, // ₹50,000 into HDFC
      accountId: hdfcId,
    );
    await seedAsset(
      name: 'SBI FD',
      type: AssetType.fixedDeposit,
      currentValueMinor: 10500000, // ₹1,05,000
    );
    await db.into(db.loans).insert(
          LoansCompanion.insert(
            name: 'Home loan',
            type: LoanType.home,
            principalMinor: 20000000, // ₹2,00,000
            tenureMonths: 24,
            startDate: '2024-01-01',
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    await db.into(db.personLedger).insert(
          PersonLedgerCompanion.insert(
            personName: 'Ravi',
            direction: LedgerDirection.borrowed,
            amountMinor: 1000000, // ₹10,000
            dateKey: '2024-01-01',
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    await db.into(db.goldHoldings).insert(
          GoldHoldingsCompanion.insert(
            dateKey: '2024-01-01',
            purity: GoldPurity.k22,
            grams: 10,
            purchasePricePerGramMinor: 520000,
            accountId: hdfcId,
            createdAt: DateTime.now().millisecondsSinceEpoch,
            updatedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );

    final b = await NetWorthService(db).compute(
      goldRatePerGramMinor: 720000, // ₹7,200/g 24K
    );

    // Cash ₹50,000 + FD ₹1,05,000 + gold 10g×₹7,200×0.916 = ₹65,952.
    expect(b.assetsMinor, 5000000 + 10500000 + 6595200);
    // Loan ₹2,00,000 + borrowed ₹10,000.
    expect(b.liabilitiesMinor, 20000000 + 1000000);
    expect(b.netMinor, 5000000 + 10500000 + 6595200 - 21000000);
    expect(b.includedCount, 3); // Cash is ₹0 and skipped, HDFC + FD + gold
    expect(b.totalCount, 4); // 2 accounts + gold + 1 asset
  });

  test('liquid preset excludes market assets', () async {
    await seedAsset(
      name: 'Zerodha',
      type: AssetType.stocks,
      currentValueMinor: 10000000,
    );
    await seedAsset(
      name: 'SBI FD',
      type: AssetType.fixedDeposit,
      currentValueMinor: 5000000,
    );

    final total = await NetWorthService(db).compute(
      goldRatePerGramMinor: 720000,
    );
    final liquid = await NetWorthService(db).compute(
      goldRatePerGramMinor: 720000,
      selection: const NetWorthSelection(
        preset: 'liquid',
        includedGroups: NetWorthSelection.liquid,
      ),
    );

    expect(total.assetsMinor, 15000000);
    expect(liquid.assetsMinor, 5000000); // stocks excluded
  });

  test('goal-linked assets are not double counted', () async {
    final assetId = await seedAsset(
      name: 'Goal FD',
      type: AssetType.fixedDeposit,
      currentValueMinor: 5000000,
    );
    await db.into(db.goals).insert(
          GoalsCompanion.insert(
            name: 'Car',
            targetMinor: 5000000,
            linkedAssetId: Value(assetId),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );

    final b = await NetWorthService(db).compute(
      goldRatePerGramMinor: 720000,
    );
    // Asset excluded; only the ₹0 Cash account was counted as a candidate.
    expect(b.assetsMinor, 0);
    expect(b.includedCount, 0);
  });

  test('includeInNetWorth=false is respected', () async {
    await seedAsset(
      name: 'Private',
      type: AssetType.crypto,
      currentValueMinor: 10000000,
      include: false,
    );
    final b = await NetWorthService(db).compute(
      goldRatePerGramMinor: 720000,
    );
    expect(b.assetsMinor, 0);
  });

  test('asset repository groups by category', () async {
    final repo = AssetRepository(db);
    await seedAsset(
      name: 'FD',
      type: AssetType.fixedDeposit,
      currentValueMinor: 100,
    );
    await seedAsset(
      name: 'MF',
      type: AssetType.mutualFund,
      currentValueMinor: 200,
    );
    final groups = await repo.grouped();
    expect(groups[AssetGroup.deposits], hasLength(1));
    expect(groups[AssetGroup.market], hasLength(1));
  });
}
