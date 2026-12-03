import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';

import 'db_helper.dart';

Future<int> _catId(AppDatabase db, String name) => idOfCategory(db, name);

Future<int> _accId(AppDatabase db, String name) => idOfAccount(db, name);

void main() {
  late AppDatabase db;
  late TransactionRepository repo;

  setUp(() {
    db = createTestDb();
    repo = TransactionRepository(db);
  });

  tearDown(() => db.close());

  test('watchRecent joins category and account display data', () async {
    await seedBasic(db);
    final food = await _catId(db, 'Food');
    final cash = await _accId(db, 'Cash');
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 25000,
        accountId: cash,
        categoryId: food,
        note: 'lunch');

    final rows = await repo.watchRecent(10).first;
    expect(rows, hasLength(1));
    expect(rows.single.tx.amountMinor, 25000);
    expect(rows.single.category?.name, 'Food');
    expect(rows.single.account?.name, 'Cash');
  });

  test('softDelete hides from queries, restore brings back', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final id = await addTx(db,
        kind: TxKind.expense, amountMinor: 100, accountId: cash);

    await repo.softDelete(id);
    expect((await repo.watchFiltered().first), isEmpty);

    await repo.restore(id);
    expect(await repo.watchFiltered().first, hasLength(1));
  });

  test('watchFiltered applies kind and dateKey range', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final food = await _catId(db, 'Food');
    final now = DateTime.now();
    final today = AppDate.dateKey(now);
    final tomorrow = AppDate.dateKey(now.add(const Duration(days: 1)));
    final yesterday =
        AppDate.dateKey(now.subtract(const Duration(days: 1)));

    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 100,
        accountId: cash,
        categoryId: food,
        dateKey: yesterday,
        at: now.subtract(const Duration(days: 1)));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 200,
        accountId: cash,
        categoryId: food,
        dateKey: today);
    await addTx(db,
        kind: TxKind.income,
        amountMinor: 300,
        accountId: cash,
        dateKey: tomorrow,
        at: now.add(const Duration(days: 1)));

    final todayOnly =
        await repo.watchFiltered(startKey: today, endKey: tomorrow).first;
    expect(todayOnly, hasLength(1));
    expect(todayOnly.single.tx.amountMinor, 200);

    final incomeOnly = await repo.watchFiltered(kind: TxKind.income).first;
    expect(incomeOnly, hasLength(1));
    expect(incomeOnly.single.tx.kind, TxKind.income);
  });

  test('watchFiltered filters by account ids', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final hdfc = await _accId(db, 'HDFC');
    await addTx(db, kind: TxKind.expense, amountMinor: 1, accountId: cash);
    await addTx(db, kind: TxKind.expense, amountMinor: 2, accountId: hdfc);

    final rows = await repo.watchFiltered(accountIds: {hdfc}).first;
    expect(rows, hasLength(1));
    expect(rows.single.tx.accountId, hdfc);
  });

  test('duplicate clones the row dated today', () async {
    await seedBasic(db);
    final food = await _catId(db, 'Food');
    final cash = await _accId(db, 'Cash');
    final srcId = await addTx(db,
        kind: TxKind.expense,
        amountMinor: 49900,
        accountId: cash,
        categoryId: food,
        note: 'swiggy biryani',
        at: DateTime.now().subtract(const Duration(days: 3)));

    final newId = await repo.duplicate(srcId);
    expect(newId, isNot(srcId));

    final clone = await (db.select(db.transactions)
          ..where((t) => t.id.equals(newId)))
        .getSingle();
    expect(clone.amountMinor, 49900);
    expect(clone.categoryId, food);
    expect(clone.note, 'swiggy biryani');
    expect(clone.dateKey, AppDate.dateKey(DateTime.now()));
  });

  test('categoryUsage counts entries per category', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final food = await _catId(db, 'Food');
    final transport = await _catId(db, 'Transport');
    await addTx(db,
        kind: TxKind.expense, amountMinor: 1, accountId: cash, categoryId: food);
    await addTx(db,
        kind: TxKind.expense, amountMinor: 2, accountId: cash, categoryId: food);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 3,
        accountId: cash,
        categoryId: transport);

    final usage = await repo.categoryUsage();
    expect(usage[food]!.count, 2);
    expect(usage[transport]!.count, 1);
  });

  test('quickRepeats dedupes by amount+category, newest first', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final food = await _catId(db, 'Food');
    final now = DateTime.now();
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 2000,
        accountId: cash,
        categoryId: food,
        at: now.subtract(const Duration(hours: 5)));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 2000,
        accountId: cash,
        categoryId: food,
        at: now); // same pair, newer
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 5000,
        accountId: cash,
        categoryId: food,
        at: now.subtract(const Duration(hours: 1)));

    final reps = await repo.quickRepeats();
    expect(reps, hasLength(2));
    expect(reps[0].source.tx.amountMinor, 2000); // most recent first
    expect(reps[1].source.tx.amountMinor, 5000);
  });

  test('recentNoteCategoryPairs returns newest-first, skips nulls', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final food = await _catId(db, 'Food');
    final now = DateTime.now();
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 1,
        accountId: cash,
        categoryId: food,
        note: 'chai',
        at: now.subtract(const Duration(hours: 2)));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 2,
        accountId: cash,
        categoryId: food,
        note: 'lunch',
        at: now);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 3,
        accountId: cash,
        note: null); // skipped — no category

    final pairs = await repo.recentNoteCategoryPairs();
    expect(pairs.map((p) => p.$1), ['lunch', 'chai']);
  });

  test('sumByKind respects the dateKey window', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final now = DateTime.now();
    final today = AppDate.dateKey(now);
    final tomorrow = AppDate.dateKey(now.add(const Duration(days: 1)));
    await addTx(db,
        kind: TxKind.expense, amountMinor: 10000, accountId: cash, dateKey: today);
    await addTx(db,
        kind: TxKind.expense, amountMinor: 2500, accountId: cash, dateKey: today);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 999,
        accountId: cash,
        dateKey: AppDate.dateKey(now.subtract(const Duration(days: 9))),
        at: now.subtract(const Duration(days: 9)));

    expect(await repo.sumByKind(TxKind.expense, today, tomorrow), 12500);
    expect(await repo.sumByKind(TxKind.income, today, tomorrow), 0);
  });

  test('inRange is inclusive of start, exclusive of end, newest first',
      () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final food = await _catId(db, 'Food');

    Future<int> add(int minor, DateTime at) => addTx(
          db,
          kind: TxKind.expense,
          amountMinor: minor,
          accountId: cash,
          categoryId: food,
          dateKey: AppDate.dateKey(at),
          at: at,
        );

    await add(100, DateTime(2026, 9, 30, 23, 59));
    await add(200, DateTime(2026, 10, 1, 0, 0));
    final mid = await add(300, DateTime(2026, 10, 15, 12, 0));
    await add(400, DateTime(2026, 10, 31, 23, 59));
    await add(500, DateTime(2026, 11, 1, 0, 0));
    await repo.softDelete(mid);

    final rows = await repo.inRange('2026-10-01', '2026-11-01');
    expect(rows.map((r) => r.tx.amountMinor), [400, 200]);
    expect(rows.every((r) => r.category?.name == 'Food'), isTrue);
  });

  test('allRows returns every live row, newest first', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    Future<int> add(int minor, DateTime at) => addTx(
          db,
          kind: TxKind.expense,
          amountMinor: minor,
          accountId: cash,
          dateKey: AppDate.dateKey(at),
          at: at,
        );

    await add(100, DateTime(2025, 1, 1));
    await add(200, DateTime(2026, 6, 1));
    final deleted = await add(300, DateTime(2026, 7, 1));
    await repo.softDelete(deleted);

    final rows = await repo.allRows();
    expect(rows.map((r) => r.tx.amountMinor), [200, 100]);
  });

  test('search matches note, merchant, category and account names', () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final hdfc = await _accId(db, 'HDFC');
    final food = await _catId(db, 'Food');
    final transport = await _catId(db, 'Transport');

    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 100,
        accountId: cash,
        categoryId: food,
        note: 'swiggy dinner');
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 200,
        accountId: cash,
        categoryId: transport,
        note: 'metro card');
    await addTx(db,
        kind: TxKind.income,
        amountMinor: 300,
        accountId: hdfc,
        categoryId: await _catId(db, 'Salary'),
        note: 'monthly pay');

    Future<List<int>> ids(String query) async => (await repo
            .watchFilteredPaged(query: query, limit: 50)
            .first)
        .map((r) => r.tx.amountMinor)
        .toList();

    // Note, case-insensitive.
    expect(await ids('SWIGGY'), [100]);
    // Category name (joined table).
    expect(await ids('transport'), [200]);
    // Account name (joined table).
    expect(await ids('hdfc'), [300]);
    // Nothing matches.
    expect(await ids('nope'), isEmpty);

    expect(await repo.countFiltered(query: 'swiggy'), 1);
    expect(await repo.countFiltered(query: 'nope'), 0);
  });

  test('countFiltered and watchFilteredPaged agree with soft deletes',
      () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final deleted = await addTx(db,
        kind: TxKind.expense,
        amountMinor: 100,
        accountId: cash,
        note: 'gone');
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 200, accountId: cash, note: 'kept');
    await repo.softDelete(deleted);

    expect(await repo.countFiltered(), 1);
    final rows = await repo.watchFilteredPaged().first;
    expect(rows.map((r) => r.tx.amountMinor), [200]);
  });

  test('watchFilteredPaged returns cumulative pages without duplicates',
      () async {
    await seedBasic(db);
    final cash = await _accId(db, 'Cash');
    final base = DateTime(2026, 6, 1, 12);
    for (var i = 0; i < 60; i++) {
      await addTx(db,
          kind: TxKind.expense,
          amountMinor: i + 1,
          accountId: cash,
          at: base.add(Duration(minutes: i)),
          dateKey: AppDate.dateKey(base.add(Duration(minutes: i))));
    }

    expect(await repo.countFiltered(), 60);

    final first = await repo.watchFilteredPaged(limit: 50, offset: 0).first;
    final second = await repo.watchFilteredPaged(limit: 10, offset: 50).first;
    expect(first, hasLength(50));
    expect(second, hasLength(10));

    final ids = {...first.map((r) => r.tx.id)};
    expect(ids.intersection(second.map((r) => r.tx.id).toSet()), isEmpty);
    expect(ids.length, 50);

    // Newest first: the first page starts at the most recent amount (60).
    expect(first.first.tx.amountMinor, 60);
    expect(second.last.tx.amountMinor, 1);
  });
}
