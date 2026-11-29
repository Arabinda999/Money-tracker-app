import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/features/gst_scanner/gst_invoice_parser.dart';
import 'package:arabinda_money/domain/models/enums.dart';

void main() {
  group('GstInvoiceParser', () {
    const parser = GstInvoiceParser();

    test('extracts GSTIN, HSN, date, invoice number', () {
      final text = '''
ABC PRIVATE LIMITED
GSTIN: 27AAACA1234A1Z5
HSN: 995411
Invoice No: INV-2026/00123
Date: 12/11/2026
Taxable Value: 1,00,000.00
CGST: 9,000.00
SGST: 9,000.00
Grand Total: 1,18,000.00
''';

      final inv = parser.parse(text);

      expect(inv.gstin, '27AAACA1234A1Z5');
      expect(inv.hsn, '995411');
      expect(inv.invoiceNumber, 202600123);
      expect(inv.invoiceDate, DateTime(2026, 11, 12));
      expect(inv.taxableAmountMinor, 10000000);
      expect(inv.cgstMinor, 900000);
      expect(inv.sgstMinor, 900000);
      expect(inv.grandTotalMinor, 11800000);
      expect(inv.supplyType, 'intra-state');
    });

    test('handles inter-state IGST invoice', () {
      final text = '''
XYZ ENTERPRISES
GSTIN: 29BBBCB2345B2Z6
SAC: 998314
Invoice #: 4567/2026
Dated: 15-11-2026
Assessable Amt: 50,000.00
IGST: 9,000.00
Total GST: 9,000.00
Amount Payable: 59,000.00
''';

      final inv = parser.parse(text);

      expect(inv.gstin, '29BBBCB2345B2Z6');
      expect(inv.hsn, '998314');
      expect(inv.invoiceNumber, 45672026);
      expect(inv.invoiceDate, DateTime(2026, 11, 15));
      expect(inv.taxableAmountMinor, 5000000);
      expect(inv.igstMinor, 900000);
      expect(inv.totalTaxMinor, 900000);
      expect(inv.grandTotalMinor, 5900000);
      expect(inv.supplyType, 'inter-state');
    });

    test('parses lakh-grouped amounts and paise', () {
      final text = '''
Test
Taxable Amount: 12,34,567.89
CGST: 1,11,111.11
SGST: 1,11,111.11
Total: 14,56,790.11
''';

      final inv = parser.parse(text);

      expect(inv.taxableAmountMinor, 123456789);
      expect(inv.cgstMinor, 11111111);
      expect(inv.sgstMinor, 11111111);
      expect(inv.grandTotalMinor, 145679011);
    });

    test('falls back to 15-char alnum scan for GSTIN if label missing', () {
      final text = 'Supplier: 27AAACA1234A1Z5 Buyer: 29BBBCB2345B2Z6';
      final inv = parser.parse(text);
      expect(inv.gstin, '27AAACA1234A1Z5'); // first match
    });

    test('rejects invalid GSTIN state code', () {
      final text = 'GSTIN: 99AAACA1234A1Z5'; // 99 is not a valid state
      final inv = parser.parse(text);
      // Should not match the invalid one
      expect(inv.gstin, isNull);
    });

    test('returns nulls for missing fields', () {
      final text = 'Just some random text without any invoice fields.';
      final inv = parser.parse(text);
      expect(inv.gstin, isNull);
      expect(inv.hsn, isNull);
      expect(inv.invoiceNumber, isNull);
      expect(inv.invoiceDate, isNull);
      expect(inv.taxableAmountMinor, isNull);
      expect(inv.grandTotalMinor, isNull);
    });

    test('invoiceToPrefill creates a valid prefill', () {
      final inv = GstInvoice(
        gstin: '27AAACA1234A1Z5',
        hsn: '995411',
        invoiceNumber: 123,
        invoiceDate: DateTime(2026, 11, 12),
        taxableAmountMinor: 10000000,
        cgstMinor: 900000,
        sgstMinor: 900000,
        grandTotalMinor: 11800000,
        rawText: 'raw',
      );

      final prefill = invoiceToPrefill(inv);

      expect(prefill, isNotNull);
      expect(prefill!.amountMinor, 11800000);
      expect(prefill.kind, TxKind.expense);
      expect(prefill.source, DataSource.import);
      expect(prefill.note, contains('GSTIN: 27AAACA1234A1Z5'));
      expect(prefill.note, contains('HSN: 995411'));
      expect(prefill.date, DateTime(2026, 11, 12));
    });

    test('invoiceToPrefill falls back to taxable amount if no grand total', () {
      final inv = GstInvoice(
        taxableAmountMinor: 10000000,
        rawText: 'raw',
      );

      final prefill = invoiceToPrefill(inv);
      expect(prefill!.amountMinor, 10000000);
    });

    test('invoiceToPrefill returns null if no amount at all', () {
      final inv = GstInvoice(rawText: 'raw');
      expect(invoiceToPrefill(inv), isNull);
    });
  });

  group('GstInvoiceParser - Line Items', () {
    const parser = GstInvoiceParser();

    test('parses intra-state line items with CGST and SGST', () {
      final text = '''
      ABC PRIVATE LIMITED
      GSTIN: 27AAACA1234A1Z5
      Invoice No: INV-001
      Date: 12/11/2026
      
      Description          HSN    Qty   Unit  Rate      Taxable    CGST(9%)  SGST(9%)  Total
      Professional Serv.   998314  1     Nos  50000.00  50000.00   4500.00   4500.00   59000.00
      Consulting           998314  2     Hrs  15000.00  30000.00   2700.00   2700.00   35400.00
      
      Taxable Value: 80,000.00
      CGST: 7,200.00
      SGST: 7,200.00
      Grand Total: 94,400.00
      ''';

      final inv = parser.parse(text);

      expect(inv.lineItems.length, 2);
      
      // First line item
      final item1 = inv.lineItems[0];
      expect(item1.description, contains('PROFESSIONAL'));
      expect(item1.hsnSac, '998314');
      expect(item1.quantity, 1);
      // Unit not captured in heuristic parsing
      expect(item1.rateMinor, 5000000);
      expect(item1.taxableAmountMinor, 5000000);
      expect(item1.cgstMinor, 450000);
      expect(item1.sgstMinor, 450000);
      expect(item1.cgstRate, 9.0);
      expect(item1.sgstRate, 9.0);
      expect(item1.supplyType, 'intra-state');
      expect(item1.isExempt, false);

      // Second line item
      final item2 = inv.lineItems[1];
      expect(item2.description, contains('CONSULTING'));
      expect(item2.hsnSac, '998314');
      expect(item2.quantity, 2);
      expect(item2.rateMinor, 1500000);
      expect(item2.taxableAmountMinor, 3000000);
      expect(item2.cgstMinor, 270000);
      expect(item2.sgstMinor, 270000);
      expect(item2.cgstRate, 9.0);
      expect(item2.sgstRate, 9.0);

      // Sums should match header
      expect(inv.lineItemsTaxableSum, 8000000);
      expect(inv.lineItemsCgstSum, 720000);
      expect(inv.lineItemsSgstSum, 720000);
    });

    test('parses inter-state line items with IGST', () {
      final text = '''
      XYZ ENTERPRISES
      GSTIN: 29BBBCB2345B2Z6
      Invoice #: 4567
      Dated: 15-11-2026
      
      Item           SAC    Qty  Rate      Taxable     IGST(18%)   Total
      Software Dev   998314 1    100000.00 100000.00  18000.00   118000.00
      Support        998314 1    50000.00  50000.00   9000.00    59000.00
      
      Assessable Amt: 1,50,000.00
      IGST: 27,000.00
      Total GST: 27,000.00
      Amount Payable: 1,77,000.00
      ''';

      final inv = parser.parse(text);

      expect(inv.lineItems.length, 2);
      
      final item1 = inv.lineItems[0];
      expect(item1.description, contains('SOFTWARE'));
      expect(item1.hsnSac, '998314');
      expect(item1.taxableAmountMinor, 10000000);
      expect(item1.igstMinor, 1800000);
      expect(item1.igstRate, 18.0);
      expect(item1.supplyType, 'inter-state');

      final item2 = inv.lineItems[1];
      expect(item2.description, contains('SUPPORT'));
      expect(item2.taxableAmountMinor, 5000000);
      expect(item2.igstMinor, 900000);
      expect(item2.igstRate, 18.0);

      expect(inv.lineItemsTaxableSum, 15000000);
      expect(inv.lineItemsIgstSum, 2700000);
    });

    test('parses mixed taxable and exempt line items', () {
      final text = '''
      HOSPITAL SERVICES
      GSTIN: 27AAACH1234H1Z5
      Invoice: HOSP-001
      Date: 01/12/2026
      
      Particulars           HSN    Qty  Rate    Taxable    CGST(9%)  SGST(9%)  Total
      Room Charges          999311 2    5000    10000.00   900.00    900.00    11800.00
      Doctor Consultation   999312 1    2000    2000.00    0.00      0.00      2000.00
      Medicines (Exempt)    300490 1    500     500.00     0.00      0.00      500.00
      
      Taxable Value: 12,500.00
      CGST: 900.00
      SGST: 900.00
      Exempt: 500.00
      Grand Total: 14,800.00
      ''';

      final inv = parser.parse(text);

      expect(inv.lineItems.length, 3);
      
      // Taxable lines
      expect(inv.lineItems[0].isExempt, false);
      expect(inv.lineItems[0].hasTax, true);
      expect(inv.lineItems[0].taxableAmountMinor, 1000000);
      
      expect(inv.lineItems[1].isExempt, false);
      expect(inv.lineItems[1].hasTax, true);
      expect(inv.lineItems[1].taxableAmountMinor, 200000);
      
      // Exempt line
      expect(inv.lineItems[2].isExempt, true);
      expect(inv.lineItems[2].hasTax, false);
      expect(inv.lineItems[2].taxableAmountMinor, 50000);
      expect(inv.lineItems[2].supplyType, 'exempt');
    });

    test('parses line items with per-line HSN/SAC codes', () {
      final text = '''
      MULTI PRODUCT INVOICE
      GSTIN: 27AAACM1234M1Z5
      Inv: MP-001
      Date: 10/11/2026
      
      Description              HSN/SAC  Qty  Rate      Taxable    CGST  SGST  Total
      Laptop                   847130   1    50000.00  50000.00   4500  4500  59000.00
      Mouse                    847160   2    500.00    1000.00    90    90    1180.00
      Software License         997331   1    20000.00  20000.00   1800  1800  23600.00
      
      Taxable: 71,000.00
      CGST: 6,390.00
      SGST: 6,390.00
      Grand Total: 83,780.00
      ''';

      final inv = parser.parse(text);

      expect(inv.lineItems.length, 3);
      expect(inv.lineItems[0].hsnSac, '847130');
      expect(inv.lineItems[1].hsnSac, '847160');
      expect(inv.lineItems[2].hsnSac, '997331');
      
      // All should be intra-state
      for (final item in inv.lineItems) {
        expect(item.supplyType, 'intra-state');
        expect(item.cgstRate, 9.0);
        expect(item.sgstRate, 9.0);
      }
    });

    test('handles invoice without line items gracefully', () {
      final text = '''
      SIMPLE INVOICE
      GSTIN: 27AAACS1234S1Z5
      Date: 01/01/2026
      Taxable: 10000.00
      CGST: 900.00
      SGST: 900.00
      Total: 11800.00
      ''';

      final inv = parser.parse(text);

      expect(inv.lineItems, isEmpty);
      expect(inv.lineItemsTaxableSum, isNull);
    });

    test('computes line item total amounts', () {
      final item = GstInvoiceLineItem(
        description: 'Test Item',
        taxableAmountMinor: 1000000,
        cgstMinor: 90000,
        sgstMinor: 90000,
        igstMinor: null,
      );

      expect(item.totalTaxMinor, 180000);
      expect(item.totalAmountMinor, 1180000);
      expect(item.hasTax, true);
      expect(item.supplyType, 'intra-state');
    });

    test('computes exempt line item correctly', () {
      final item = GstInvoiceLineItem(
        description: 'Exempt Item',
        taxableAmountMinor: 50000,
        isExempt: true,
      );

      expect(item.totalTaxMinor, 0);
      expect(item.totalAmountMinor, 50000);
      expect(item.hasTax, false);
      expect(item.supplyType, 'exempt');
    });

    test('invoiceToPrefill includes line item summary in note', () {
      final inv = GstInvoice(
        gstin: '27AAACA1234A1Z5',
        invoiceNumber: 123,
        invoiceDate: DateTime(2026, 11, 12),
        grandTotalMinor: 11800000,
        lineItems: [
          GstInvoiceLineItem(
            description: 'Item 1',
            taxableAmountMinor: 5000000,
            cgstMinor: 450000,
            sgstMinor: 450000,
            hsnSac: '998314',
          ),
          GstInvoiceLineItem(
            description: 'Item 2',
            taxableAmountMinor: 5000000,
            cgstMinor: 450000,
            sgstMinor: 450000,
            hsnSac: '998314',
          ),
          GstInvoiceLineItem(
            description: 'Exempt Item',
            taxableAmountMinor: 100000,
            isExempt: true,
            hsnSac: '999999',
          ),
        ],
        rawText: 'raw',
      );

      final prefill = invoiceToPrefill(inv);

      expect(prefill, isNotNull);
      expect(prefill!.note, contains('2 taxable line(s)'));
      expect(prefill.note, contains('1 exempt line(s)'));
      expect(prefill.note, contains('HSN: 998314, 999999'));
    });
  });
}