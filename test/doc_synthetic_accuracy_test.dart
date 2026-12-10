import 'package:flutter_test/flutter_test.dart';
import 'dart:ui';

import 'package:dhan_diary/features/doc_import/doc_extractor.dart';
import 'package:dhan_diary/features/doc_import/doc_models.dart';
import 'package:dhan_diary/features/doc_import/doc_ocr_service.dart';
import 'package:dhan_diary/domain/models/enums.dart';

/// Synthetic Corpus Accuracy Gate (Step 4)
///
/// This test validates field-level extraction accuracy against a corpus of
/// synthetic sanction letters and asset documents. The test must pass with
/// ≥ 85% field-level accuracy for the build to be considered green.
///
/// Each corpus entry defines:
/// - raw text (simulating OCR output with geometry)
/// - expected DocKind and DocTarget
/// - expected field values with their keys from DocFields
/// - optional: fields that should NOT be present (for negative testing)

/// Corpus entry: text input + expected outcomes
class _CorpusEntry {
  final String name;
  final String text;
  final DocKind expectedKind;
  final DocTarget expectedTarget;
  final Map<String, String> expectedFields; // key -> expected display value
  final List<String> shouldNotContain; // fields that should NOT be extracted
  final bool scriptUnsupportedExpected;

  const _CorpusEntry({
    required this.name,
    required this.text,
    required this.expectedKind,
    required this.expectedTarget,
    required this.expectedFields,
    this.shouldNotContain = const [],
    this.scriptUnsupportedExpected = false,
  });
}

void main() {
  const extractor = DocumentExtractor();

  // Helper to create OcrPageText with mock geometry for each line
  OcrPageText pageWithGeometry(String text, {int page = 1}) {
    final lines = text.split('\n');
    final blocks = <OcrBlock>[];
    var y = 100.0;
    for (final lineText in lines) {
      if (lineText.trim().isEmpty) {
        y += 30;
        continue;
      }
      final line = OcrLine(
        text: lineText,
        boundingBox: Rect.fromLTWH(100, y, lineText.length * 10.0 + 50, 24),
        confidence: 0.95,
      );
      blocks.add(OcrBlock(
        text: lineText,
        lines: [line],
        boundingBox: Rect.fromLTWH(100, y, lineText.length * 10.0 + 50, 24),
      ));
      y += 30;
    }
    return OcrPageText(
      text: text,
      blocks: blocks,
      script: 'test',
      pageNumber: page,
    );
  }

  ExtractionResult extract(String text) =>
      extractor.extract([pageWithGeometry(text)]);

  /// Synthetic corpus of sanction letters and asset documents.
  /// These are completely fabricated; no real PII.
  final corpus = <_CorpusEntry>[
    // ──────────────────────────────────────────────────────────────
    // LOAN SANCTION LETTERS
    // ──────────────────────────────────────────────────────────────

    _CorpusEntry(
      name: 'HDFC Personal Loan — full fields',
      text: '''
HDFC BANK LIMITED
Personal Loan Sanction Letter
Loan Account No: 50100123456789
Borrower Name: Ramesh Kumar
Sanctioned Amount: Rs. 5,00,000
Rate of Interest: 12.5% p.a.
Loan Tenure: 60 months
EMI Amount: ₹11,249
Sanction Date: 15/04/2026
EMI Due Date: 5th of every month
Processing Fee: ₹5,000
GST on Charges: ₹900
Foreclosure Charges: 4%
Minimum Prepayment: ₹25,000
Repayment Mode: NACH
PAN: ABCDE1234F
''',
      expectedKind: DocKind.loanSanction,
      expectedTarget: DocTarget.loan,
      expectedFields: {
        DocFields.lender: 'HDFC',
        DocFields.loanType: 'Personal',
        DocFields.accountLast4: '6789',
        DocFields.borrower: 'Ramesh Kumar',
        DocFields.principal: '₹5,00,000',
        DocFields.annualRate: '12.5%',
        DocFields.rateKind: 'Reducing',
        DocFields.tenure: '60',
        DocFields.emi: '₹11,249',
        DocFields.startDate: '15/04/2026',
        DocFields.dueDay: '5',
        DocFields.processingFee: '₹5,000',
        DocFields.gst: '₹900',
        DocFields.foreclosure: '4%',
        DocFields.minPrepay: '₹25,000',
        DocFields.repaymentMode: 'NACH',
      },
      shouldNotContain: [DocFields.outstanding, DocFields.insurance],
    ),

    _CorpusEntry(
      name: 'SBI Home Loan — derived rate',
      text: '''
State Bank of India
HOME LOAN SANCTION
A/c No: XXXXXXXX4321
Loan Amount: 45,00,000
Tenure: 20 years
EMI: 38,000
Sanction Date: 01/04/2026
''',
      expectedKind: DocKind.loanSanction,
      expectedTarget: DocTarget.loan,
      expectedFields: {
        DocFields.lender: 'State Bank of India',
        DocFields.loanType: 'Home',
        DocFields.accountLast4: '4321',
        DocFields.principal: '₹45,00,000',
        DocFields.tenure: '240',
        DocFields.emi: '₹38,000',
        DocFields.startDate: '01/04/2026',
      },
      shouldNotContain: [
        DocFields.annualRate,
        DocFields.rateKind,
        DocFields.dueDay,
        DocFields.processingFee,
        DocFields.gst,
        DocFields.foreclosure,
        DocFields.minPrepay,
        DocFields.repaymentMode,
        DocFields.borrower,
      ],
    ),

    _CorpusEntry(
      name: 'Bajaj Finserv — flat rate',
      text: '''
Bajaj Finserv
Personal Loan
Loan Amount: 2,00,000
Flat Rate: 14% p.a.
Tenure: 24 months
EMI Amount: 10,667
''',
      expectedKind: DocKind.loanSanction,
      expectedTarget: DocTarget.loan,
      expectedFields: {
        DocFields.lender: 'Bajaj Finserv',
        DocFields.loanType: 'Personal',
        DocFields.principal: '₹2,00,000',
        DocFields.annualRate: '14%',
        DocFields.rateKind: 'Flat',
        DocFields.tenure: '24',
        DocFields.emi: '₹10,667',
      },
      shouldNotContain: [
        DocFields.accountLast4,
        DocFields.borrower,
        DocFields.startDate,
        DocFields.dueDay,
        DocFields.processingFee,
        DocFields.gst,
        DocFields.foreclosure,
        DocFields.minPrepay,
        DocFields.repaymentMode,
      ],
    ),

    _CorpusEntry(
      name: 'ICICI Vehicle Loan — full fields',
      text: '''
ICICI Bank Limited
VEHICLE LOAN SANCTION LETTER
Application No: VLN2026001234
Customer Name: Priya Sharma
Sanctioned Amount: ₹8,50,000
Interest Rate: 9.25% p.a. (Reducing)
Loan Tenure: 84 months
Monthly EMI: ₹13,892
Sanction Date: 22/06/2026
EMI Due Date: 10th of every month
Processing Fee: ₹8,500
GST: ₹1,530
Foreclosure: 3% of outstanding
Min Prepayment: ₹50,000
Repayment: ECS/NACH
Vehicle: Maruti Suzuki Swift VXI
''',
      expectedKind: DocKind.loanSanction,
      expectedTarget: DocTarget.loan,
      expectedFields: {
        DocFields.lender: 'ICICI',
        DocFields.loanType: 'Vehicle',
        DocFields.borrower: 'Priya Sharma',
        DocFields.principal: '₹8,50,000',
        DocFields.annualRate: '9.25%',
        DocFields.rateKind: 'Reducing',
        DocFields.tenure: '84',
        DocFields.emi: '₹13,892',
        DocFields.startDate: '22/06/2026',
        DocFields.dueDay: '10',
        DocFields.processingFee: '₹8,500',
        DocFields.gst: '₹1,530',
        DocFields.foreclosure: '3%',
        DocFields.minPrepay: '₹50,000',
        DocFields.repaymentMode: 'NACH',
      },
      shouldNotContain: [DocFields.accountLast4, DocFields.insurance],
    ),

    _CorpusEntry(
      name: 'Axis Education Loan — with borrower',
      text: '''
Axis Bank
EDUCATION LOAN SANCTION
Loan A/c: 9210XXXXXX5678
Student Name: Ankit Verma
Co-applicant: Rajesh Verma
Course: B.Tech Computer Science
Institute: IIT Delhi
Sanctioned Amount: 20,00,000
Rate of Interest: 8.5% p.a.
Moratorium: 12 months
Tenure: 120 months
EMI: ₹24,789
Sanction Date: 10/07/2026
Processing Fee: ₹10,000
GST: ₹1,800
''',
      expectedKind: DocKind.loanSanction,
      expectedTarget: DocTarget.loan,
      expectedFields: {
        DocFields.lender: 'Axis',
        DocFields.loanType: 'Education',
        DocFields.accountLast4: '5678',
        DocFields.borrower: 'Ankit Verma',
        DocFields.principal: '₹20,00,000',
        DocFields.annualRate: '8.5%',
        DocFields.tenure: '120',
        DocFields.emi: '₹24,789',
        DocFields.startDate: '10/07/2026',
        DocFields.processingFee: '₹10,000',
        DocFields.gst: '₹1,800',
      },
      shouldNotContain: [
        DocFields.rateKind,
        DocFields.dueDay,
        DocFields.foreclosure,
        DocFields.minPrepay,
        DocFields.repaymentMode,
        DocFields.insurance,
      ],
    ),

    _CorpusEntry(
      name: 'PNB Gold Loan — gold type',
      text: '''
Punjab National Bank
GOLD LOAN SANCTION
Loan Account: 4856XXXXXX1234
Customer: Suresh Patel
Pledged Gold: 45 grams, 22K
Sanctioned Amount: 15,00,000
Rate: 10.5% p.a.
Tenure: 12 months
EMI: ₹1,32,500
Date: 05/08/2026
Processing Fee: ₹500
GST: ₹90
''',
      expectedKind: DocKind.loanSanction,
      expectedTarget: DocTarget.loan,
      expectedFields: {
        DocFields.lender: 'Punjab National Bank',
        DocFields.loanType: 'Gold',
        DocFields.accountLast4: '1234',
        DocFields.borrower: 'Suresh Patel',
        DocFields.principal: '₹15,00,000',
        DocFields.annualRate: '10.5%',
        DocFields.tenure: '12',
        DocFields.emi: '₹1,32,500',
        DocFields.startDate: '05/08/2026',
        DocFields.processingFee: '₹500',
        DocFields.gst: '₹90',
      },
      shouldNotContain: [
        DocFields.rateKind,
        DocFields.dueDay,
        DocFields.foreclosure,
        DocFields.minPrepay,
        DocFields.repaymentMode,
        DocFields.insurance,
      ],
    ),

    // ──────────────────────────────────────────────────────────────
    // ASSET DOCUMENTS
    // ──────────────────────────────────────────────────────────────

    _CorpusEntry(
      name: 'Tanishq Gold Bill — weight, purity, total',
      text: '''
Tanishq Jewellers
Gold Bill / Tax Invoice
22K Gold Necklace
Gross Weight: 12.450 g
Net Weight: 12.000 g
Purity: 916
Making Charges: 8,000
Total Amount: 1,05,000
Date: 07/12/2026
''',
      expectedKind: DocKind.goldBill,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'Gold Necklace',
        DocFields.assetType: 'Gold',
        DocFields.invested: '₹1,05,000',
        DocFields.grams: '12.45',
        DocFields.purity: '916',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.annualRate,
        DocFields.emi,
        DocFields.tenure,
      ],
    ),

    _CorpusEntry(
      name: 'SGB Issue — price × quantity',
      text: '''
Sovereign Gold Bond 2025-26 Series II
Issue Price: 7,250
Quantity: 10 grams
Issue Date: 15/09/2025
Coupon Rate: 2.5%
''',
      expectedKind: DocKind.sovereignGoldBond,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'Sovereign Gold Bond',
        DocFields.assetType: 'SGB',
        DocFields.invested: '₹72,500',
        DocFields.units: '10',
        DocFields.annualRate: '2.5%',
        DocFields.startDate: '15/09/2025',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.emi,
        DocFields.tenure,
        DocFields.grams,
        DocFields.purity,
      ],
    ),

    _CorpusEntry(
      name: 'HDFC Fixed Deposit — full fields',
      text: '''
HDFC Bank Fixed Deposit Receipt
Deposit Amount: 2,00,000
Interest Rate: 7.25% p.a.
Tenure: 24 months
Deposit Date: 10/06/2025
Maturity Date: 10/06/2027
Maturity Amount: 2,31,000
''',
      expectedKind: DocKind.fixedDeposit,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'HDFC FD',
        DocFields.assetType: 'Fixed Deposit',
        DocFields.institution: 'HDFC',
        DocFields.invested: '₹2,00,000',
        DocFields.currentValue: '₹2,31,000',
        DocFields.annualRate: '7.25%',
        DocFields.tenure: '24',
        DocFields.startDate: '10/06/2025',
        DocFields.maturity: '10/06/2027',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.emi,
        DocFields.monthly,
        DocFields.units,
        DocFields.grams,
        DocFields.purity,
      ],
    ),

    _CorpusEntry(
      name: 'PPF Statement — PPF asset',
      text: '''
Public Provident Fund Account Statement
Deposit Amount: 1,50,000
Interest Rate: 7.1%
Tenure: 15 years
Start Date: 01/04/2020
''',
      expectedKind: DocKind.ppf,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'PPF Account',
        DocFields.assetType: 'PPF',
        DocFields.invested: '₹1,50,000',
        DocFields.annualRate: '7.1%',
        DocFields.tenure: '180',
        DocFields.startDate: '01/04/2020',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.emi,
        DocFields.currentValue,
        DocFields.maturity,
        DocFields.monthly,
        DocFields.units,
        DocFields.grams,
        DocFields.purity,
      ],
    ),

    _CorpusEntry(
      name: 'LIC Insurance — sum assured as value',
      text: '''
LIC Policy Document
Sum Assured: 10,00,000
Premium Amount: 25,000
Policy Start Date: 01/01/2024
Maturity Date: 01/01/2044
''',
      expectedKind: DocKind.insurance,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'LIC Policy',
        DocFields.assetType: 'Insurance',
        DocFields.institution: 'LIC',
        DocFields.invested: '₹25,000',
        DocFields.currentValue: '₹10,00,000',
        DocFields.startDate: '01/01/2024',
        DocFields.maturity: '01/01/2044',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.annualRate,
        DocFields.emi,
        DocFields.tenure,
        DocFields.monthly,
        DocFields.units,
        DocFields.grams,
        DocFields.purity,
      ],
    ),

    _CorpusEntry(
      name: 'Card Statement — reference only, no number',
      text: '''
HDFC Credit Card Statement
Card Number: 4111 1111 1111 1111
CVV: 123
Total Due: ₹12,345
Minimum Due: ₹620
Payment Due Date: 15/12/2026
''',
      expectedKind: DocKind.cardStatement,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'HDFC Credit Card',
        DocFields.assetType: 'Other',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.annualRate,
        DocFields.emi,
        DocFields.tenure,
        DocFields.accountLast4,
        DocFields.invested,
        DocFields.currentValue,
        DocFields.maturity,
        DocFields.monthly,
        DocFields.units,
        DocFields.grams,
        DocFields.purity,
      ],
    ),

    _CorpusEntry(
      name: 'Mutual Fund Statement — MF asset',
      text: '''
HDFC Mutual Fund
Consolidated Account Statement
Folio: 1234567890
Scheme: HDFC Top 100 Fund - Growth
Units: 1250.456
NAV: ₹642.15
Current Value: 8,02,890
Investment: 5,00,000
Since: 01/04/2022
''',
      expectedKind: DocKind.mutualFund,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'HDFC Top 100 Fund',
        DocFields.assetType: 'Mutual Fund',
        DocFields.institution: 'HDFC',
        DocFields.invested: '₹5,00,000',
        DocFields.currentValue: '₹8,02,890',
        DocFields.units: '1250.456',
        DocFields.startDate: '01/04/2022',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.annualRate,
        DocFields.emi,
        DocFields.tenure,
        DocFields.monthly,
        DocFields.grams,
        DocFields.purity,
        DocFields.maturity,
      ],
    ),

    _CorpusEntry(
      name: 'Stocks/Demat Holding — equity asset',
      text: '''
Zerodha Demat Account
Holding Statement
Client ID: 12345678
RELIANCE: 50 shares @ ₹2,450 = ₹1,22,500
TCS: 30 shares @ ₹3,200 = ₹96,000
Total Portfolio Value: ₹2,18,500
Invested: ₹1,80,000
Since: 15/01/2023
''',
      expectedKind: DocKind.equity,
      expectedTarget: DocTarget.asset,
      expectedFields: {
        DocFields.assetName: 'Stock Portfolio',
        DocFields.assetType: 'Stocks',
        DocFields.institution: 'Zerodha',
        DocFields.invested: '₹1,80,000',
        DocFields.currentValue: '₹2,18,500',
        DocFields.startDate: '15/01/2023',
      },
      shouldNotContain: [
        DocFields.lender,
        DocFields.loanType,
        DocFields.principal,
        DocFields.annualRate,
        DocFields.emi,
        DocFields.tenure,
        DocFields.monthly,
        DocFields.units,
        DocFields.grams,
        DocFields.purity,
        DocFields.maturity,
      ],
    ),
  ];

  // ──────────────────────────────────────────────────────────────
  // ACCURACY GATE TEST
  // ──────────────────────────────────────────────────────────────

  test('Synthetic corpus: field-level accuracy ≥ 85%', () {
    const double threshold = 0.85; // 85% minimum accuracy

    int totalExpectedFields = 0;
    int totalMatchedFields = 0;
    int totalUnexpectedFields = 0;
    final List<String> failures = [];

    for (final entry in corpus) {
      final result = extract(entry.text);

      // Check DocKind and DocTarget
      if (result.kind != entry.expectedKind) {
        failures.add('${entry.name}: DocKind mismatch — got ${result.kind}, expected ${entry.expectedKind}');
      }
      if (result.target != entry.expectedTarget) {
        failures.add('${entry.name}: DocTarget mismatch — got ${result.target}, expected ${entry.expectedTarget}');
      }
      if (result.scriptUnsupported != entry.scriptUnsupportedExpected) {
        failures.add('${entry.name}: scriptUnsupported mismatch — got ${result.scriptUnsupported}, expected ${entry.scriptUnsupportedExpected}');
      }

      // Count expected fields
      for (final expected in entry.expectedFields.entries) {
        totalExpectedFields++;
        final extracted = result.fields[expected.key];
        if (extracted != null) {
          // Compare normalized (ignore minor formatting differences)
          final normalizedExtracted = _normalize(extracted.display);
          final normalizedExpected = _normalize(expected.value);
          if (normalizedExtracted == normalizedExpected) {
            totalMatchedFields++;
          } else {
            failures.add('${entry.name}: ${expected.key} mismatch — got "${extracted.display}", expected "${expected.value}"');
          }
        } else {
          failures.add('${entry.name}: ${expected.key} missing — expected "${expected.value}"');
        }
      }

      // Check shouldNotContain
      for (final key in entry.shouldNotContain) {
        if (result.fields.containsKey(key)) {
          totalUnexpectedFields++;
          failures.add('${entry.name}: unexpected field present — $key = "${result.fields[key]!.display}"');
        }
      }
    }

    final accuracy = totalExpectedFields > 0
        ? totalMatchedFields / totalExpectedFields
        : 1.0;

    // Print summary
    print('\n═══════════════════════════════════════════════');
    print('SYNTHETIC CORPUS ACCURACY GATE');
    print('═══════════════════════════════════════════════');
    print('Total documents tested: ${corpus.length}');
    print('Total expected fields: $totalExpectedFields');
    print('Matched fields: $totalMatchedFields');
    print('Unexpected fields present: $totalUnexpectedFields');
    print('Field-level accuracy: ${(accuracy * 100).toStringAsFixed(1)}%');
    print('Threshold: ${(threshold * 100).toStringAsFixed(1)}%');
    print('═══════════════════════════════════════════════\n');

    if (failures.isNotEmpty) {
      print('FAILURES:');
      for (final f in failures) {
        print('  ✗ $f');
      }
      print('');
    }

    expect(accuracy, greaterThanOrEqualTo(threshold),
        reason: 'Field-level accuracy ${(accuracy * 100).toStringAsFixed(1)}% is below threshold ${(threshold * 100).toStringAsFixed(1)}%');

    // Also ensure no unexpected fields creep in
    expect(totalUnexpectedFields, equals(0),
        reason: '$totalUnexpectedFields unexpected fields were extracted that should not be present');
  });

  // ──────────────────────────────────────────────────────────────
  // PER-DOCUMENT DETAIL TESTS (for debugging)
  // ──────────────────────────────────────────────────────────────

  for (final entry in corpus) {
    test('Corpus: ${entry.name} — kind and target correct', () {
      final result = extract(entry.text);
      expect(result.kind, entry.expectedKind);
      expect(result.target, entry.expectedTarget);
    });
  }
}

/// Normalize a string for comparison: remove currency symbols, spaces, commas.
String _normalize(String s) {
  return s
      .replaceAll('₹', '')
      .replaceAll('Rs.', '')
      .replaceAll('Rs', '')
      .replaceAll(',', '')
      .replaceAll(' ', '')
      .toLowerCase();
}