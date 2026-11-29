import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/domain/models/home_summary.dart';

HomeSummary _make({
  required int income,
  required int expense,
  int? budget,
  required int nowDay,
}) {
  final window = MonthWindow.fromCustomStart(1, DateTime(2026, 11, nowDay));
  return HomeSummary.compute(
    incomeMinor: income,
    expenseMinor: expense,
    overallBudgetMinor: budget,
    window: window,
    now: DateTime(2026, 11, nowDay, 19),
  );
}

void main() {
  test('totals + savings', () {
    final s = _make(income: 5000000, expense: 2000000, nowDay: 14);
    expect(s.savingsMinor, 3000000);
    expect(s.hasBudget, isFalse);
    expect(s.monthLabel, 'November 2026');
    expect(s.daysLeft, 16);
  });

  test('safe per day from budget', () {
    // 14 Nov → 16 days left. Budget 30,000₹ spent 9,000₹ → 21,000₹ / 16 days
    // = 1312.5₹/day → floor in minor units: 131250 paise.
    final s = _make(income: 0, expense: 900000, budget: 3000000, nowDay: 14);
    expect(s.hasBudget, isTrue);
    expect(s.budgetUsage, closeTo(0.3, 0.001));
    expect(s.safePerDayMinor, 131250);
  });

  test('safe per day falls back to income when no budget', () {
    // Income 45,000₹ spent 10,000₹ → 35,000₹ / 16 = 2187.5₹/day.
    final s = _make(income: 4500000, expense: 1000000, nowDay: 14);
    expect(s.safePerDayMinor, 218750);
  });

  test('never negative: overspent budget → 0 per day', () {
    final s = _make(income: 1000000, expense: 4000000, budget: 2000000, nowDay: 14);
    expect(s.safePerDayMinor, 0);
    expect(s.budgetUsage, greaterThan(1));
  });

  test('last day of window avoids division by zero', () {
    final window = MonthWindow.fromCustomStart(1, DateTime(2026, 11, 30));
    final s = HomeSummary.compute(
      incomeMinor: 1000000,
      expenseMinor: 300000,
      overallBudgetMinor: null,
      window: window,
      now: DateTime(2026, 11, 30, 23),
    );
    expect(s.daysLeft, 0); // window ends at midnight; last evening of the month
    expect(s.safePerDayMinor, 700000);
  });

  test('rows outside the window are excluded by the caller (contract)', () {
    // The repository filters by dateKey; HomeSummary.compute trusts that.
    // This test documents the contract so future refactors keep it.
    final window = MonthWindow.fromCustomStart(25, DateTime(2026, 11, 14));
    expect(window.containsKey('2026-10-24'), isFalse);
    expect(window.containsKey('2026-10-26'), isTrue);
    expect(window.containsKey('2026-11-20'), isTrue);
  });
}
