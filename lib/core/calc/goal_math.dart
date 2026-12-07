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

/// Percent helper for UI.
double goalPct(int savedMinor, int targetMinor) =>
    CalcRound.percent(savedMinor, targetMinor);
