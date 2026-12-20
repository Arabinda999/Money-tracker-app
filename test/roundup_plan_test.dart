import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/domain/models/roundup_plan.dart';

/// Item 3 quick win: round-up savings math for the Goals screen.
void main() {
  group('RoundUpPlan', () {
    test('rounds each expense up to the next ₹10 and totals the change', () {
      final plan = RoundUpPlan.fromExpenses(
        [12500, 3400, 5000],
        stepMinor: 1000,
      );
      expect(plan.expenseCount, 3);
      expect(plan.spendMinor, 20900);
      // 12,500 -> 13,000 (+500); 3,400 -> 4,000 (+600); 5,000 exact (+0).
      expect(plan.savingsMinor, 1100);
      expect(plan.hasSavings, isTrue);
    });

    test('₹20 and ₹50 steps produce larger round-ups', () {
      final twenty = RoundUpPlan.fromExpenses(
        [12500, 3400, 5000],
        stepMinor: 2000,
      );
      expect(twenty.savingsMinor, 1500 + 600 + 1000); // 12,500 -> 14,000, 3,400 -> 4,000, 5,000 -> 6,000
      final fifty = RoundUpPlan.fromExpenses(
        [12500, 3400, 5000],
        stepMinor: 5000,
      );
      expect(fifty.savingsMinor, 2500 + 1600); // 12,500 -> 15,000, 3,400 -> 5,000
    });

    test('exact multiples add no spare change', () {
      final plan = RoundUpPlan.fromExpenses(
        [10000, 20000, 30000],
        stepMinor: 1000,
      );
      expect(plan.expenseCount, 3);
      expect(plan.savingsMinor, 0);
      expect(plan.hasSavings, isFalse);
    });

    test('empty and invalid amounts are ignored', () {
      final plan = RoundUpPlan.fromExpenses(
        [0, -500, 0],
        stepMinor: 1000,
      );
      expect(plan.expenseCount, 0);
      expect(plan.spendMinor, 0);
      expect(plan.savingsMinor, 0);
      expect(plan.hasExpenses, isFalse);
      expect(plan.annualTargetMinor, 0);
    });

    test('goal target is rounded to whole rupees and annualised', () {
      final plan = RoundUpPlan.fromExpenses([12550], stepMinor: 1000);
      // 12,550 -> 13,000 = 450 paise; the goal editor works in whole rupees.
      expect(plan.savingsMinor, 450);
      expect(plan.wholeRupeeSavingsMinor, 500);
      expect(plan.annualTargetMinor, 6000);
    });

    test('a non-positive step is a programming error', () {
      expect(
        () => RoundUpPlan.fromExpenses([100], stepMinor: 0),
        throwsArgumentError,
      );
    });
  });
}
