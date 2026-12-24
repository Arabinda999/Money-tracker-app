/// Timezone-safe date helpers.
///
/// Dates are stored in the DB as ISO keys "yyyy-MM-dd" (device-local, IST for
/// The app) plus epoch-millisecond timestamps. String keys make day grouping
/// and range queries trivial and DST-safe.
library;

import 'dart:math' as math;

import '../i18n/app_strings.dart';

class AppDate {
  AppDate._();

  static const _monthShortKeys = [
    'monthShortJan', 'monthShortFeb', 'monthShortMar', 'monthShortApr',
    'monthShortMay', 'monthShortJun', 'monthShortJul', 'monthShortAug',
    'monthShortSep', 'monthShortOct', 'monthShortNov', 'monthShortDec',
  ];

  static const _monthLongKeys = [
    'monthLongJan', 'monthLongFeb', 'monthLongMar', 'monthLongApr',
    'monthLongMay', 'monthLongJun', 'monthLongJul', 'monthLongAug',
    'monthLongSep', 'monthLongOct', 'monthLongNov', 'monthLongDec',
  ];

  /// Monday-first.
  static const _weekdayKeys = [
    'weekdayMon', 'weekdayTue', 'weekdayWed', 'weekdayThu',
    'weekdayFri', 'weekdaySat', 'weekdaySun',
  ];

  static List<String> _names(List<String> keys) {
    final s = AppStrings(AppStrings.currentLanguageCode);
    return [for (final key in keys) s.text(key)];
  }

  /// Short month names in the active app language (English until a
  /// localised locale loads through [AppStrings.delegate]).
  static List<String> get monthsShort => _names(_monthShortKeys);

  /// Full month names in the active app language.
  static List<String> get monthsLong => _names(_monthLongKeys);

  /// Monday-first short weekday names in the active app language.
  static List<String> get weekdaysShort => _names(_weekdayKeys);

  static String _p(int v, int width) => v.toString().padLeft(width, '0');

  /// "2026-11-14"
  static String dateKey(DateTime d) =>
      '${_p(d.year, 4)}-${_p(d.month, 2)}-${_p(d.day, 2)}';

  /// "14 Nov 2026"
  static String fmtDate(DateTime d) =>
      '${d.day} ${monthsShort[d.month - 1]} ${d.year}';

  /// "14 Nov"
  static String fmtDateShort(DateTime d) => '${d.day} ${monthsShort[d.month - 1]}';

  /// "November 2026"
  static String fmtMonthYear(DateTime d) => '${monthsLong[d.month - 1]} ${d.year}';

  /// "Mon"
  static String fmtWeekday(DateTime d) => weekdaysShort[d.weekday - 1];

  static String keyToShort(String key) {
    final d = parseKey(key);
    return fmtDateShort(d);
  }

  static DateTime parseKey(String key) {
    final p = key.split('-');
    return DateTime(
      int.parse(p[0]),
      int.parse(p[1]),
      int.parse(p[2]),
    );
  }

  static bool isLeapYear(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

  static int daysInMonth(int y, int m) {
    const dm = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    if (m == 2 && isLeapYear(y)) return 29;
    return dm[m - 1];
  }

  /// Midnight of the same civil day.
  static DateTime civil(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime addMonths(DateTime d, int n) {
    final total = d.month - 1 + n;
    // Dart's ~/ truncates toward zero, which is wrong for negative totals
    // (e.g. Jan − 1 month must land in the *previous* December). Reduce by
    // the euclidean modulo first so the year step floors correctly.
    final mod = (total % 12 + 12) % 12; // always 0..11
    final y = d.year + (total - mod) ~/ 12;
    final m = mod + 1;
    final day = math.min(d.day, daysInMonth(y, m));
    return DateTime(y, m, day, d.hour, d.minute, d.second, d.millisecond);
  }

  static int dayOfYear(DateTime d) {
    var doy = 0;
    for (var m = 1; m < d.month; m++) {
      doy += daysInMonth(d.year, m);
    }
    return doy + d.day;
  }
}

/// An inclusive-start / exclusive-end date window.
class MonthWindow {
  final DateTime start;
  final DateTime end;
  const MonthWindow(this.start, this.end);

  int get lengthDays => end.difference(start).inDays;

  String get startKey => AppDate.dateKey(start);
  String get endKey => AppDate.dateKey(end);

  bool containsKey(String key) =>
      key.compareTo(startKey) >= 0 && key.compareTo(endKey) < 0;

  bool contains(DateTime d) => !d.isBefore(start) && d.isBefore(end);

  /// Days of the window already used, clamped to [0, lengthDays].
  int daysElapsed(DateTime now) {
    if (now.isBefore(start)) return 0;
    final elapsed =
        AppDate.civil(now).difference(AppDate.civil(start)).inDays + 1;
    return elapsed.clamp(0, lengthDays);
  }

  /// Days remaining **including today**, through the window end (exclusive).
  ///
  /// On 6 Dec in a calendar month this returns 26 (6–31 Dec inclusive), not
  /// 25 — the old `lengthDays - daysElapsed` dropped today, which made
  /// safe-to-spend divide by one day too few.
  int daysLeft(DateTime now) {
    final civilNow = AppDate.civil(now);
    if (!civilNow.isBefore(end)) return 0;
    return end.difference(civilNow).inDays.clamp(0, lengthDays);
  }

  /// The current "financial month" given a custom start day (e.g. salary day
  /// 25). [startDay] 1 gives plain calendar months.
  static MonthWindow fromCustomStart(int startDayRaw, DateTime now) {
    final startDay = startDayRaw.clamp(1, 31);
    DateTime start;
    if (startDay == 1) {
      start = AppDate.civil(DateTime(now.year, now.month, 1));
    } else if (now.day >= startDay) {
      start = _withClamp(now.year, now.month, startDay);
    } else {
      final prev = AppDate.addMonths(DateTime(now.year, now.month, 1), -1);
      start = _withClamp(prev.year, prev.month, startDay);
    }
    return MonthWindow(start, AppDate.addMonths(start, 1));
  }

  /// Calendar month containing [now].
  static MonthWindow calendar(DateTime now) => fromCustomStart(1, now);

  /// Monday-based week containing [now].
  static MonthWindow week(DateTime now) {
    final start = AppDate.civil(now).subtract(Duration(days: now.weekday - 1));
    return MonthWindow(start, start.add(const Duration(days: 7)));
  }

  /// Just today.
  static MonthWindow today(DateTime now) =>
      MonthWindow(AppDate.civil(now), AppDate.civil(now).add(const Duration(days: 1)));

  static DateTime _withClamp(int y, int m, int day) =>
      DateTime(y, m, math.min(day, AppDate.daysInMonth(y, m)));
}
