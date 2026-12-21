import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/domain/models/home_summary.dart';

HomeSummary _make({
  required int income,
  required int expense,
  int? budget,
  required int nowDay,
  int committed = 0,
  int savings = 0,
  int opening = 0,
  int month = 11,
  int startDay = 1,
  int year = 2026,
}) {
  final now = DateTime(year, month, nowDay, 19);
  final window = MonthWindow.fromCustomStart(startDay, now);
  return HomeSummary.compute(
    incomeMinor: income,
    expenseMinor: expense,
    overallBudgetMinor: budget,
    window: window,
    now: now,
    committedMinor: committed,
    savingsTargetMinor: savings,
    openingBalanceMinor: opening,
  );
}

void main() {
  test('totals + savings', () {
    final s = _make(income: 5000000, expense: 2000000, nowDay: 14);
    expect(s.savingsMinor, 3000000);
    expect(s.hasBudget, isFalse);
    expect(s.monthLabel, 'November 2026');
    // 14..30 Nov inclusive = 17 days.
    expect(s.daysLeft, 17);
  });

  test('safe per day from budget', () {
    // 14 Nov → 17 days left. Budget 30,000₹ spent 9,000₹ → 21,000₹ / 17 days
    // = 1235.29₹/day → floor in minor units: 123529 paise.
    final s = _make(income: 0, expense: 900000, budget: 3000000, nowDay: 14);
    expect(s.hasBudget, isTrue);
    expect(s.budgetUsage, closeTo(0.3, 0.001));
    expect(s.safePerDayMinor, 123529);
  });

  test('safe per day falls back to income when no budget', () {
    // Income 45,000₹ spent 10,000₹ → 35,000₹ / 17 = 2058.82₹/day.
    final s = _make(income: 4500000, expense: 1000000, nowDay: 14);
    expect(s.safePerDayMinor, 205882);
  });

  test('never negative: overspent budget → 0 per day', () {
    final s = _make(
      income: 1000000,
      expense: 4000000,
      budget: 2000000,
      nowDay: 14,
    );
    expect(s.safePerDayMinor, 0);
    expect(s.budgetUsage, greaterThan(1));
  });

  test('last day of window: 1 day left, no division by zero', () {
    final s = _make(income: 1000000, expense: 300000, nowDay: 30);
    expect(s.daysLeft, 1);
    expect(s.safePerDayMinor, 700000);
  });

  group('safe-to-spend denominator (Fix First #5)', () {
    test('Dec 6 calendar month → 26 spending days (6..31 inclusive)', () {
      final s = _make(income: 2000000, expense: 0, nowDay: 6, month: 12);
      expect(s.daysLeft, 26);
      // 20,000 / 26 = 769.23 → 769 (was wrongly 690 with /29).
      expect(s.safePerDayMinor, 76923);
    });

    test('Dec 31 calendar month → 1 day left', () {
      final s = _make(income: 2000000, expense: 0, nowDay: 31, month: 12);
      expect(s.daysLeft, 1);
      expect(s.safePerDayMinor, 2000000);
    });

    test('Feb 28 (non-leap) → 1 day left on 28th', () {
      final s = _make(
        income: 1000000,
        expense: 0,
        nowDay: 28,
        month: 2,
        year: 2026,
      );
      expect(s.daysLeft, 1);
    });

    test('Feb 29 (leap 2028) is a valid last day', () {
      final s = _make(
        income: 1000000,
        expense: 0,
        nowDay: 29,
        month: 2,
        year: 2028,
      );
      expect(s.daysLeft, 1);
    });

    test('30-day month (Apr): Apr 1 → 30 days', () {
      final s = _make(income: 1000000, expense: 0, nowDay: 1, month: 4);
      expect(s.daysLeft, 30);
    });

    test('custom salary day 25: Dec 6 is in the Nov 25 → Dec 25 window', () {
      final s = _make(
        income: 2000000,
        expense: 0,
        nowDay: 6,
        month: 12,
        startDay: 25,
      );
      // 6..24 Dec inclusive = 19 days.
      expect(s.daysLeft, 19);
    });
  });

  group('full formula', () {
    test('subtracts committed outflows and savings target', () {
      final s = _make(
        income: 5000000,
        expense: 1000000,
        nowDay: 1,
        committed: 1500000,
        savings: 500000,
        opening: 200000,
      );
      // 50,000 + 2,000 − 10,000 − 15,000 − 5,000 = 22,000 over 30 days.
      expect(s.remainingMinor, 2200000);
      expect(s.safePerDayMinor, 73333);
    });

    test('committed outflow larger than income floors at zero', () {
      final s = _make(
        income: 1000000,
        expense: 0,
        nowDay: 10,
        committed: 2000000,
      );
      expect(s.remainingMinor, 0);
      expect(s.safePerDayMinor, 0);
    });
  });

  test('rows outside the window are excluded by the caller (contract)', () {
    final window = MonthWindow.fromCustomStart(25, DateTime(2026, 11, 14));
    expect(window.containsKey('2026-10-24'), isFalse);
    expect(window.containsKey('2026-10-26'), isTrue);
    expect(window.containsKey('2026-11-20'), isTrue);
  });

  group('spend forecast on summary', () {
    test('computed from pace so far in a 30-day month', () {
      // 10 Nov 2026, spent ₹10,000 → pace ₹1,000/day → ₹30,000 by month end.
      final s = _make(income: 0, expense: 1000000, nowDay: 10);
      expect(s.forecast, isNotNull);
      expect(s.forecast!.daysElapsed, 10);
      expect(s.forecast!.totalDays, 30);
      expect(s.forecast!.projectedMinor, 3000000);
    });

    test('hidden before 5 elapsed days and on the last day', () {
      expect(_make(income: 0, expense: 100000, nowDay: 4).forecast, isNull);
      expect(_make(income: 0, expense: 100000, nowDay: 5).forecast, isNotNull);
      expect(_make(income: 0, expense: 100000, nowDay: 30).forecast, isNull);
    });

    test('hidden when nothing was spent', () {
      expect(_make(income: 5000000, expense: 0, nowDay: 14).forecast, isNull);
    });

    test('uses the custom salary-day window', () {
      // startDay 25, 10 Nov 2026: window 25 Oct → 25 Nov (31 days), elapsed 17.
      final s = _make(income: 0, expense: 850000, nowDay: 10, startDay: 25);
      expect(s.forecast, isNotNull);
      expect(s.forecast!.daysElapsed, 17);
      expect(s.forecast!.totalDays, 31);
      // ₹8,500 / 17 * 31 = ₹15,500.
      expect(s.forecast!.projectedMinor, 1550000);
    });
  });
}
