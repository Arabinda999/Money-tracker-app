import '../../core/formatting/app_date.dart';

/// Every period the transaction filter bar offers.
///
/// Kept deliberately plain (no dependency on Riverpod/Flutter) so the range
/// maths can be unit-tested at exact boundaries: month ends, 31 Mar / 1 Apr,
/// Monday week start, leap years and midnight.
enum TxPeriod {
  today,
  yesterday,
  thisWeek,
  lastWeek,
  last7Days,
  last30Days,
  thisMonth,
  lastMonth,
  thisQuarter,
  currentFy,
  lastFy,
  thisYear,
  all,
  custom,
}

/// A civil-date window: [start] inclusive, [endExclusive] exclusive.
///
/// Keys are `yyyy-MM-dd` and the SQL predicates mirror the half-open window
/// (`date_key >= start AND date_key < end`), so a row dated 31 Dec is in
/// December and 1 Jan is not.
class TxDateRange {
  final DateTime? start;
  final DateTime? endExclusive;

  const TxDateRange({this.start, this.endExclusive});

  static const unbounded = TxDateRange();

  String? get startKey => start == null ? null : AppDate.dateKey(start!);
  String? get endKey =>
      endExclusive == null ? null : AppDate.dateKey(endExclusive!);

  bool containsKey(String key) {
    if (startKey != null && key.compareTo(startKey!) < 0) return false;
    if (endKey != null && key.compareTo(endKey!) >= 0) return false;
    return true;
  }

  /// "1 – 31 Dec 2026" (or "7 Dec 2026" for a single day / "All time").
  String get rangeText {
    if (start == null || endExclusive == null) return 'All time';
    final last = endExclusive!.subtract(const Duration(days: 1));
    return formatRange(start!, last);
  }

  static String formatRange(DateTime first, DateTime last) {
    final sameDay =
        first.year == last.year &&
        first.month == last.month &&
        first.day == last.day;
    if (sameDay) return AppDate.fmtDate(first);
    if (first.year == last.year) {
      if (first.month == last.month) {
        return '${first.day} – ${AppDate.fmtDate(last)}';
      }
      return '${first.day} ${AppDate.monthsShort[first.month - 1]} – '
          '${AppDate.fmtDate(last)}';
    }
    return '${AppDate.fmtDate(first)} – ${AppDate.fmtDate(last)}';
  }
}

/// Resolve [period] against [now].
///
/// * Weeks start on Monday.
/// * Financial year = 1 April – 31 March (India). [fyStartMonth] lets other
///   regions shift it; 4 is the default.
/// * `thisQuarter` is the calendar quarter (Jan–Mar, Apr–Jun, ...).
/// * `last7Days`/`last30Days` include today (today is day 1).
/// * All comparisons are by civil date, so 23:59:59 and 00:00:00 land on the
///   same day key — tests pin the midnight boundary explicitly.
TxDateRange resolveTxPeriod(
  TxPeriod period,
  DateTime now, {
  DateTime? customStart,
  DateTime? customEnd,
  int fyStartMonth = 4,
}) {
  final today = AppDate.civil(now);
  DateTime days(int n) => today.add(Duration(days: n));

  switch (period) {
    case TxPeriod.today:
      return TxDateRange(start: today, endExclusive: days(1));
    case TxPeriod.yesterday:
      return TxDateRange(start: days(-1), endExclusive: today);
    case TxPeriod.thisWeek:
      final monday = today.subtract(Duration(days: today.weekday - 1));
      return TxDateRange(
        start: monday,
        endExclusive: monday.add(const Duration(days: 7)),
      );
    case TxPeriod.lastWeek:
      final monday = today.subtract(Duration(days: today.weekday - 1));
      return TxDateRange(
        start: monday.subtract(const Duration(days: 7)),
        endExclusive: monday,
      );
    case TxPeriod.last7Days:
      return TxDateRange(start: days(-6), endExclusive: days(1));
    case TxPeriod.last30Days:
      return TxDateRange(start: days(-29), endExclusive: days(1));
    case TxPeriod.thisMonth:
      final start = DateTime(today.year, today.month, 1);
      return TxDateRange(
        start: start,
        endExclusive: AppDate.addMonths(start, 1),
      );
    case TxPeriod.lastMonth:
      final thisStart = DateTime(today.year, today.month, 1);
      final start = AppDate.addMonths(thisStart, -1);
      return TxDateRange(start: start, endExclusive: thisStart);
    case TxPeriod.thisQuarter:
      final q = ((today.month - 1) ~/ 3) * 3 + 1;
      final start = DateTime(today.year, q, 1);
      return TxDateRange(
        start: start,
        endExclusive: AppDate.addMonths(start, 3),
      );
    case TxPeriod.currentFy:
    case TxPeriod.lastFy:
      // Financial years that start in April: on 31 Mar 2027 the current FY is
      // 2026-04-01 .. 2027-04-01; on 1 Apr 2027 it becomes 2027-04-01.
      final fyStartYear = today.month >= fyStartMonth
          ? today.year
          : today.year - 1;
      final year = period == TxPeriod.currentFy ? fyStartYear : fyStartYear - 1;
      final start = DateTime(year, fyStartMonth, 1);
      return TxDateRange(
        start: start,
        endExclusive: DateTime(year + 1, fyStartMonth, 1),
      );
    case TxPeriod.thisYear:
      return TxDateRange(
        start: DateTime(today.year, 1, 1),
        endExclusive: DateTime(today.year + 1, 1, 1),
      );
    case TxPeriod.all:
      return TxDateRange.unbounded;
    case TxPeriod.custom:
      if (customStart == null && customEnd == null) {
        // No range picked yet: fall back to this month rather than showing
        // the whole database under a "Custom" label.
        return resolveTxPeriod(
          TxPeriod.thisMonth,
          now,
          fyStartMonth: fyStartMonth,
        );
      }
      final first = AppDate.civil(customStart ?? customEnd!);
      final last = AppDate.civil(customEnd ?? customStart!);
      final lo = first.isAfter(last) ? last : first;
      final hi = first.isAfter(last) ? first : last;
      return TxDateRange(
        start: lo,
        endExclusive: hi.add(const Duration(days: 1)),
      );
  }
}

/// The label shown on the compact period control ("This month"), with the
/// resolved range shown beside it.
String txPeriodNameKey(TxPeriod period) => switch (period) {
  TxPeriod.today => 'periodToday',
  TxPeriod.yesterday => 'periodYesterday',
  TxPeriod.thisWeek => 'periodThisWeek',
  TxPeriod.lastWeek => 'periodLastWeek',
  TxPeriod.last7Days => 'periodLast7Days',
  TxPeriod.last30Days => 'periodLast30Days',
  TxPeriod.thisMonth => 'periodThisMonth',
  TxPeriod.lastMonth => 'periodLastMonth',
  TxPeriod.thisQuarter => 'periodThisQuarter',
  TxPeriod.currentFy => 'periodCurrentFy',
  TxPeriod.lastFy => 'periodLastFy',
  TxPeriod.thisYear => 'periodThisYear',
  TxPeriod.all => 'periodAllTime',
  TxPeriod.custom => 'periodCustom',
};
