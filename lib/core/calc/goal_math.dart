/// Goal planning math: required monthly contribution, inflation-adjusted
/// target, and time-to-goal (NPER).
library;

import 'dart:math' as math;

import 'interest.dart';
import 'loan.dart';
import 'rounding.dart';

class GoalMath {
  GoalMath._();

  /// Inflation-adjusted future cost of a goal: `T × (1+inf)^years`.
  static int inflationAdjustedTargetMinor({
    required int targetMinor,
    required double annualInflationPct,
    required double years,
  }) {
    return Interest.inflateMinor(
      presentMinor: targetMinor,
      annualInflationPct: annualInflationPct,
      years: years,
    );
  }

  /// Required monthly contribution to close [gapMinor] in [months] at
  /// [annualReturnPct]. Zero rate → gap / months. Rounded to the rupee.
  static int requiredMonthlyMinor({
    required int gapMinor,
    required double annualReturnPct,
    required int months,
    bool dueAtStart = false,
  }) {
    if (gapMinor <= 0 || months <= 0) return 0;
    return LoanCalc.pmtMinor(
      presentMinor: gapMinor,
      annualRatePct: annualReturnPct,
      months: months,
      dueAtStart: dueAtStart,
    );
  }

  /// Months needed to reach [gapMinor] by contributing [monthlyMinor] at
  /// [annualReturnPct]. Returns `null` if the contribution is too small to
  /// ever close the gap (zero/negative return and contribution ≤ 0).
  static int? monthsToGoal({
    required int gapMinor,
    required int monthlyMinor,
    required double annualReturnPct,
  }) {
    if (gapMinor <= 0) return 0;
    if (monthlyMinor <= 0) return null;
    final i = annualReturnPct / 100.0 / 12.0;
    if (i <= 0) return (gapMinor / monthlyMinor).ceil();
    // FV of annuity = P × ((1+i)^n − 1)/i  →  n = ln(1 + gap·i/P)/ln(1+i)
    final ratio = gapMinor / 100.0 * i / (monthlyMinor / 100.0);
    final n = math.log(1 + ratio) / math.log(1 + i);
    if (n.isNaN || n.isInfinite || n <= 0) return null;
    return n.ceil();
  }

  /// The date a goal is reached given a monthly contribution, or `null`.
  static DateTime? etaDate({
    required DateTime from,
    required int gapMinor,
    required int monthlyMinor,
    required double annualReturnPct,
  }) {
    final months = monthsToGoal(
      gapMinor: gapMinor,
      monthlyMinor: monthlyMinor,
      annualReturnPct: annualReturnPct,
    );
    if (months == null) return null;
    return CalcDate.addMonths(from, months);
  }

  /// Whole months between [from] and [to], never negative.
  static int monthsBetween(DateTime from, DateTime to) {
    if (!to.isAfter(from)) return 0;
    var months = (to.year - from.year) * 12 + (to.month - from.month);
    if (to.day < from.day) months -= 1;
    return math.max(0, months);
  }

  /// Progress 0..1.
  static double progress({required int savedMinor, required int targetMinor}) {
    if (targetMinor <= 0) return 0;
    return (savedMinor / targetMinor).clamp(0.0, 1.0);
  }

  /// A coarse status label for a goal card.
  static GoalStatusHint status({
    required int savedMinor,
    required int targetMinor,
    required DateTime? deadline,
    required int requiredMonthlyMinor,
    required int plannedMonthlyMinor,
    required DateTime now,
  }) {
    if (savedMinor >= targetMinor && targetMinor > 0) return GoalStatusHint.achieved;
    if (deadline == null) {
      return plannedMonthlyMinor >= requiredMonthlyMinor
          ? GoalStatusHint.onTrack
          : GoalStatusHint.slightlyBehind;
    }
    final daysLeft = CalcDate.daysBetween(now, deadline);
    if (daysLeft <= 0) return GoalStatusHint.behind;
    if (plannedMonthlyMinor >= requiredMonthlyMinor) return GoalStatusHint.onTrack;
    final shortfall = requiredMonthlyMinor - plannedMonthlyMinor;
    final ratio = requiredMonthlyMinor == 0
        ? 1.0
        : (shortfall / requiredMonthlyMinor).abs();
    return ratio <= 0.15 ? GoalStatusHint.slightlyBehind : GoalStatusHint.behind;
  }
}

enum GoalStatusHint { onTrack, slightlyBehind, behind, achieved }

/// Daily contribution streak math for goals.
///
/// A "streak day" is a calendar day whose net contribution (adds minus
/// withdrawals) is positive. Streaks are computed from the set of such days
/// so callers can pass cached per-goal date keys instead of full rows.
class GoalStreaks {
  GoalStreaks._();

  /// Date keys (YYYY-MM-DD) with a positive net contribution for a goal.
  ///
  /// A goal may have several contributions on the same day (add, withdraw,
  /// or via a linked transaction); netting per day decides whether it counts.
  static Set<String> positiveDayKeys(
    Iterable<({String dateKey, int amountMinor})> contributions,
  ) {
    final net = <String, int>{};
    for (final c in contributions) {
      net[c.dateKey] = (net[c.dateKey] ?? 0) + c.amountMinor;
    }
    return {
      for (final e in net.entries)
        if (e.value > 0) e.key,
    };
  }

  /// Consecutive streak days ending today, or ending yesterday when the user
  /// has not contributed yet today (a grace window so the streak is not
  /// shown as broken before the day is over).
  static int current(Set<String> positiveKeys, {required DateTime now}) {
    if (positiveKeys.isEmpty) return 0;
    final today = _day(now);
    var cursor = positiveKeys.contains(_key(today))
        ? today
        : today.subtract(const Duration(days: 1));
    var streak = 0;
    while (positiveKeys.contains(_key(cursor))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// Longest run of consecutive streak days ever recorded.
  static int longest(Set<String> positiveKeys) {
    if (positiveKeys.isEmpty) return 0;
    final days = positiveKeys.map(_parse).toList()..sort();
    var best = 0;
    var run = 0;
    DateTime? prev;
    for (final d in days) {
      run = (prev != null && d.difference(prev).inDays == 1) ? run + 1 : 1;
      if (run > best) best = run;
      prev = d;
    }
    return best;
  }

  /// Total number of distinct streak days (positive-net days) recorded.
  static int totalDays(Set<String> positiveKeys) => positiveKeys.length;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime _parse(String key) {
    final p = key.split('-');
    return DateTime(int.parse(p[0]), int.parse(p[1]), int.parse(p[2]));
  }

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// Percent helper for UI.
double goalPct(int savedMinor, int targetMinor) =>
    CalcRound.percent(savedMinor, targetMinor);
