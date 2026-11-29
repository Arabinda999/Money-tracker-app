import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/import/csv_import_service.dart';
import 'package:arabinda_money/features/import/csv_mapping_presets.dart';

import 'db_helper.dart';

const _header = 'Date,Type,Category,Account,To account,Amount (INR),'
    'Currency,Note,Merchant';

String _csv(List<String> rows) => '$_header\n${rows.join('\n')}\n';

void main() {
  test('imports exported rows and creates missing categories', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final service = CsvImportService(db);
    final plan = await service.prepare(
      _csv([
        '2026-11-01,Expense,Food,Cash,,425.50,INR,Groceries,BigBasket',
        '2026-11-02,Expense,Health,HDFC,,1200.00,INR,Checkup,Apollo',
        '2026-11-03,Income,Salary,HDFC,,50000.00,INR,November salary,',
      ]),
    );

    expect(plan.totalRows, 3);
    expect(plan.importCount, 3);
    expect(plan.duplicateCount, 0);
    expect(plan.errorCount, 0);
    expect(plan.newCategories, contains('Health'));

    final result = await service.execute(plan);
    expect(result.imported, 3);
    expect(result.createdCategories, 1);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(3));

    final cash = await idOfAccount(db, 'Cash');
    final hdfc = await idOfAccount(db, 'HDFC');
    final food = await idOfCategory(db, 'Food');
    final health = await idOfCategory(db, 'Health');
    final salary = await idOfCategory(db, 'Salary');

    final groceries = txs.singleWhere((t) => t.note == 'Groceries');
    expect(groceries.kind, TxKind.expense);
    expect(groceries.amountMinor, 42550);
    expect(groceries.accountId, cash);
    expect(groceries.categoryId, food);
    expect(groceries.merchant, 'BigBasket');
    expect(groceries.source, DataSource.import);
    expect(groceries.dateKey, '2026-11-01');

    final checkup = txs.singleWhere((t) => t.note == 'Checkup');
    expect(checkup.accountId, hdfc);
    expect(checkup.categoryId, health);

    final income = txs.singleWhere((t) => t.note == 'November salary');
    expect(income.kind, TxKind.income);
    expect(income.categoryId, salary);
  });

  test('unknown accounts fall back to the first account', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final service = CsvImportService(db);
    final plan = await service.prepare(
      _csv([
        '2026-11-04,Expense,Food,ICICI,,99.00,INR,Coffee,',
      ]),
    );

    expect(plan.importCount, 1);
    expect(plan.fallbackAccounts, {'Cash': 1});

    await service.execute(plan);
    final cash = await idOfAccount(db, 'Cash');
    final tx = await db.select(db.transactions).getSingle();
    expect(tx.accountId, cash);
  });

  test('skips duplicates when the same statement is imported twice', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final source = _csv([
      '2026-11-05,Expense,Food,Cash,,150.00,INR,Lunch,',
      '2026-11-05,Expense,Transport,Cash,,40.00,INR,Auto,',
    ]);
    final service = CsvImportService(db);

    final first = await service.prepare(source);
    expect(first.importCount, 2);
    await service.execute(first);

    final second = await service.prepare(source);
    expect(second.totalRows, 2);
    expect(second.importCount, 0);
    expect(second.duplicateCount, 2);
    expect(second.canImport, isFalse);

    // Turning duplicate skipping off makes them importable again.
    final third = await service.prepare(source, skipDuplicates: false);
    expect(third.importCount, 2);
    expect(third.duplicateCount, 0);
    expect(await db.select(db.transactions).get(), hasLength(2));
  });

  test('parses transfers with a second account', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final service = CsvImportService(db);
    final plan = await service.prepare(
      _csv([
        '2026-11-06,Transfer,,HDFC,Cash,5000.00,INR,ATM withdrawal,',
      ]),
    );

    expect(plan.importCount, 1);
    await service.execute(plan);

    final hdfc = await idOfAccount(db, 'HDFC');
    final cash = await idOfAccount(db, 'Cash');
    final tx = await db.select(db.transactions).getSingle();
    expect(tx.kind, TxKind.transfer);
    expect(tx.accountId, hdfc);
    expect(tx.toAccountId, cash);
    expect(tx.categoryId, isNull);
    expect(tx.amountMinor, 500000);
  });

  test('rejects malformed rows but imports the good ones', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final service = CsvImportService(db);
    final plan = await service.prepare(
      _csv([
        'not-a-date,Expense,Food,Cash,,10.00,INR,Bad date,',
        '2026-11-07,Donation,Food,Cash,,10.00,INR,Bad type,',
        '2026-11-07,Expense,Food,Cash,,-10.00,INR,Negative,',
        '2026-11-07,Expense,Food,Cash,,0.00,INR,Zero,',
        '2026-11-07,Expense,Food,Cash,,25.75,INR,Good,',
      ]),
    );

    expect(plan.totalRows, 5);
    expect(plan.importCount, 1);
    expect(plan.errorCount, 4);
    expect(plan.errorSamples, hasLength(4));

    await service.execute(plan);
    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    expect(txs.single.note, 'Good');
    expect(txs.single.amountMinor, 2575);
  });

  test('requires the four essential columns', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    expect(
      () => CsvImportService(db).prepare('Date,Note\n2026-11-01,Hi\n'),
      throwsA(
        isA<CsvImportException>().having(
          (e) => e.message,
          'message',
          contains('Date, Type, Account and Amount'),
        ),
      ),
    );
  });

  test('canonicalises preset aliases instead of creating duplicates', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final service = CsvImportService(db);
    // The seeded category is "Food"; the alias should reuse it.
    final plan = await service.prepare(
      _csv([
        '2026-11-08,Expense,food,Cash,,80.00,INR,Tea,',
        '2026-11-08,Expense,groceries,Cash,,200.00,INR,Milk,',
      ]),
    );

    expect(plan.importCount, 2);
    expect(plan.newCategories, ['Groceries']);

    await service.execute(plan);
    final categories = await db.select(db.categories).get();
    final names = categories.map((c) => c.name).toList();
    expect(names.where((n) => n.toLowerCase() == 'food'), hasLength(1));
    expect(names, contains('Groceries'));
    expect(
      names.where((n) => n.toLowerCase() == 'groceries'),
      hasLength(1),
    );
  });

  test('honours a header-less custom column mapping', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final preset = CsvMappingPreset(
      name: 'My bank',
      key: 'my_bank',
      dateColumn: 0,
      typeColumn: 2,
      amountColumn: 1,
      accountColumn: 3,
      noteColumn: 4,
      dateFormat: 'dd/MM/yyyy',
      hasHeader: false,
      createdAt: 1,
    );

    final service = CsvImportService(db);
    final plan = await service.prepare(
      '01/11/2026,425.50,Expense,Cash,BigBasket\n'
      '02/11/2026,1200.00,Expense,HDFC,Apollo\n',
      preset: preset,
    );

    expect(plan.totalRows, 2);
    expect(plan.importCount, 2);
    expect(plan.errorCount, 0);

    await service.execute(plan);
    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(2));
    final groceries = txs.firstWhere((t) => t.note == 'BigBasket');
    expect(groceries.amountMinor, 42550);
    expect(groceries.dateKey, '2026-11-01');
  });

  test('columnLabels reads the header row', () {
    expect(
      CsvImportService.columnLabels(
        'Date,Type,Amount (INR)\n2026-11-01,Expense,10\n',
      ),
      ['Date', 'Type', 'Amount (INR)'],
    );
    expect(CsvImportService.columnLabels(''), isEmpty);
  });
}
