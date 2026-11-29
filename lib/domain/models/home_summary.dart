import 'dart:math' as math;

import '../../core/formatting/app_date.dart';

/// Pure, testable month summary math. The data layer feeds raw sums; this
/// class never touches the database.
class HomeSummary {
  final int incomeMinor;
  final int expenseMinor;
  final int budgetMinor;
  final bool hasBudget;
  final int daysElapsed;
  final int daysLeft;
  final String monthLabel;

  const HomeSummary({
    required this.incomeMinor,
    required this.expenseMinor,
    required this.budgetMinor,
    required this.hasBudget,
    required this.daysElapsed,
    required this.daysLeft,
    required this.monthLabel,
  });

  int get savingsMinor => incomeMinor - expenseMinor;

  /// 0..1+ fraction of budget used.
  double get budgetUsage =>
      hasBudget && budgetMinor > 0 ? expenseMinor / budgetMinor : 0;

  /// "Safe to spend per day": remaining budget (or remaining income when no
  /// budget is set) divided by days left, floored at zero.
  int get safePerDayMinor {
    final remaining = hasBudget
        ? budgetMinor - expenseMinor
        : (incomeMinor > 0 ? incomeMinor - expenseMinor : 0);
    if (remaining <= 0) return 0;
    return remaining ~/ math.max(1, daysLeft);
  }

  static HomeSummary compute({
    required int incomeMinor,
    required int expenseMinor,
    required int? overallBudgetMinor,
    required MonthWindow window,
    required DateTime now,
  }) {
    return HomeSummary(
      incomeMinor: incomeMinor,
      expenseMinor: expenseMinor,
      budgetMinor: overallBudgetMinor ?? 0,
      hasBudget: overallBudgetMinor != null && overallBudgetMinor > 0,
      daysElapsed: window.daysElapsed(now),
      daysLeft: window.daysLeft(now),
      monthLabel: AppDate.fmtMonthYear(window.start),
    );
  }
}
