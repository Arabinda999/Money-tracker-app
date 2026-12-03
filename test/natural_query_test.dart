import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/services/natural_query.dart';

void main() {
  // Sunday 15 March 2026 — a stable anchor for all relative dates.
  final now = DateTime(2026, 3, 15);

  group('NaturalQueryParser plain text', () {
    test('empty string has no constraints and no text', () {
      final q = NaturalQueryParser.parse('', now: now);
      expect(q.hasStructured, isFalse);
      expect(q.text, isEmpty);
    });

    test('a single merchant word stays free text', () {
      final q = NaturalQueryParser.parse('swiggy', now: now);
      expect(q.hasStructured, isFalse);
      expect(q.text, ['swiggy']);
    });

    test('a bare number stays free text (backward compatible)', () {
      final q = NaturalQueryParser.parse('500', now: now);
      expect(q.hasStructured, isFalse);
      expect(q.text, ['500']);
    });

    test('multiple words become multiple text tokens', () {
      final q = NaturalQueryParser.parse('Swiggy  Zomato', now: now);
      expect(q.text, ['swiggy', 'zomato']);
    });
  });

  group('NaturalQueryParser amount', () {
    test('between X and Y', () {
      final q = NaturalQueryParser.parse('between 100 and 500', now: now);
      expect(q.minMinor, 10000);
      expect(q.maxMinor, 50000);
      expect(q.amountLabel, '₹100–₹500');
    });

    test('from X to Y', () {
      final q = NaturalQueryParser.parse('from 100 to 500', now: now);
      expect(q.minMinor, 10000);
      expect(q.maxMinor, 50000);
    });

    test('more than', () {
      final q = NaturalQueryParser.parse('more than 200', now: now);
      expect(q.minMinor, 20000);
      expect(q.maxMinor, isNull);
    });

    test('over', () {
      final q = NaturalQueryParser.parse('over 200', now: now);
      expect(q.minMinor, 20000);
    });

    test('at least', () {
      final q = NaturalQueryParser.parse('at least 1000', now: now);
      expect(q.minMinor, 100000);
    });

    test('less than', () {
      final q = NaturalQueryParser.parse('less than 50', now: now);
      expect(q.maxMinor, 5000);
      expect(q.minMinor, isNull);
    });

    test('under', () {
      final q = NaturalQueryParser.parse('under 100', now: now);
      expect(q.maxMinor, 10000);
    });

    test('up to', () {
      final q = NaturalQueryParser.parse('up to 200', now: now);
      expect(q.maxMinor, 20000);
    });

    test('at most', () {
      final q = NaturalQueryParser.parse('at most 300', now: now);
      expect(q.maxMinor, 30000);
    });

    test('>= symbol', () {
      final q = NaturalQueryParser.parse('>= 500', now: now);
      expect(q.minMinor, 50000);
    });

    test('> symbol', () {
      final q = NaturalQueryParser.parse('> 500', now: now);
      expect(q.minMinor, 50000);
    });

    test('<= symbol', () {
      final q = NaturalQueryParser.parse('<= 100', now: now);
      expect(q.maxMinor, 10000);
    });

    test('< symbol', () {
      final q = NaturalQueryParser.parse('< 100', now: now);
      expect(q.maxMinor, 10000);
    });

    test('₹ prefix', () {
      final q = NaturalQueryParser.parse('₹500', now: now);
      expect(q.minMinor, 50000);
      expect(q.maxMinor, 50000);
      expect(q.amountLabel, '₹500');
    });

    test('rs prefix', () {
      final q = NaturalQueryParser.parse('rs 500', now: now);
      expect(q.minMinor, 50000);
    });

    test('rupees suffix', () {
      final q = NaturalQueryParser.parse('500 rupees', now: now);
      expect(q.minMinor, 50000);
    });

    test('comma in amount', () {
      final q = NaturalQueryParser.parse('more than 1,500', now: now);
      expect(q.minMinor, 150000);
    });
  });

  group('NaturalQueryParser date', () {
    test('this month', () {
      final q = NaturalQueryParser.parse('this month', now: now);
      expect(q.startKey, '2026-03-01');
      expect(q.endKey, '2026-04-01');
      expect(q.rangeLabel, 'This month');
    });

    test('last month', () {
      final q = NaturalQueryParser.parse('last month', now: now);
      expect(q.startKey, '2026-02-01');
      expect(q.endKey, '2026-03-01');
    });

    test('this week', () {
      final q = NaturalQueryParser.parse('this week', now: now);
      expect(q.startKey, '2026-03-09');
      expect(q.endKey, '2026-03-16');
    });

    test('last week', () {
      final q = NaturalQueryParser.parse('last week', now: now);
      expect(q.startKey, '2026-03-02');
      expect(q.endKey, '2026-03-09');
    });

    test('this year', () {
      final q = NaturalQueryParser.parse('this year', now: now);
      expect(q.startKey, '2026-01-01');
      expect(q.endKey, '2027-01-01');
    });

    test('last year', () {
      final q = NaturalQueryParser.parse('last year', now: now);
      expect(q.startKey, '2025-01-01');
      expect(q.endKey, '2026-01-01');
    });

    test('today', () {
      final q = NaturalQueryParser.parse('today', now: now);
      expect(q.startKey, '2026-03-15');
      expect(q.endKey, '2026-03-16');
      expect(q.rangeLabel, 'Today');
    });

    test('yesterday', () {
      final q = NaturalQueryParser.parse('yesterday', now: now);
      expect(q.startKey, '2026-03-14');
      expect(q.endKey, '2026-03-15');
    });

    test('year to date', () {
      final q = NaturalQueryParser.parse('year to date', now: now);
      expect(q.startKey, '2026-01-01');
      expect(q.endKey, '2026-03-16');
    });

    test('ytd shorthand', () {
      final q = NaturalQueryParser.parse('ytd', now: now);
      expect(q.startKey, '2026-01-01');
      expect(q.endKey, '2026-03-16');
    });

    test('last 3 months', () {
      final q = NaturalQueryParser.parse('last 3 months', now: now);
      expect(q.startKey, '2026-01-01');
      expect(q.endKey, '2026-04-01');
      expect(q.rangeLabel, 'Last 3 months');
    });

    test('last 7 days', () {
      final q = NaturalQueryParser.parse('last 7 days', now: now);
      expect(q.startKey, '2026-03-09');
      expect(q.endKey, '2026-03-16');
    });

    test('last 2 weeks', () {
      final q = NaturalQueryParser.parse('last 2 weeks', now: now);
      expect(q.startKey, '2026-03-02');
      expect(q.endKey, '2026-03-16');
    });

    test('bare 4-digit year', () {
      final q = NaturalQueryParser.parse('2026', now: now);
      expect(q.startKey, '2026-01-01');
      expect(q.endKey, '2027-01-01');
      expect(q.rangeLabel, '2026');
    });

    test('in year', () {
      final q = NaturalQueryParser.parse('in 2026', now: now);
      expect(q.startKey, '2026-01-01');
      expect(q.endKey, '2027-01-01');
    });

    test('month and year', () {
      final q = NaturalQueryParser.parse('march 2025', now: now);
      expect(q.startKey, '2025-03-01');
      expect(q.endKey, '2025-04-01');
      expect(q.rangeLabel, 'March 2025');
    });

    test('short month and 2-digit year', () {
      final q = NaturalQueryParser.parse("mar '25", now: now);
      expect(q.startKey, '2025-03-01');
      expect(q.endKey, '2025-04-01');
    });

    test('bare month uses current year', () {
      final q = NaturalQueryParser.parse('in march', now: now);
      expect(q.startKey, '2026-03-01');
      expect(q.endKey, '2026-04-01');
      expect(q.rangeLabel, 'March');
    });

    test('first date phrase wins', () {
      final q = NaturalQueryParser.parse('last month 2025', now: now);
      expect(q.rangeLabel, 'Last month');
      // The stray 2025 remains as free text, not a second range.
      expect(q.text, ['2025']);
    });
  });

  group('NaturalQueryParser kind', () {
    test('expense words', () {
      for (final w in ['expense', 'expenses', 'spent', 'spending', 'outflow']) {
        final q = NaturalQueryParser.parse(w, now: now);
        expect(q.kind, TxKind.expense, reason: w);
        expect(q.kindLabel, 'Expense', reason: w);
      }
    });

    test('income words', () {
      for (final w in ['income', 'received', 'earned', 'inflow']) {
        final q = NaturalQueryParser.parse(w, now: now);
        expect(q.kind, TxKind.income, reason: w);
        expect(q.kindLabel, 'Income', reason: w);
      }
    });

    test('transfer words', () {
      for (final w in ['transfer', 'transfers']) {
        final q = NaturalQueryParser.parse(w, now: now);
        expect(q.kind, TxKind.transfer, reason: w);
        expect(q.kindLabel, 'Transfer', reason: w);
      }
    });
  });

  group('NaturalQueryParser combined', () {
    test('merchant + last month', () {
      final q = NaturalQueryParser.parse('swiggy last month', now: now);
      expect(q.text, ['swiggy']);
      expect(q.startKey, '2026-02-01');
      expect(q.endKey, '2026-03-01');
      expect(q.hasStructured, isTrue);
    });

    test('merchant + amount + year', () {
      final q = NaturalQueryParser.parse('rent > 5000 in 2026', now: now);
      expect(q.text, ['rent']);
      expect(q.minMinor, 500000);
      expect(q.startKey, '2026-01-01');
      expect(q.endKey, '2027-01-01');
    });

    test('category + kind + month', () {
      final q = NaturalQueryParser.parse('food expenses in march', now: now);
      expect(q.text, ['food']);
      expect(q.kind, TxKind.expense);
      expect(q.startKey, '2026-03-01');
      expect(q.endKey, '2026-04-01');
    });

    test('two merchants + amount + range', () {
      final q = NaturalQueryParser.parse(
        'swiggy zomato > 100 last month',
        now: now,
      );
      expect(q.text, ['swiggy', 'zomato']);
      expect(q.minMinor, 10000);
      expect(q.startKey, '2026-02-01');
      expect(q.endKey, '2026-03-01');
    });

    test('chips expose labels in order', () {
      final q = NaturalQueryParser.parse(
        'rent expenses > 1000 last month',
        now: now,
      );
      expect(q.text, ['rent']);
      expect(q.chips, ['Expense', '> ₹1,000', 'Last month']);
    });
  });
}
