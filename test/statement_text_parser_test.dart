import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/import/statement_text_parser.dart';

const _parser = StatementTextParser();

void main() {
  group('dates', () {
    test('parses dd/mm/yy and dd-mm-yyyy rows', () {
      final rows = _parser.parse(
        '12/11/26 UPI-SWIGGY 500.00 1,20,000.00\n'
        '13-11-2026 POS-AMAZON 1,299.00 1,18,701.00',
      );

      expect(rows.map((r) => r.date), [
        DateTime(2026, 11, 12),
        DateTime(2026, 11, 13),
      ]);
    });

    test('parses month names and ISO dates', () {
      final rows = _parser.parse(
        '12-Nov-2026 UPI/SWIGGY 500.00 1,20,000.00\n'
        '2026-11-13 POS/AMAZON 1,299.00 80,000.00\n'
        '14 Nov 26 NEFT CR-SALARY 50,000.00 1,30,000.00',
      );

      expect(rows, hasLength(3));
      expect(rows[0].date, DateTime(2026, 11, 12));
      expect(rows[1].date, DateTime(2026, 11, 13));
      expect(rows[2].date, DateTime(2026, 11, 14));
    });

    test('ignores a leading serial number before the date', () {
      final rows = _parser.parse(
        '1. 12/11/26 UPI-SWIGGY 500.00 1,20,000.00\n'
        '2) 13/11/26 POS-AMAZON 1,299.00 1,18,701.00',
      );

      expect(rows, hasLength(2));
      expect(rows.first.date, DateTime(2026, 11, 12));
    });
  });

  group('amounts and kinds', () {
    test('uses the amount before the running balance', () {
      final row = _parser.parse(
        '12/11/26 UPI-SWIGGY-swiggy@ybl-4123456789 12/11/26 500.00 1,20,000.00',
      ).single;

      expect(row.amountMinor, 50000);
      expect(row.kind, TxKind.expense);
      expect(row.description, contains('SWIGGY'));
      expect(row.merchant, 'Swiggy');
    });

    test('accepts amounts with lakh grouping and paise', () {
      final row = _parser.parse(
        '12/11/26 NEFT CR-SALARY-ACME CORP-1234 1,25,000.50 3,45,000.50',
      ).single;

      expect(row.amountMinor, 12500050);
      expect(row.kind, TxKind.income);
    });

    test('detects credits from narration keywords', () {
      final rows = _parser.parse(
        '12/11/26 NEFT CR-SALARY-ACME CORP 50,000.00 1,70,000.00\n'
        '13/11/26 UPI REFUND-AMAZON 299.00 1,70,299.00\n'
        '14/11/26 UPI-SWIGGY 500.00 1,69,799.00',
      );

      expect(rows.map((r) => r.kind), [
        TxKind.income,
        TxKind.income,
        TxKind.expense,
      ]);
    });

    test('keeps paise when the statement prints them', () {
      final row = _parser.parse(
        '12/11/26 POS-AMAZON 1,299.49 40,000.00',
      ).single;

      expect(row.amountMinor, 129949);
    });

    test('handles a narration printed after the amount columns', () {
      final row = _parser.parse(
        '12/11/26 500.00 1,20,000.00 UPI-SWIGGY-swiggy@ybl',
      ).single;

      expect(row.amountMinor, 50000);
      expect(row.description, contains('SWIGGY'));
      expect(row.merchant, 'Swiggy');
    });

    test('joins a row that wraps onto a second printed line', () {
      final row = _parser.parse(
        '12/11/26 UPI-SWIGGY\n'
        '500.00 1,20,000.00',
      ).single;

      expect(row.amountMinor, 50000);
      expect(row.merchant, 'Swiggy');
    });
  });

  group('noise', () {
    test('skips balance carry-forward furniture', () {
      final rows = _parser.parse(
        '01/11/26 OPENING BALANCE 1,00,000.00\n'
        '12/11/26 UPI-SWIGGY 500.00 99,500.00\n'
        '30/11/26 CLOSING BALANCE 99,500.00',
      );

      expect(rows, hasLength(1));
      expect(rows.single.merchant, 'Swiggy');
    });

    test('ignores lines without a date or without an amount', () {
      final rows = _parser.parse(
        'HDFC BANK STATEMENT\n'
        '12/11/26 UPI-SWIGGY 500.00 1,20,000.00\n'
        'This is a footer',
      );

      expect(rows, hasLength(1));
    });

    test('returns nothing for empty text', () {
      expect(_parser.parse(''), isEmpty);
    });
  });

  group('CSV adapter', () {
    test('emits the header and rows the CSV importer understands', () {
      final rows = _parser.parse(
        '12/11/26 UPI-SWIGGY 500.00 1,20,000.00\n'
        '13/11/26 NEFT CR-SALARY-ACME CORP 50.00 1,20,050.00',
      );

      final csv = statementRowsToCsv(rows, accountName: 'HDFC');

      final lines = csv.trim().split('\n');
      expect(
        lines.first,
        'Date,Type,Category,Account,To account,Amount (INR),Currency,Note,Merchant',
      );
      expect(lines[1], contains('2026-11-12,Expense,,HDFC,,500.00,INR,'));
      expect(lines[2], contains('2026-11-13,Income,,HDFC,,50.00,INR,'));
    });

    test('quotes descriptions that contain commas', () {
      final rows = _parser.parse(
        '12/11/26 UPI-ACME, INC-REF 500.00 1,20,000.00',
      );

      final csv = statementRowsToCsv(rows, accountName: 'HDFC');

      expect(csv, contains('"UPI-ACME, INC-REF"'));
    });
  });
}
