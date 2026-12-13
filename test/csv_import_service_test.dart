import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/import/csv_import_service.dart';
import 'package:dhan_diary/features/import/csv_mapping_presets.dart';

import 'db_helper.dart';

const _header =
    'Date,Type,Category,Account,To account,Amount (INR),'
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
      _csv(['2026-11-04,Expense,Food,ICICI,,99.00,INR,Coffee,']),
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
      _csv(['2026-11-06,Transfer,,HDFC,Cash,5000.00,INR,ATM withdrawal,']),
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
    expect(plan.importCount, 2);
    expect(plan.errorCount, 3);
    expect(plan.errorSamples, hasLength(3));

    await service.execute(plan);
    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(2));
    final good = txs.singleWhere((t) => t.note == 'Good');
    expect(good.amountMinor, 2575);
    // A minus sign is accepted as the debit marker when the type says Expense.
    final negative = txs.singleWhere((t) => t.note == 'Negative');
    expect(negative.kind, TxKind.expense);
    expect(negative.amountMinor, 1000);
  });

  test('requires the essential columns', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    expect(
      () => CsvImportService(db).prepare('Date,Note\n2026-11-01,Hi\n'),
      throwsA(
        isA<CsvImportException>().having(
          (e) => e.message,
          'message',
          contains('Date, Account and an Amount'),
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
    expect(names.where((n) => n.toLowerCase() == 'groceries'), hasLength(1));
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

  test('auto-detects separate debit/credit columns and semicolons', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final service = CsvImportService(db);
    final plan = await service.prepare(
      'Date;Account;Narration;Debit;Credit\n'
      '2026-11-01;Cash;Groceries;425.50;\n'
      '2026-11-02;HDFC;Salary;;50000.00\n',
    );

    expect(plan.totalRows, 2);
    expect(plan.importCount, 2);
    expect(plan.errorCount, 0);

    await service.execute(plan);
    final txs = await db.select(db.transactions).get();
    final groceries = txs.singleWhere((t) => t.note == 'Groceries');
    expect(groceries.kind, TxKind.expense);
    expect(groceries.amountMinor, 42550);
    final salary = txs.singleWhere((t) => t.note == 'Salary');
    expect(salary.kind, TxKind.income);
    expect(salary.amountMinor, 5000000);
  });

  test('never guesses income for an unsigned amount without a type', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    final plan = await CsvImportService(db).prepare(
      'Date,Account,Amount\n'
      '2026-11-01,Cash,425.50\n'
      '2026-11-02,Cash,-20.00\n',
    );

    expect(plan.importCount, 1);
    expect(plan.errorCount, 1);
    expect(plan.errorSamples.single, contains('cannot tell debit from credit'));

    final rows = plan.rows.single;
    expect(rows.kind, TxKind.expense);
    expect(rows.amountMinor, 2000);
  });

  test('decodes UTF-16 text with a BOM', () {
    final source = 'Date,Type,Account,Amount\n2026-11-01,Expense,Cash,10\n';
    final bytes = <int>[0xFF, 0xFE];
    for (final unit in source.codeUnits) {
      bytes
        ..add(unit & 0xFF)
        ..add((unit >> 8) & 0xFF);
    }
    expect(CsvImportService.decodeBytes(Uint8List.fromList(bytes)), source);
  });

  test('undo removes the imported rows and categories it created', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    var snapshots = 0;
    final service = CsvImportService(
      db,
      beforeImport: () async {
        snapshots++;
      },
    );
    final plan = await service.prepare(
      _csv([
        '2026-11-09,Expense,Coffee,Cash,,120.00,INR,Latte,',
        '2026-11-09,Expense,Coffee,Cash,,80.00,INR,Mocha,',
      ]),
    );
    final result = await service.execute(plan);
    expect(snapshots, 1);
    expect(result.imported, 2);
    expect(result.createdCategories, 1);
    expect(await db.select(db.transactions).get(), hasLength(2));

    final removed = await service.undo(result);
    expect(removed, 2);
    expect(await db.select(db.transactions).get(), isEmpty);
    final names = (await db.select(db.categories).get()).map((c) => c.name);
    expect(names, isNot(contains('Coffee')));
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
