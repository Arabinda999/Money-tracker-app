import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/import/csv_import_service.dart';
import 'package:arabinda_money/features/import/pdf_import_service.dart';

import 'db_helper.dart';

Future<Uint8List> _statementPdf(List<String> lines) async {
  final doc = pw.Document();
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            pw.Text(line, style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    ),
  );
  return doc.save();
}

const _lines = [
  'HDFC BANK STATEMENT',
  '12/11/26 UPI-SWIGGY-swiggy@ybl 500.00 1,20,000.00',
  '13/11/26 NEFT CR-SALARY-ACME CORP 50,000.00 1,70,000.00',
];

void main() {
  test('prepares and imports rows onto the selected account', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final hdfc = await idOfAccount(db, 'HDFC');
    final csv = CsvImportService(db);
    final service = PdfImportService(db, csv);

    final plan = await service.prepare(
      await _statementPdf(_lines),
      accountId: hdfc,
    );

    expect(plan.totalRows, 2);
    expect(plan.importCount, 2);
    expect(plan.errorCount, 0);

    await csv.execute(plan);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(2));

    final swiggy = txs.singleWhere((t) => t.note!.contains('SWIGGY'));
    expect(swiggy.kind, TxKind.expense);
    expect(swiggy.amountMinor, 50000);
    expect(swiggy.accountId, hdfc);
    expect(swiggy.merchant, 'Swiggy');
    expect(swiggy.source, DataSource.import);
    expect(swiggy.dateKey, '2026-11-12');

    final salary = txs.singleWhere((t) => t.note!.contains('SALARY'));
    expect(salary.kind, TxKind.income);
    expect(salary.amountMinor, 5000000);
  });

  test('a second import of the same statement is skipped as duplicates',
      () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final hdfc = await idOfAccount(db, 'HDFC');
    final csv = CsvImportService(db);
    final service = PdfImportService(db, csv);
    final bytes = await _statementPdf(_lines);

    await csv.execute(await service.prepare(bytes, accountId: hdfc));

    final again = await service.prepare(bytes, accountId: hdfc);
    expect(again.importCount, 0);
    expect(again.duplicateCount, 2);

    final withoutDedupe = await service.prepare(
      bytes,
      accountId: hdfc,
      skipDuplicates: false,
    );
    expect(withoutDedupe.importCount, 2);
  });

  test('rejects an unknown account', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final service = PdfImportService(db, CsvImportService(db));
    final bytes = await _statementPdf(_lines);

    expect(
      () => service.prepare(bytes, accountId: 9999),
      throwsA(isA<PdfImportException>()),
    );
  });

  test('rejects a statement with no matching transactions', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final hdfc = await idOfAccount(db, 'HDFC');
    final service = PdfImportService(db, CsvImportService(db));
    final bytes = await _statementPdf([
      'HDFC BANK',
      'Account statement summary',
    ]);

    expect(
      () => service.prepare(bytes, accountId: hdfc),
      throwsA(
        isA<PdfImportException>().having(
          (e) => e.message,
          'message',
          contains('No transactions matched'),
        ),
      ),
    );
  });

  test('rejects bytes that are not a PDF', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final hdfc = await idOfAccount(db, 'HDFC');
    final service = PdfImportService(db, CsvImportService(db));

    expect(
      () => service.prepare(
        Uint8List.fromList('not a pdf'.codeUnits),
        accountId: hdfc,
      ),
      throwsA(
        isA<PdfImportException>().having(
          (e) => e.message,
          'message',
          contains('not a PDF'),
        ),
      ),
    );
  });
}
