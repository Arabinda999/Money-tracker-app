import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/domain/models/budget_status.dart';
import 'package:arabinda_money/features/budgets/budgets_providers.dart';

/// Sprint 3 Item 4: headline math must match the rows (effective limits) and
/// must not count spend that no envelope covers.
void main() {
  final window = MonthWindow(DateTime(2026, 12, 1), DateTime(2027, 1, 1));
  final prevWindow = MonthWindow(DateTime(2026, 11, 1), DateTime(2026, 12, 1));

  BudgetStatus status({
    int amountMinor = 10000,
    bool rollover = false,
    int spent = 0,
    int prevSpent = 0,
  }) =>
      BudgetStatus.compute(
        id: 1,
        categoryId: 7,
        categoryName: 'Food',
        categoryEmoji: '🍔',
        amountMinor: amountMinor,
        rolloverEnabled: rollover,
        spentMinor: spent,
        prevSpentMinor: prevSpent,
      );

  test('envelope headline excludes spend outside envelopes', () {
    final food = status(spent: 5000);
    final d = BudgetsViewData(
      window: window,
      prevWindow: prevWindow,
      overall: null,
      envelopes: [food],
      spentMinor: 15000,
      headlineSpentMinor: food.spentMinor,
      unbudgetedSpentMinor: 10000,
      prevSpentMinor: 0,
      headlineBudgetMinor: food.effectiveMinor,
      headlineRolloverMinor: food.rolloverMinor,
    );

    expect(d.headlineUsesEnvelopes, isTrue);
    expect(d.headlineSpentMinor, 5000);
    expect(d.unbudgetedSpentMinor, 10000);
    expect(d.headlineUsage, closeTo(0.5, 0.0001));
    expect(d.headlineRemainingMinor, 5000);
  });

  test('overall headline uses the effective limit, rollover included', () {
    final overall = status(
      amountMinor: 3000000,
      rollover: true,
      spent: 100000,
      prevSpent: 1000000,
    );
    final d = BudgetsViewData(
      window: window,
      prevWindow: prevWindow,
      overall: overall,
      envelopes: const [],
      spentMinor: 100000,
      headlineSpentMinor: overall.spentMinor,
      unbudgetedSpentMinor: 0,
      prevSpentMinor: 1000000,
      headlineBudgetMinor: overall.effectiveMinor,
      headlineRolloverMinor: overall.rolloverMinor,
    );

    expect(d.headlineUsesEnvelopes, isFalse);
    expect(d.headlineRolloverMinor, 2000000);
    expect(d.headlineBudgetMinor, 5000000);
    expect(d.headlineUsage, closeTo(0.02, 0.0001));
    expect(d.headlineRemainingMinor, 4900000);
  });

  test('envelope headline sums effective limits, not base limits', () {
    final food = status(amountMinor: 100000, rollover: true, prevSpent: 20000);
    final transport = BudgetStatus.compute(
      id: 2,
      categoryId: 8,
      categoryName: 'Transport',
      categoryEmoji: '🚌',
      amountMinor: 50000,
      rolloverEnabled: true,
      spentMinor: 0,
      prevSpentMinor: 60000, // overspent → no carry
    );
    final d = BudgetsViewData(
      window: window,
      prevWindow: prevWindow,
      overall: null,
      envelopes: [food, transport],
      spentMinor: 0,
      headlineSpentMinor: 0,
      unbudgetedSpentMinor: 0,
      prevSpentMinor: 0,
      headlineBudgetMinor: food.effectiveMinor + transport.effectiveMinor,
      headlineRolloverMinor: food.rolloverMinor + transport.rolloverMinor,
    );

    expect(d.headlineBudgetMinor, 230000); // ₹230: 180,000 + 50,000 effective
    expect(d.headlineRolloverMinor, 80000);
    expect(d.headlineRemainingMinor, 230000);
  });
}
