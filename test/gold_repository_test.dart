import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart' show AppDatabase;
import 'package:arabinda_money/data/repositories/gold_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/models/gold_holding.dart';

import 'db_helper.dart';

void main() {
  late AppDatabase db;
  late GoldRepository repo;
  late int cashId;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    cashId = await idOfAccount(db, 'Cash');
    repo = GoldRepository(db);
  });

  tearDown(() => db.close());

  GoldHolding holding({
    GoldPurity purity = GoldPurity.k22,
    double grams = 10.5,
    int price = 520000,
    int making = 150000,
    bool isSold = false,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return GoldHolding(
      id: 0,
      dateKey: '2024-01-15',
      purity: purity,
      grams: grams,
      purchasePricePerGramMinor: price,
      makingChargesMinor: making,
      accountId: cashId,
      isSold: isSold,
      createdAt: now,
      updatedAt: now,
    );
  }

  test('insert then read back the mapped holding', () async {
    final id = await repo.insert(holding());
    expect(id, greaterThan(0));

    final saved = await repo.getById(id);
    expect(saved, isNotNull);
    expect(saved!.purity, GoldPurity.k22);
    expect(saved.grams, 10.5);
    expect(saved.investedMinor, 5610000);
    expect(saved.isDemo, isFalse);
  });

  test('active and sold streams partition the portfolio', () async {
    final activeId = await repo.insert(holding());
    final soldId = await repo.insert(holding(isSold: true));

    final active = await repo.watchActive().first;
    final sold = await repo.watchSold().first;
    final all = await repo.watchAll().first;

    expect(active.map((h) => h.id), [activeId]);
    expect(sold.map((h) => h.id), [soldId]);
    expect(all, hasLength(2));
  });

  test('markSold moves a holding to the sold stream', () async {
    final id = await repo.insert(holding());

    final changed = await repo.markSold(
      id: id,
      soldDateKey: '2025-01-10',
      soldPricePerGramMinor: 450000,
    );
    expect(changed, 1);

    expect(await repo.watchActive().first, isEmpty);
    final sold = await repo.watchSold().first;
    expect(sold, hasLength(1));
    expect(sold.single.soldDateKey, '2025-01-10');
    expect(sold.single.soldPricePerGramMinor, 450000);
  });

  test('getSummary uses integer math for invested amounts', () async {
    await repo.insert(holding());
    await repo.insert(holding(grams: 5, price: 580000, making: 50000));
    await repo.insert(holding(isSold: true));

    final summary = await repo.getSummary();

    expect(summary.activeCount, 2);
    expect(summary.soldCount, 1);
    expect(summary.totalGramsMilli, 15500);
    // 10.5 g @ ₹5,200 + ₹1,500 = ₹56,100; 5 g @ ₹5,800 + ₹500 = ₹29,500.
    expect(summary.totalInvestedMinor, 5610000 + 2950000);
  });

  test('delete removes the row', () async {
    final id = await repo.insert(holding());
    expect(await repo.delete(id), 1);
    expect(await repo.getById(id), isNull);
  });
}
