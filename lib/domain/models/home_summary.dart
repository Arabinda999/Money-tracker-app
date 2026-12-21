import 'dart:math' as math;

import '../../core/formatting/app_date.dart';
import 'spend_forecast.dart';

/// Pure, testable month summary math. The data layer feeds raw sums; this
/// class never touches the database.
///
/// Safe-to-spend formula (see docs/CALCULATIONS.md):
///
///   remaining = income + openingBalance − spent − committedOutflows
///               − savingsTarget
///   safe/day  = max(0, remaining) / max(1, daysLeft)
///
/// [daysLeft] **includes today** and runs to the end of the financial month.
class HomeSummary {
  final int incomeMinor;
  final int expenseMinor;
  final int budgetMinor;
  final bool hasBudget;
  final int daysElapsed;
  final int daysLeft;
  final String monthLabel;

  /// Cash the user started the financial month with (opening balances of
  /// liquid accounts). Optional; defaults to 0.
  final int openingBalanceMinor;

  /// Committed outflows still to be paid this month: EMIs, card dues,
  /// reminders and recurring bills due in the remaining window.
  final int committedMinor;

  /// Amount the user wants to keep as savings (from settings). Defaults to 0.
  final int savingsTargetMinor;

  /// Month-end spending estimate from the pace so far (B1). Null when there
  /// is not enough data (fewer than 5 elapsed days, last day of the window,
  /// or nothing spent yet).
  final SpendForecast? forecast;

  const HomeSummary({
    required this.incomeMinor,
    required this.expenseMinor,
    required this.budgetMinor,
    required this.hasBudget,
    required this.daysElapsed,
    required this.daysLeft,
    required this.monthLabel,
    this.openingBalanceMinor = 0,
    this.committedMinor = 0,
    this.savingsTargetMinor = 0,
    this.forecast,
  });

  int get savingsMinor => incomeMinor - expenseMinor;

  /// 0..1+ fraction of budget used.
  double get budgetUsage =>
      hasBudget && budgetMinor > 0 ? expenseMinor / budgetMinor : 0;

  /// Money left to spend over the rest of the month after committed outflows
  /// and the savings target, floored at zero.
  ///
  /// When a budget is set it acts as the spending cap; otherwise we plan
  /// against income plus any opening balance.
  int get remainingMinor {
    final source = hasBudget ? budgetMinor : incomeMinor + openingBalanceMinor;
    final remaining =
        source - expenseMinor - committedMinor - savingsTargetMinor;
    return math.max(0, remaining);
  }

  /// "Safe to spend per day": remaining money divided by the days left
  /// (including today), floored at zero.
  int get safePerDayMinor {
    if (remainingMinor <= 0) return 0;
    return remainingMinor ~/ math.max(1, daysLeft);
  }

  static HomeSummary compute({
    required int incomeMinor,
    required int expenseMinor,
    required int? overallBudgetMinor,
    required MonthWindow window,
    required DateTime now,
    int openingBalanceMinor = 0,
    int committedMinor = 0,
    int savingsTargetMinor = 0,
  }) {
    final daysElapsed = window.daysElapsed(now);
    return HomeSummary(
      incomeMinor: incomeMinor,
      expenseMinor: expenseMinor,
      budgetMinor: overallBudgetMinor ?? 0,
      hasBudget: overallBudgetMinor != null && overallBudgetMinor > 0,
      daysElapsed: daysElapsed,
      daysLeft: window.daysLeft(now),
      monthLabel: AppDate.fmtMonthYear(window.start),
      openingBalanceMinor: openingBalanceMinor,
      committedMinor: committedMinor,
      savingsTargetMinor: savingsTargetMinor,
      forecast: SpendForecast.maybe(
        spentMinor: expenseMinor,
        daysElapsed: daysElapsed,
        totalDays: window.lengthDays,
      ),
    );
  }
}
