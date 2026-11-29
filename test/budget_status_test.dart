import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/budget_status.dart';

/// Phase 4 budget math: rollover, usage fraction and health thresholds.
void main() {
  group('rolloverFor', () {
    test('unused budget carries over, overspend never goes negative', () {
      expect(
        BudgetStatus.rolloverFor(
            enabled: true, amountMinor: 300000, prevSpentMinor: 200000),
        100000,
      );
      expect(
        BudgetStatus.rolloverFor(
            enabled: true, amountMinor: 300000, prevSpentMinor: 500000),
        0, // overspent last month → nothing carries
      );
      expect(
        BudgetStatus.rolloverFor(
            enabled: false, amountMinor: 300000, prevSpentMinor: 0),
        0,
      );
    });
  });

  group('BudgetStatus.compute', () {
    test('no rollover: effective = amount', () {
      final s = BudgetStatus.compute(
        id: 1,
        categoryId: 7,
        categoryName: 'Food',
        categoryEmoji: '🍔',
        amountMinor: 300000,
        rolloverEnabled: false,
        spentMinor: 252000,
        prevSpentMinor: 500000,
      );
      expect(s.effectiveMinor, 300000);
      expect(s.rolloverMinor, 0);
      expect(s.usage, closeTo(0.84, 0.001));
      expect(s.health, BudgetHealth.watch);
      expect(s.remainingMinor, 48000);
      expect(s.overMinor, 0);
    });

    test('rollover adds last month\'s leftover to the effective budget', () {
      final s = BudgetStatus.compute(
        id: 1,
        categoryId: 7,
        categoryName: 'Food',
        categoryEmoji: '🍔',
        amountMinor: 300000,
        rolloverEnabled: true,
        spentMinor: 250000,
        prevSpentMinor: 200000,
      );
      expect(s.rolloverMinor, 100000);
      expect(s.effectiveMinor, 400000);
      expect(s.usage, closeTo(0.625, 0.001));
      expect(s.health, BudgetHealth.onTrack);
      expect(s.remainingMinor, 150000);
    });

    test('health thresholds: <0.5 onTrack, 0.5–0.8 onTrack, 0.8+ watch, 1+ over',
        () {
      BudgetStatus at(int amount, int spent) => BudgetStatus.compute(
            id: 1,
            categoryId: 7,
            categoryName: 'Food',
            categoryEmoji: '🍔',
            amountMinor: amount,
            rolloverEnabled: false,
            spentMinor: spent,
            prevSpentMinor: 0,
          );
      expect(at(100000, 40000).health, BudgetHealth.onTrack); // 40%
      expect(at(100000, 50000).health, BudgetHealth.onTrack); // 50% (primary)
      expect(at(100000, 79000).health, BudgetHealth.onTrack); // 79%
      expect(at(100000, 80000).health, BudgetHealth.watch); // 80%
      expect(at(100000, 99000).health, BudgetHealth.watch); // 99%
      expect(at(100000, 100000).health, BudgetHealth.over); // 100%
      expect(at(100000, 150000).health, BudgetHealth.over); // 150%
    });

    test('over budget: overMinor is the excess, remaining is negative', () {
      final s = BudgetStatus.compute(
        id: 1,
        categoryId: 7,
        categoryName: 'Food',
        categoryEmoji: '🍔',
        amountMinor: 120000,
        rolloverEnabled: false,
        spentMinor: 134000,
        prevSpentMinor: 0,
      );
      expect(s.overMinor, 14000);
      expect(s.remainingMinor, -14000);
    });

    test('zero budget: usage 0, no health crash', () {
      final s = BudgetStatus.compute(
        id: 1,
        categoryId: null,
        categoryName: null,
        categoryEmoji: null,
        amountMinor: 0,
        rolloverEnabled: false,
        spentMinor: 5000,
        prevSpentMinor: 0,
      );
      expect(s.usage, 0.0);
      expect(s.health, BudgetHealth.onTrack);
      expect(s.remainingMinor, -5000);
      expect(s.overMinor, 5000);
    });
  });
}
