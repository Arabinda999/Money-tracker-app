import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/features/doc_import/doc_text.dart';

void main() {
  group('normalisation', () {
    test('Devanagari and Odia digits become ASCII', () {
      expect(normalizeDocumentText('१२३ ४५६'), '123 456');
      expect(normalizeDocumentText('୧୨୩ ୪୫୬'), '123 456');
    });

    test('non-breaking spaces and dashes are normalised', () {
      expect(normalizeDocumentText('1\u00a0000'), '1 000');
      expect(normalizeDocumentText('2026\u20132027'), '2026-2027');
    });

    test('Odia script is detected, Devanagari is not mistaken for it', () {
      expect(looksLikeOdia('ଏହା ଏକ ଓଡ଼ିଆ ଦଲିଲ ଅଟେ'), isTrue);
      expect(looksLikeOdia('यह एक हिंदी दस्तावेज है'), isFalse);
    });
  });

  group('Indian money', () {
    test('reads rupee-prefixed Indian grouping', () {
      expect(parseIndianMoneyMinor('₹1,23,456.78'), 12345678);
      expect(parseIndianMoneyMinor('Rs. 5,00,000/-'), 50000000);
      expect(parseIndianMoneyMinor('INR 45,00,000'), 450000000);
    });

    test('reads lakh / crore / k suffixes', () {
      expect(parseIndianMoneyMinor('5 lakh'), 50000000);
      expect(parseIndianMoneyMinor('1.2 crore'), 1200000000);
      expect(parseIndianMoneyMinor('75k'), 7500000);
    });

    test('formats Indian grouping without the rupee sign', () {
      expect(formatRupees(12345678), '1,23,456.78');
      expect(formatRupees(50000000), '5,00,000');
      expect(formatRupees(100), '1');
    });
  });

  group('dates', () {
    test('day-first numeric dates', () {
      expect(parseIndianDate('15/04/2026'), DateTime(2026, 4, 15));
      expect(parseIndianDate('31-03-2027'), DateTime(2027, 3, 31));
      expect(parseIndianDate('01.04.26'), DateTime(2026, 4, 1));
    });

    test('named months and ISO dates', () {
      expect(parseIndianDate('01 Apr 2026'), DateTime(2026, 4, 1));
      expect(parseIndianDate('15 Sept 2025'), DateTime(2025, 9, 15));
      expect(parseIndianDate('2026-12-07'), DateTime(2026, 12, 7));
    });

    test('rejects impossible dates instead of rolling them over', () {
      expect(parseIndianDate('31/02/2026'), isNull);
      expect(parseIndianDate('29/02/2027'), isNull);
      expect(parseIndianDate('29/02/2028'), DateTime(2028, 2, 29));
    });

    test('firstDateIn skips noise before the date', () {
      expect(
        firstDateIn('Sanction date is 15/04/2026 (Tuesday)'),
        DateTime(2026, 4, 15),
      );
    });
  });

  group('rates and tenure', () {
    test('rate with p.a. and rounding noise', () {
      expect(parsePercent('12.5% p.a.'), 12.5);
      expect(parsePercent('8.25 %'), 8.25);
      expect(parsePercent('no rate'), isNull);
    });

    test('tenure in years and months', () {
      expect(parseTenureMonths('20 years'), 240);
      expect(parseTenureMonths('60 months'), 60);
      expect(parseTenureMonths('5 yrs'), 60);
      expect(parseTenureMonths('18 mo'), 18);
    });

    test('due day prefers the printed ordinal', () {
      expect(parseDueDay('5th of every month'), 5);
      expect(parseDueDay('due date 10'), 10);
      expect(parseDueDay('nothing'), isNull);
    });
  });

  group('redaction', () {
    test('PAN, Aadhaar, CVV and full account numbers are masked', () {
      final out = redactSensitiveText(
        'PAN: ABCDE1234F\n'
        'Aadhaar 2345 6789 0123\n'
        'CVV: 123\n'
        'Account No: 50100123456789',
      );
      expect(out.text, isNot(contains('ABCDE1234F')));
      expect(out.text, isNot(contains('2345 6789 0123')));
      expect(out.text, isNot(contains('50100123456789')));
      expect(out.text, contains('******234F'));
      expect(out.text, contains('0123'));
      expect(out.text, contains('A/c XXXX6789'));
      expect(
        out.redactions.map((r) => r.kind),
        containsAll(['PAN', 'Aadhaar', 'CVV', 'account']),
      );
    });

    test('a Luhn-valid card number is masked even without a keyword', () {
      final out = redactSensitiveText('4111 1111 1111 1111');
      expect(out.text, contains('XXXX XXXX XXXX 1111'));
      expect(out.text, isNot(contains('4111 1111 1111 1111')));
    });

    test('ordinary invoice numbers are not mangled', () {
      const text = 'Invoice No: 202612345678\nGSTIN: 21ABCDE1234F1Z5';
      final out = redactSensitiveText(text);
      expect(out.text, contains('202612345678'));
    });
  });
}
