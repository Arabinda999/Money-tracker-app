import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/domain/models/month_recap.dart';

CategoryAmount _c(int? id, String? name, int minor, {String? emoji}) =>
    CategoryAmount(
      categoryId: id,
      name: name,
      emoji: emoji ?? '🍽️',
      totalMinor: minor,
    );

void main() {
  group('MonthRecap', () {
    test('ranks meaningful shifts by absolute change, capped at 3 rows', () {
      final recap = MonthRecap.maybe(
        current: [
          _c(1, 'Food', 600000), // +2,000
          _c(2, 'Transport', 100000), // -2,000
          _c(3, 'Rent', 1000000), // unchanged
          _c(4, 'Shopping', 250000), // +2,500 (new category)
          _c(5, 'Entertainment', 150000), // +1,000 (200%)
        ],
        previous: [
          _c(1, 'Food', 400000),
          _c(2, 'Transport', 300000),
          _c(3, 'Rent', 1000000),
          _c(5, 'Entertainment', 50000),
        ],
        daysCompared: 10,
      )!;
      expect(recap.daysCompared, 10);
      expect(
        recap.shifts.map((s) => s.categoryName).toList(),
        ['Shopping', 'Food', 'Transport'],
      );
      expect(recap.shifts[0].currentMinor, 250000);
      expect(recap.shifts[0].previousMinor, 0);
      expect(recap.shifts[0].deltaMinor, 250000);
      expect(recap.shifts[2].deltaMinor, -200000);
      expect(recap.shifts[2].absDeltaMinor, 200000);
    });

    test('hidden in the first 4 days, shown from the 5th', () {
      List<CategoryAmount> amt(int v) => [_c(1, 'Food', v)];
      expect(
        MonthRecap.maybe(
          current: amt(800000),
          previous: amt(400000),
          daysCompared: 4,
        ),
        isNull,
      );
      expect(
        MonthRecap.maybe(
          current: amt(800000),
          previous: amt(400000),
          daysCompared: 5,
        ),
        isNotNull,
      );
    });

    test('hidden when either side has no spending (no baseline / nothing)', () {
      expect(
        MonthRecap.maybe(
          current: [_c(1, 'Food', 800000)],
          previous: const [],
          daysCompared: 10,
        ),
        isNull,
      );
      expect(
        MonthRecap.maybe(
          current: const [],
          previous: [_c(1, 'Food', 800000)],
          daysCompared: 10,
        ),
        isNull,
      );
      expect(
        MonthRecap.maybe(
          current: [_c(1, 'Food', 0)],
          previous: [_c(1, 'Food', 800000)],
          daysCompared: 10,
        ),
        isNull,
      );
    });

    test('ignores changes under the ₹500 noise floor', () {
      MonthRecap? run(int cur) => MonthRecap.maybe(
        current: [_c(1, 'Food', cur)],
        previous: [_c(1, 'Food', 100000)],
        daysCompared: 10,
      );
      expect(run(149900), isNull); // ₹499 change
      expect(run(150000), isNotNull); // ₹500 change
    });

    test('requires at least 20% change when last month was non-zero', () {
      MonthRecap? run(int cur) => MonthRecap.maybe(
        current: [_c(1, 'Food', cur)],
        previous: [_c(1, 'Food', 1000000)], // ₹10,000
        daysCompared: 10,
      );
      expect(run(1100000), isNull); // +₹1,000 = 10%
      expect(run(1199000), isNull); // +₹1,990 = 19.9%
      expect(run(1200000), isNotNull); // +₹2,000 = 20%
      expect(run(800000), isNotNull); // -₹2,000 = 20%
      expect(run(810000), isNull); // -₹1,900 = 19%
    });

    test('new categories use the absolute floor only', () {
      expect(
        MonthRecap.maybe(
          current: [_c(9, 'Gifts', 49999)],
          previous: const [],
          daysCompared: 10,
        ),
        isNull, // but also no previous total -> hidden anyway
      );
      MonthRecap? run(int cur, int other) => MonthRecap.maybe(
        current: [_c(9, 'Gifts', cur), _c(1, 'Food', other)],
        previous: [_c(1, 'Food', other)],
        daysCompared: 10,
      );
      expect(run(49999, 1000000), isNull);
      expect(run(50000, 1000000), isNotNull);
    });

    test('previous-only category keeps its name and counts as less', () {
      final recap = MonthRecap.maybe(
        current: [_c(1, 'Food', 100000)],
        previous: [
          _c(1, 'Food', 100000),
          _c(2, 'Travel', 600000, emoji: '✈️'),
        ],
        daysCompared: 10,
      )!;
      expect(recap.shifts, hasLength(1));
      final s = recap.shifts.single;
      expect(s.categoryName, 'Travel');
      expect(s.categoryEmoji, '✈️');
      expect(s.currentMinor, 0);
      expect(s.previousMinor, 600000);
      expect(s.deltaMinor, -600000);
    });

    test('aggregates duplicate category rows and keeps uncategorised null', () {
      final recap = MonthRecap.maybe(
        current: [
          _c(null, null, 100000),
          _c(null, null, 300000),
          _c(1, 'Food', 200000),
          _c(1, 'Food', 200000),
        ],
        previous: [
          _c(null, null, 100000),
          _c(1, 'Food', 250000),
        ],
        daysCompared: 10,
      )!;
      expect(recap.shifts, hasLength(2));
      // Uncategorised: 100,000 + 300,000 vs 100,000 → +3,000.
      final uncat = recap.shifts[0];
      expect(uncat.categoryName, isNull);
      expect(uncat.currentMinor, 400000);
      expect(uncat.previousMinor, 100000);
      expect(uncat.deltaMinor, 300000);
      // Food: 200,000 + 200,000 vs 250,000 → +1,500.
      final food = recap.shifts[1];
      expect(food.categoryName, 'Food');
      expect(food.currentMinor, 400000);
      expect(food.previousMinor, 250000);
      expect(food.deltaMinor, 150000);
    });
  });

  group('MonthRecapRange', () {
    test('calendar month mid-month compares equal day counts', () {
      final r = MonthRecapRange.forDate(
        incomeDay: 1,
        now: DateTime(2026, 12, 10),
      )!;
      expect(r.daysCompared, 10);
      expect(r.currentStartKey, '2026-12-01');
      expect(r.currentEndKey, '2026-12-11');
      expect(r.previousStartKey, '2026-11-01');
      expect(r.previousEndKey, '2026-11-11');
    });

    test('hidden before the 5th day, available on the 5th', () {
      expect(
        MonthRecapRange.forDate(incomeDay: 1, now: DateTime(2026, 12, 4)),
        isNull,
      );
      final r = MonthRecapRange.forDate(
        incomeDay: 1,
        now: DateTime(2026, 12, 5),
      )!;
      expect(r.daysCompared, 5);
    });

    test('31-day month vs 28-day February caps the comparison at 28 days', () {
      final r = MonthRecapRange.forDate(
        incomeDay: 1,
        now: DateTime(2026, 3, 31),
      )!;
      expect(r.daysCompared, 28);
      expect(r.currentStartKey, '2026-03-01');
      expect(r.currentEndKey, '2026-03-29'); // first 28 days of March
      expect(r.previousStartKey, '2026-02-01');
      expect(r.previousEndKey, '2026-03-01'); // all of February
    });

    test('custom salary day shifts both windows', () {
      final r = MonthRecapRange.forDate(
        incomeDay: 25,
        now: DateTime(2026, 12, 10),
      )!;
      // Window 25 Nov → 25 Dec; 16 elapsed days (25 Nov..10 Dec inclusive).
      expect(r.daysCompared, 16);
      expect(r.currentStartKey, '2026-11-25');
      expect(r.currentEndKey, '2026-12-11');
      expect(r.previousStartKey, '2026-10-25');
      expect(r.previousEndKey, '2026-11-10');
    });
  });

  group('recap strings', () {
    test('exist in en/hi/or with placeholders substituted', () {
      final en = AppStrings('en');
      final hi = AppStrings('hi');
      final or = AppStrings('or');

      String sample(AppStrings s) => [
        s.recapTitle,
        s.recapBasis(10),
        s.recapMore('₹1,200'),
        s.recapLess('₹800'),
        s.recapUncategorised,
        s.recapSemanticRow('Food', s.recapMore('₹1,200')),
      ].join('|');

      for (final s in [en, hi, or]) {
        final text = sample(s);
        for (final key in [
          'recapTitle',
          'recapBasis',
          'recapMore',
          'recapLess',
          'recapUncategorised',
          'recapSemanticRow',
        ]) {
          expect(text, isNot(contains(key)));
        }
        expect(text, isNot(contains('{')));
        expect(text, isNot(contains('}')));
        expect(s.recapBasis(10), contains('10'));
        expect(s.recapMore('₹1,200'), contains('₹1,200'));
        expect(s.recapSemanticRow('Food', s.recapMore('₹1,200')),
            contains('Food'));
      }
      expect(en.recapBasis(10), 'First 10 days vs same days last month');
      expect(en.recapMore('₹1,200'), '₹1,200 more');
      expect(en.recapLess('₹800'), '₹800 less');
      expect(
        en.recapSemanticRow('Food', en.recapMore('₹1,200')),
        'Food: ₹1,200 more than the same days last month',
      );
      expect(hi.recapTitle, isNot(en.recapTitle));
      expect(or.recapTitle, isNot(en.recapTitle));
      expect(hi.recapMore('₹1,200'), isNot(en.recapMore('₹1,200')));
      expect(or.recapLess('₹800'), isNot(en.recapLess('₹800')));
      // No shaming words in any language.
      for (final s in [en, hi, or]) {
        final text = sample(s).toLowerCase();
        for (final banned in ['overspend', 'bad', 'warning', 'too much']) {
          expect(text, isNot(contains(banned)));
        }
      }
    });
  });
}
