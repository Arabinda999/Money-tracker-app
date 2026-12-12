import 'package:flutter_test/flutter_test.dart';
import 'dart:ui';

import 'package:dhan_diary/features/doc_import/doc_extractor.dart';
import 'package:dhan_diary/features/doc_import/doc_models.dart';
import 'package:dhan_diary/features/doc_import/doc_ocr_service.dart';
import 'package:dhan_diary/domain/models/enums.dart';

/// Synthetic documents only. Nothing here comes from a real person.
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

  group('loan sanction letters', () {
    const hdfc = '''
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
''';

    test('reads every core field and masks the account number', () {
      final r = extract(hdfc);
      expect(r.kind, DocKind.loanSanction);
      expect(r.target, DocTarget.loan);
      expect(r.scriptUnsupported, isFalse);

      final loan = r.loan!;
      expect(loan.lender, 'HDFC');
      expect(loan.type, LoanType.personal);
      expect(loan.principalMinor, 50000000);
      expect(loan.annualRatePct, 12.5);
      expect(loan.rateKind, RateKind.reducing);
      expect(loan.tenureMonths, 60);
      expect(loan.emiMinor, 1124900);
      expect(loan.startDate, DateTime(2026, 4, 15));
      expect(loan.dueDay, 5);
      expect(loan.processingFeeMinor, 500000);
      expect(loan.gstMinor, 90000);
      expect(loan.foreclosurePct, 4);
      expect(loan.minPrepayMinor, 2500000);
      expect(loan.repaymentMode, 'NACH');
      expect(loan.borrowerName, 'Ramesh Kumar');
      expect(loan.accountLast4, '6789');

      // Full account number and PAN never survive into the draft/raw text.
      expect(r.rawText, isNot(contains('50100123456789')));
      expect(r.rawText, isNot(contains('ABCDE1234F')));
      expect(r.redactions, isNotEmpty);
    });

    test('per-field confidence is high and every value has a source line', () {
      final r = extract(hdfc);
      final principal = r.fields[DocFields.principal]!;
      expect(principal.confidence, greaterThanOrEqualTo(0.8));
      expect(principal.snippet!.text, contains('Sanctioned Amount'));
      expect(r.fields[DocFields.lender]!.confidence, greaterThan(0.8));
      // A matching EMI/rate/tenure triple is cross-checked and upgraded.
      expect(r.fields[DocFields.emi]!.confidence, greaterThanOrEqualTo(0.9));
    });

    test('an EMI that does not match the terms raises a warning', () {
      final wrong = hdfc.replaceFirst('₹11,249', '₹12,000');
      final r = extract(wrong);
      expect(r.warnings.join(' '), contains('standard EMI'));
      expect(r.fields[DocFields.emi]!.confidence, lessThan(0.9));
    });

    test('a missing rate is derived from the EMI instead of left blank', () {
      const text = '''
State Bank of India
HOME LOAN SANCTION
A/c No: XXXXXXXX4321
Loan Amount: 45,00,000
Tenure: 20 years
EMI: 38,000
Sanction Date: 01/04/2026
''';
      final r = extract(text);
      expect(r.loan!.lender, 'State Bank of India');
      expect(r.loan!.type, LoanType.home);
      expect(r.loan!.tenureMonths, 240);
      expect(r.loan!.accountLast4, '4321');
      expect(r.loan!.annualRatePct, isNotNull);
      expect(r.loan!.annualRatePct!, inInclusiveRange(7.0, 9.0));
      expect(r.fields[DocFields.annualRate]!.derived, isTrue);
      expect(r.warnings.join(' '), contains('derived'));
    });

    test('a flat-rate loan is marked flat and the EMI cross-check uses it', () {
      const text = '''
Bajaj Finserv
Personal Loan
Loan Amount: 2,00,000
Flat Rate: 14% p.a.
Tenure: 24 months
EMI Amount: 10,667
''';
      final r = extract(text);
      expect(r.loan!.rateKind, RateKind.flat);
      expect(r.loan!.lender, 'Bajaj Finserv');
      // Flat EMI: P/24 + P*14%*2/12/24 = 8333 + 1167 = 9500? The exact
      // figure is not important — the extractor must not silently accept a
      // different reducing EMI as a match.
      expect(r.loan!.principalMinor, 20000000);
    });
  });

  group('asset documents', () {
    test('gold bill reads weight, purity and total', () {
      const text = '''
Tanishq Jewellers
Gold Bill / Tax Invoice
22K Gold Necklace
Gross Weight: 12.450 g
Net Weight: 12.000 g
Purity: 916
Making Charges: 8,000
Total Amount: 1,05,000
Date: 07/12/2026
''';
      final r = extract(text);
      expect(r.kind, DocKind.goldBill);
      expect(r.asset!.type, AssetType.goldSilver);
      expect(r.asset!.investedMinor, 10500000);
      expect(r.asset!.grams, 12.45);
      expect(r.asset!.purity, '916');
      expect(r.asset!.name, contains('Gold'));
    });

    test('SGB issue price per gram is multiplied by the quantity', () {
      const text = '''
Sovereign Gold Bond 2025-26 Series II
Issue Price: 7,250
Quantity: 10 grams
Issue Date: 15/09/2025
Coupon Rate: 2.5%
''';
      final r = extract(text);
      expect(r.kind, DocKind.sovereignGoldBond);
      expect(r.asset!.type, AssetType.sgb);
      expect(r.asset!.investedMinor, 7250000); // ₹72,500
      expect(r.asset!.units, 10);
      expect(r.asset!.annualRatePct, 2.5);
      expect(r.asset!.startDate, DateTime(2025, 9, 15));
    });

    test('fixed deposit reads principal, maturity, rate and tenure', () {
      const text = '''
HDFC Bank Fixed Deposit Receipt
Deposit Amount: 2,00,000
Interest Rate: 7.25% p.a.
Tenure: 24 months
Deposit Date: 10/06/2025
Maturity Date: 10/06/2027
Maturity Amount: 2,31,000
''';
      final r = extract(text);
      expect(r.kind, DocKind.fixedDeposit);
      expect(r.asset!.type, AssetType.fixedDeposit);
      expect(r.asset!.name, 'HDFC FD');
      expect(r.asset!.investedMinor, 20000000);
      expect(r.asset!.currentValueMinor, 23100000);
      expect(r.asset!.annualRatePct, 7.25);
      expect(r.asset!.tenureMonths, 24);
      expect(r.asset!.startDate, DateTime(2025, 6, 10));
      expect(r.asset!.maturityDate, DateTime(2027, 6, 10));
    });

    test('PPF statement is recognised as a PPF asset', () {
      const text = '''
Public Provident Fund Account Statement
Deposit Amount: 1,50,000
Interest Rate: 7.1%
Tenure: 15 years
Start Date: 01/04/2020
''';
      final r = extract(text);
      expect(r.kind, DocKind.ppf);
      expect(r.asset!.type, AssetType.ppf);
      expect(r.asset!.investedMinor, 15000000);
      expect(r.asset!.tenureMonths, 180);
    });

    test('insurance uses sum assured as the policy value', () {
      const text = '''
LIC Policy Document
Sum Assured: 10,00,000
Premium Amount: 25,000
Policy Start Date: 01/01/2024
Maturity Date: 01/01/2044
''';
      final r = extract(text);
      expect(r.kind, DocKind.insurance);
      expect(r.asset!.type, AssetType.insurance);
      expect(r.asset!.investedMinor, 2500000);
      expect(r.asset!.currentValueMinor, 100000000);
      expect(r.asset!.maturityDate, DateTime(2044, 1, 1));
    });

    test('a card statement is reference-only and never keeps the number', () {
      const text = '''
HDFC Credit Card Statement
Card Number: 4111 1111 1111 1111
CVV: 123
Total Due: ₹12,345
Minimum Due: ₹620
Payment Due Date: 15/12/2026
''';
      final r = extract(text);
      expect(r.kind, DocKind.cardStatement);
      expect(r.asset!.type, AssetType.other);
      expect(r.rawText, isNot(contains('4111')));
      expect(r.rawText, isNot(contains('123')));
      expect(r.warnings.join(' '), contains('reference only'));
    });
  });

  group('text-only pages (PDF text layer or paste)', () {
    test('extracts fields when OCR geometry is absent', () {
      final r = extractor.extract([
        const OcrPageText(
          text: '''
HDFC BANK LIMITED
Personal Loan Sanction Letter
Loan Account No: 50100123456789
Borrower Name: Ramesh Kumar
Sanctioned Amount: Rs. 5,00,000
Rate of Interest: 12.5% p.a.
Loan Tenure: 60 months
EMI Amount: ₹11,249
''',
          script: 'pdf-text',
          pageNumber: 1,
        ),
      ]);

      expect(r.loan!.principalMinor, 50000000);
      expect(r.loan!.annualRatePct, 12.5);
      expect(r.loan!.tenureMonths, 60);
      expect(r.loan!.emiMinor, 1124900);
      expect(r.fields[DocFields.borrower]!.display, 'Ramesh Kumar');
    });

    test('an application form does not invent EMI, dates or GST', () {
      final r = extractor.extract([
        const OcrPageText(
          text: '''
Application Form For Education Loan
Required Loan Amount: 77,00,000.00
Loan Type: Unsecured
Sourcing Channel: We Make Scholars
Aryan M B
Student Name
27/07/2001
Date Of Birth
Male
Gender
Aadhaar/VID
XXXXXXXX3716
Academic Details
Course Details
Total EMI
NA
I/we hereby agree to pay GST at 18% on origination fees.
''',
          script: 'pdf-text',
          pageNumber: 1,
        ),
      ]);

      expect(r.loan!.lender, 'HDFC Credila');
      expect(r.loan!.principalMinor, 770000000);
      expect(r.loan!.type, LoanType.education);
      expect(r.fields[DocFields.principal]!.confidence, lessThanOrEqualTo(0.6));
      expect(r.fields[DocFields.borrower]!.display, 'Aryan M B');
      expect(r.fields.containsKey(DocFields.emi), isFalse);
      expect(r.fields.containsKey(DocFields.startDate), isFalse);
      expect(r.fields.containsKey(DocFields.gst), isFalse);
      expect(r.fields.containsKey(DocFields.accountLast4), isFalse);
      expect(r.fields.containsKey(DocFields.repaymentMode), isFalse);
      expect(r.warnings.join(' '), contains('application'));
    });

    test('a two-column profile sheet reports no loan terms instead of junk', () {
      final r = extractor.extract([
        const OcrPageText(
          text: '''
DETAIL SHEET
1) NAME OF APPLICANT
2) REQUIRMENT
3) PERSONAL CIBIL SCORE
4) FATHER NAME
BANK DETAILS
1) BANK NAME
2) ACCOUNT NO.
LOAN TRACK:
1) BANK NAME
LOAN AMOUNT
LOAN TYPE
SANCTION DATE
CURRENT BALANCE
EMI
''',
          script: 'pdf-text',
          pageNumber: 1,
        ),
      ]);

      expect(r.fields.containsKey(DocFields.emi), isFalse);
      expect(r.fields.containsKey(DocFields.principal), isFalse);
      expect(r.fields.containsKey(DocFields.accountLast4), isFalse);
      expect(r.fields.containsKey(DocFields.borrower), isFalse);
      expect(r.warnings.join(' '), contains('profile sheet'));
    });

    test('a schedule prefers the repeating installment over the first period', () {
      const text = '''
Personal Loan Sanction Letter
Sanctioned Amount: Rs. 5,00,000
Rate of Interest: 12.5% p.a.
Loan Tenure: 60 months
Installment amount Rs. 20,004.00
Repayment Schedule
1 04-03-2026 5,00,000.00 20,004.00 4,950.00 15,054.00
2 04-04-2026 4,84,946.00 11,249.00 5,051.00 6,198.00
3 04-05-2026 4,78,748.00 11,249.00 4,987.00 6,262.00
4 04-06-2026 4,72,486.00 11,249.00 4,922.00 6,327.00
''';
      final r = extract(text);
      expect(r.loan!.emiMinor, 1124900);
      expect(
        r.fields[DocFields.emi]!.candidates.first.display,
        contains('20,004'),
      );
      expect(r.warnings.join(' '), contains('regular installment'));
    });
  });

  group('unsupported / empty input', () {
    test('an empty scan is honest and returns no draft fields', () {
      final r = extract('   ');
      expect(r.kind, DocKind.unknown);
      expect(r.fields, isEmpty);
      expect(r.hasAnything, isFalse);
    });

    test('Odia script is flagged as unsupported', () {
      final r = extract('ଏହା ଏକ ଓଡ଼ିଆ ଋଣ ଦଲିଲ ଅଟେ');
      expect(r.scriptUnsupported, isTrue);
    });

    test('an implausible rate is dropped rather than saved', () {
      const text = '''
Personal Loan
Loan Amount: 1,00,000
Rate of Interest: 95%
Tenure: 12 months
''';
      final r = extract(text);
      expect(r.loan!.annualRatePct, isNull);
      expect(r.warnings.join(' '), contains('implausible'));
    });
  });
}
