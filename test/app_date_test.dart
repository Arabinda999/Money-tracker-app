import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/i18n/app_strings.dart';

void main() {
  group('date keys', () {
    test('format + parse round trip', () {
      final d = DateTime(2026, 3, 7);
      final key = AppDate.dateKey(d);
      expect(key, '2026-03-07');
      final back = AppDate.parseKey(key);
      expect(back.year, 2026);
      expect(back.month, 3);
      expect(back.day, 7);
    });

    test('formatting helpers', () {
      expect(AppDate.fmtDate(DateTime(2026, 11, 14)), '14 Nov 2026');
      expect(AppDate.fmtDateShort(DateTime(2026, 11, 5)), '5 Nov');
      expect(AppDate.fmtMonthYear(DateTime(2026, 11, 14)), 'November 2026');
      expect(AppDate.fmtWeekday(DateTime(2026, 11, 14)), 'Sat'); // 14 Nov 2026 is a Saturday
    });

    test('localised month and weekday names follow the active language', () {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');

      AppStrings.currentLanguageCode = 'hi';
      expect(AppDate.fmtDate(DateTime(2026, 11, 14)), '14 नव 2026');
      expect(AppDate.fmtDateShort(DateTime(2026, 11, 5)), '5 नव');
      expect(AppDate.fmtMonthYear(DateTime(2026, 11, 14)), 'नवंबर 2026');
      expect(AppDate.fmtWeekday(DateTime(2026, 11, 14)), 'शनि');
      expect(AppDate.monthsShort, hasLength(12));
      expect(AppDate.monthsLong, hasLength(12));
      expect(AppDate.weekdaysShort, hasLength(7));

      AppStrings.currentLanguageCode = 'or';
      expect(AppDate.fmtDate(DateTime(2026, 11, 14)), '14 ନଭେ 2026');
      expect(AppDate.fmtDateShort(DateTime(2026, 11, 5)), '5 ନଭେ');
      expect(AppDate.fmtMonthYear(DateTime(2026, 11, 14)), 'ନଭେମ୍ବର 2026');
      expect(AppDate.fmtWeekday(DateTime(2026, 11, 14)), 'ଶନି');

      AppStrings.currentLanguageCode = 'en';
      expect(AppDate.fmtDate(DateTime(2026, 11, 14)), '14 Nov 2026');
      expect(AppDate.fmtMonthYear(DateTime(2026, 11, 14)), 'November 2026');
    });
  });

  group('addMonths (negative offsets must floor the year)', () {
    test('backwards across a year boundary', () {
      // Jan − 1 = previous December, not the coming December.
      expect(AppDate.addMonths(DateTime(2026, 1, 15), -1),
          DateTime(2025, 12, 15));
      // Nov − 13 = Oct of the previous year.
      expect(AppDate.addMonths(DateTime(2026, 11, 1), -13),
          DateTime(2025, 10, 1));
      expect(AppDate.addMonths(DateTime(2026, 3, 10), -3),
          DateTime(2025, 12, 10));
    });

    test('backwards within the same year and forwards', () {
      expect(AppDate.addMonths(DateTime(2026, 11, 1), -1),
          DateTime(2026, 10, 1));
      expect(AppDate.addMonths(DateTime(2026, 11, 17), 1),
          DateTime(2026, 12, 17));
      expect(AppDate.addMonths(DateTime(2026, 11, 17), 2),
          DateTime(2027, 1, 17));
      // Day clamps into short months.
      expect(AppDate.addMonths(DateTime(2026, 1, 31), 1),
          DateTime(2026, 2, 28));
    });
  });

  group('MonthWindow.fromCustomStart (salary day 25)', () {
    test('mid-month: Oct 25 → Nov 25', () {
      final w = MonthWindow.fromCustomStart(25, DateTime(2026, 11, 14));
      expect(w.startKey, '2026-10-25');
      expect(w.endKey, '2026-11-25');
      expect(w.lengthDays, 31);
      expect(w.containsKey('2026-10-24'), isFalse);
      expect(w.containsKey('2026-10-25'), isTrue);
      expect(w.containsKey('2026-11-24'), isTrue);
      expect(w.containsKey('2026-11-25'), isFalse);
    });

    test('after start day: Nov 25 → Dec 25', () {
      final w = MonthWindow.fromCustomStart(25, DateTime(2026, 11, 26));
      expect(w.startKey, '2026-11-25');
      expect(w.endKey, '2026-12-25');
    });

    test('calendar month (day 1)', () {
      final w = MonthWindow.fromCustomStart(1, DateTime(2026, 11, 14));
      expect(w.startKey, '2026-11-01');
      expect(w.endKey, '2026-12-01');
      expect(w.lengthDays, 30);
    });

    test('day 31 clamped in short months', () {
      // 15 Feb 2026 → window starts 31 Jan (exists) ends 28 Feb (Feb has 28).
      final w = MonthWindow.fromCustomStart(31, DateTime(2026, 2, 15));
      expect(w.startKey, '2026-01-31');
      expect(w.endKey, '2026-02-28');
      expect(w.lengthDays, 28);
    });

    test('year rollover Dec → Jan', () {
      final w = MonthWindow.fromCustomStart(25, DateTime(2026, 12, 30));
      expect(w.startKey, '2026-12-25');
      expect(w.endKey, '2027-01-25');
    });
  });

  group('calendar helpers', () {
    test('daysInMonth incl. leap year', () {
      expect(AppDate.daysInMonth(2024, 2), 29);
      expect(AppDate.daysInMonth(2026, 2), 28);
      expect(AppDate.daysInMonth(2026, 4), 30);
    });

    test('addMonths keeps day or clamps', () {
      expect(AppDate.addMonths(DateTime(2026, 1, 31), 1).day, 28); // Feb
      expect(AppDate.addMonths(DateTime(2026, 11, 30), 1).month, 12);
      expect(AppDate.addMonths(DateTime(2026, 12, 15), -1).month, 11);
    });

    test('daysElapsed / daysLeft', () {
      final w = MonthWindow.fromCustomStart(1, DateTime(2026, 11, 14));
      final now = DateTime(2026, 11, 14, 18, 30);
      expect(w.daysElapsed(now), 14);
      // 14..30 Nov inclusive = 17 days (daysLeft now includes today).
      expect(w.daysLeft(now), 17);
    });

    test('week window is Monday-based', () {
      final w = MonthWindow.week(DateTime(2026, 11, 14)); // Saturday
      expect(w.startKey, '2026-11-09'); // Monday
      expect(w.endKey, '2026-11-16');
      expect(w.lengthDays, 7);
    });

    test('today window is just today', () {
      final w = MonthWindow.today(DateTime(2026, 11, 15, 9, 30));
      expect(w.startKey, '2026-11-15');
      expect(w.endKey, '2026-11-16');
      expect(w.lengthDays, 1);
    });

    test('dayOfYear', () {
      expect(AppDate.dayOfYear(DateTime(2026, 1, 1)), 1);
      expect(AppDate.dayOfYear(DateTime(2026, 11, 14)), 318); // non-leap 2026
    });
  });
}
