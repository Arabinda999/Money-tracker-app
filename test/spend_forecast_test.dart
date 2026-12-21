import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/domain/models/spend_forecast.dart';

void main() {
  group('SpendForecast', () {
    test('projects linear pace across the month', () {
      // ₹10,000 over 10 elapsed days of a 30-day month → ₹30,000.
      final f = SpendForecast.maybe(
        spentMinor: 1000000,
        daysElapsed: 10,
        totalDays: 30,
      )!;
      expect(f.spentMinor, 1000000);
      expect(f.daysElapsed, 10);
      expect(f.totalDays, 30);
      expect(f.projectedMinor, 3000000);
    });

    test('rounded to nearest paise using integer math', () {
      // 999 paise / 6 days * 31 days = 5161.5 → 5162.
      final f = SpendForecast.maybe(
        spentMinor: 999,
        daysElapsed: 6,
        totalDays: 31,
      )!;
      expect(f.projectedMinor, 5162);
    });

    test('hidden in the first 4 days, shown from the 5th', () {
      expect(
        SpendForecast.maybe(spentMinor: 100000, daysElapsed: 4, totalDays: 30),
        isNull,
      );
      for (final day in [5, 6]) {
        final f = SpendForecast.maybe(
          spentMinor: 100000,
          daysElapsed: day,
          totalDays: 30,
        );
        expect(f, isNotNull, reason: 'day $day');
      }
    });

    test('hidden when nothing is spent (or spend is negative)', () {
      expect(
        SpendForecast.maybe(spentMinor: 0, daysElapsed: 12, totalDays: 30),
        isNull,
      );
      expect(
        SpendForecast.maybe(spentMinor: -500, daysElapsed: 12, totalDays: 30),
        isNull,
      );
    });

    test('hidden on the last day (nothing left to forecast) and beyond', () {
      expect(
        SpendForecast.maybe(spentMinor: 100000, daysElapsed: 31, totalDays: 31),
        isNull,
      );
      expect(
        SpendForecast.maybe(spentMinor: 100000, daysElapsed: 40, totalDays: 31),
        isNull,
      );
      // Day before the last day still forecasts (e.g. 30 of 31).
      expect(
        SpendForecast.maybe(spentMinor: 100000, daysElapsed: 30, totalDays: 31),
        isNotNull,
      );
    });

    test('hidden for invalid window lengths or zero elapsed days', () {
      expect(
        SpendForecast.maybe(spentMinor: 100000, daysElapsed: 10, totalDays: 0),
        isNull,
      );
      expect(
        SpendForecast.maybe(spentMinor: 100000, daysElapsed: 10, totalDays: -5),
        isNull,
      );
      expect(
        SpendForecast.maybe(spentMinor: 100000, daysElapsed: 0, totalDays: 30),
        isNull,
      );
    });

    test('handles very large amounts without overflow', () {
      // ₹100 crore spent in 10 of 31 days → ₹310 crore.
      final f = SpendForecast.maybe(
        spentMinor: 1000000000000,
        daysElapsed: 10,
        totalDays: 31,
      )!;
      expect(f.projectedMinor, 3100000000000);
    });
  });

  group('forecast strings', () {
    test('exist in en/hi/or with placeholders substituted', () {
      final en = AppStrings('en');
      final hi = AppStrings('hi');
      final or = AppStrings('or');

      String sample(AppStrings s) => [
        s.forecastAtPace('₹30,000'),
        s.forecastBasis(10),
        s.forecastSemantic('₹30,000', 10),
        s.forecastSheetTitle,
        s.forecastSheetExplain,
        s.forecastSheetRow(10, 30),
      ].join('|');

      for (final s in [en, hi, or]) {
        final text = sample(s);
        for (final key in [
          'forecastAtPace',
          'forecastBasis',
          'forecastSemantic',
          'forecastSheetTitle',
          'forecastSheetExplain',
          'forecastSheetRow',
        ]) {
          expect(text, isNot(contains(key)));
        }
        expect(text, isNot(contains('{')));
        expect(text, isNot(contains('}')));
      }
      expect(en.forecastAtPace('₹30,000'), contains('≈ ₹30,000'));
      expect(en.forecastBasis(10), contains('10 days'));
      expect(en.forecastSheetRow(10, 30), 'Based on 10 of 30 days');
      expect(hi.forecastAtPace('₹30,000'), isNot(en.forecastAtPace('₹30,000')));
      expect(or.forecastAtPace('₹30,000'), isNot(en.forecastAtPace('₹30,000')));
      expect(hi.forecastSheetExplain, isNot(en.forecastSheetExplain));
      expect(or.forecastSheetExplain, isNot(en.forecastSheetExplain));
      // The estimate wording ("≈" / estimate) survives in every language.
      for (final s in [en, hi, or]) {
        expect(s.forecastAtPace('₹30,000'), contains('≈'));
        expect(s.forecastSemantic('₹30,000', 10), contains('₹30,000'));
        expect(s.forecastSemantic('₹30,000', 10), contains('10'));
      }
    });
  });
}
