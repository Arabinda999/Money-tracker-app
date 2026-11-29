import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';

import 'db_helper.dart';

Future<int> _catId(AppDatabase db, String name) => idOfCategory(db, name);

Future<int> _accId(AppDatabase db, String name) => idOfAccount(db, name);

/// Phase 3 dashboard aggregates: category grouping, daily sums, biggest
/// expense, and the inclusive-start / exclusive-end window convention.
void main() {
  late AppDatabase db;
  late TransactionRepository repo;

  setUp(() {
    db = createTestDb();
    repo = TransactionRepository(db);
  });

  tearDown(() => db.close());

  test('spendByCategory groups, sorts desc, null category = uncategorised',
      () async {
    await seedBasic(db);
    final food = await _catId(db, 'Food');
    final transport = await _catId(db, 'Transport');
    final cash = await _accId(db, 'Cash');

    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 10000,
        accountId: cash,
        categoryId: food);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 5000,
        accountId: cash,
        categoryId: food);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 8000,
        accountId: cash,
        categoryId: transport);
    await addTx(db,
        kind: TxKind.expense, amountMinor: 2000, accountId: cash); // no category
    await addTx(db,
        kind: TxKind.income,
        amountMinor: 50000,
        accountId: cash,
        categoryId: await _catId(db, 'Salary')); // income ignored
    final deleted = await addTx(db,
        kind: TxKind.expense,
        amountMinor: 999999,
        accountId: cash,
        categoryId: food);
    await repo.softDelete(deleted); // soft-deleted ignored

    final rows = await repo.spendByCategory('2020-01-01', '2030-01-01');
    expect(rows, hasLength(3));
    expect(rows[0].category?.name, 'Food');
    expect(rows[0].totalMinor, 15000);
    expect(rows[1].category?.name, 'Transport');
    expect(rows[1].totalMinor, 8000);
    expect(rows[2].category, isNull);
    expect(rows[2].totalMinor, 2000);
  });

  test('spendByDay is sparse with per-day sums, income excluded', () async {
    await seedBasic(db);
    final food = await _catId(db, 'Food');
    final cash = await _accId(db, 'Cash');
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 10000,
        accountId: cash,
        categoryId: food,
        dateKey: '2026-11-10',
        at: DateTime(2026, 11, 10, 12));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 5000,
        accountId: cash,
        categoryId: food,
        dateKey: '2026-11-10',
        at: DateTime(2026, 11, 10, 18));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 8000,
        accountId: cash,
        categoryId: food,
        dateKey: '2026-11-12',
        at: DateTime(2026, 11, 12, 9));
    await addTx(db,
        kind: TxKind.income,
        amountMinor: 70000,
        accountId: cash,
        dateKey: '2026-11-12',
        at: DateTime(2026, 11, 12, 9));

    final map = await repo.spendByDay('2026-11-01', '2026-12-01');
    expect(map.keys.toSet(), {'2026-11-10', '2026-11-12'});
    expect(map['2026-11-10'], 15000);
    expect(map['2026-11-12'], 8000);
  });

  test('biggestExpense returns the single largest expense', () async {
    await seedBasic(db);
    final food = await _catId(db, 'Food');
    final cash = await _accId(db, 'Cash');
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 8000,
        accountId: cash,
        categoryId: food,
        note: 'small');
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 20000,
        accountId: cash,
        categoryId: food,
        note: 'big');

    final big = await repo.biggestExpense('2020-01-01', '2030-01-01');
    expect(big, isNotNull);
    expect(big!.tx.amountMinor, 20000);
    expect(big.tx.note, 'big');
    expect(big.category?.name, 'Food');
  });

  test('window bounds: inclusive start, exclusive end', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 1000,
        accountId: cash,
        dateKey: '2026-11-01',
        at: DateTime(2026, 11, 1, 9));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 2000,
        accountId: cash,
        dateKey: '2026-11-09',
        at: DateTime(2026, 11, 9, 9));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 4000,
        accountId: cash,
        dateKey: '2026-11-10', // == endKey → excluded
        at: DateTime(2026, 11, 10, 9));

    expect(
        await repo.sumByKind(TxKind.expense, '2026-11-01', '2026-11-10'), 3000);
    expect(await repo.spendByDay('2026-11-01', '2026-11-10'),
        {'2026-11-01': 1000, '2026-11-09': 2000});
    final big = await repo.biggestExpense('2026-11-01', '2026-11-10');
    expect(big!.tx.amountMinor, 2000);
  });

  test('empty window → empty aggregates', () async {
    await seedBasic(db);
    expect(
        await repo.sumByKind(TxKind.expense, '2020-01-01', '2020-02-01'), 0);
    expect(await repo.spendByCategory('2020-01-01', '2020-02-01'), isEmpty);
    expect(await repo.spendByDay('2020-01-01', '2020-02-01'), isEmpty);
    expect(await repo.biggestExpense('2020-01-01', '2020-02-01'), isNull);
  });
}
