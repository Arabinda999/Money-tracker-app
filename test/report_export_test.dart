import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/reports/export_service.dart';

/// CSV structure/escaping and PDF generation (with bundled ₹-capable fonts).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const food = Category(
    id: 1,
    name: 'Food',
    kind: CategoryKind.expense,
    emoji: '🍔',
    colorValue: 0xFFE05780,
    sortOrder: 0,
    isDefault: true,
    isArchived: false,
    keywords: 'swiggy',
  );

  TxWithRefs row({
    required int id,
    required String dateKey,
    required int amountMinor,
    TxKind kind = TxKind.expense,
    Category? category = food,
    int? toAccountId,
    String? note,
    String? merchant,
    String currency = 'INR',
  }) {
    final at = AppDate.parseKey(dateKey).millisecondsSinceEpoch;
    return TxWithRefs(
      Transaction(
        id: id,
        kind: kind,
        amountMinor: amountMinor,
        categoryId: category?.id,
        accountId: 2,
        toAccountId: toAccountId,
        dateKey: dateKey,
        occurredAt: at,
        note: note,
        merchant: merchant,
        currency: currency,
        fxRate: 1,
        isDemo: false,
        source: DataSource.manual,
        createdAt: at,
        updatedAt: at,
      ),
      category,
      null,
    );
  }

  group('buildTransactionsCsv', () {
    final rows = [
      row(
        id: 3,
        dateKey: '2026-11-19',
        amountMinor: 125050,
        merchant: 'Swiggy',
        note: 'Team lunch, "big" order',
      ),
      row(
        id: 1,
        dateKey: '2026-11-01',
        amountMinor: 500000,
        kind: TxKind.income,
        category: null,
      ),
      row(
        id: 2,
        dateKey: '2026-11-10',
        amountMinor: 200000,
        kind: TxKind.transfer,
        category: null,
        toAccountId: 3,
        note: 'To savings\nsecond line',
        currency: 'INR',
      ),
    ];

    test('starts with a UTF-8 BOM and a stable header', () {
      final csv = buildTransactionsCsv(rows, {2: 'HDFC', 3: 'ICICI'});
      expect(csv.startsWith('\uFEFF'), isTrue);
      final lines = csv.split('\n');
      expect(
        lines.first,
        '\uFEFFDate,Type,Category,Account,To account,Amount (INR),Currency,Note,Merchant',
      );
    });

    test('sorts ascending by date and formats amounts with two decimals', () {
      final csv = buildTransactionsCsv(rows, {2: 'HDFC', 3: 'ICICI'});
      // A quoted newline means we cannot split naively, so compare positions.
      expect(csv.indexOf('2026-11-01,Income,'), greaterThan(0));
      expect(csv.indexOf('2026-11-01,Income,'),
          lessThan(csv.indexOf('2026-11-10,Transfer')));
      expect(csv.indexOf('2026-11-10,Transfer'),
          lessThan(csv.indexOf('2026-11-19,Expense')));
      expect(csv, contains('2026-11-10,Transfer,,HDFC,ICICI,2000.00,'));
      expect(csv, contains('2026-11-19,Expense,Food,HDFC,,1250.50,'));
    });

    test('escapes commas, quotes and newlines', () {
      final csv = buildTransactionsCsv(rows, {2: 'HDFC', 3: 'ICICI'});
      expect(csv, contains('"Team lunch, ""big"" order"'));
      expect(csv, contains('"To savings\nsecond line"'));
      expect(csv, contains(',Swiggy'));
    });

    test('writes empty cells for missing optional fields', () {
      final csv = buildTransactionsCsv(
        [row(id: 1, dateKey: '2026-11-01', amountMinor: 100, category: null)],
        {2: 'HDFC'},
      );
      final dataLine = csv.split('\n')[1];
      expect(dataLine, '2026-11-01,Expense,,HDFC,,1.00,INR,,');
    });
  });

  group('buildPdfBytes', () {
    final rows = [
      row(
        id: 1,
        dateKey: '2026-11-03',
        amountMinor: 12500,
        note: 'Lunch at ₹500 café',
        merchant: 'Swiggy',
      ),
      row(
        id: 2,
        dateKey: '2026-11-14',
        amountMinor: 99000,
        merchant: 'Amazon',
      ),
      row(
        id: 3,
        dateKey: '2026-11-15',
        amountMinor: 500000,
        kind: TxKind.income,
        category: null,
        note: 'November salary',
      ),
    ];

    testWidgets('produces a valid monthly PDF with Unicode fonts',
        (tester) async {
      final bytes = await buildPdfBytes(
        request: ExportRequest(
          format: ExportFormat.pdf,
          range: ExportRangeKind.month,
          anchorMonth: DateTime(2026, 11, 1),
          anchorYear: 2026,
        ),
        rows: rows,
        profileName: 'Arabinda',
        generatedAt: DateTime(2026, 11, 19, 10, 30),
      );
      expect(bytes.length, greaterThan(4000));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    });

    testWidgets('produces all-time and yearly PDFs without throwing',
        (tester) async {
      for (final request in [
        ExportRequest(
          format: ExportFormat.pdf,
          range: ExportRangeKind.year,
          anchorMonth: DateTime(2026, 11, 1),
          anchorYear: 2026,
        ),
        ExportRequest(
          format: ExportFormat.pdf,
          range: ExportRangeKind.all,
          anchorMonth: DateTime(2026, 11, 1),
          anchorYear: 2026,
        ),
      ]) {
        final bytes = await buildPdfBytes(
          request: request,
          rows: rows,
          profileName: 'Arabinda',
          generatedAt: DateTime(2026, 11, 19, 10, 30),
        );
        expect(bytes.length, greaterThan(4000));
        expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      }
    });

    test('format names match the chosen export file extension', () {
      expect(utf8.encode('ok'), isNotEmpty);
      expect(ExportFormat.csv.name, 'csv');
      expect(ExportFormat.pdf.name, 'pdf');
    });
  });
}
