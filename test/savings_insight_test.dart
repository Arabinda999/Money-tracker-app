import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/domain/models/savings_insight.dart';

/// Item 3 quick win: savings-rate math for the Dashboard card.
void main() {
  group('SavingsInsight', () {
    test('no income means no rate and no card tone', () {
      final i = SavingsInsight.from(incomeMinor: 0, spentMinor: 12500);
      expect(i.hasIncome, isFalse);
      expect(i.keptPct, 0);
      expect(i.overPct, 0);
      expect(i.ratePct, 0);
      expect(i.tone, SavingsTone.unknown);
    });

    test('kept 75% of income is healthy', () {
      final i = SavingsInsight.from(incomeMinor: 500000, spentMinor: 125000);
      expect(i.savedMinor, 375000);
      expect(i.keptPct, 75);
      expect(i.isDeficit, isFalse);
      expect(i.overPct, 0);
      expect(i.tone, SavingsTone.healthy);
    });

    test('20% kept is the healthy boundary', () {
      final i = SavingsInsight.from(incomeMinor: 100000, spentMinor: 80000);
      expect(i.keptPct, 20);
      expect(i.tone, SavingsTone.healthy);

      final justBelow = SavingsInsight.from(
        incomeMinor: 100000,
        spentMinor: 80100,
      );
      expect(justBelow.keptPct, 20); // rounded, still on the boundary
      expect(justBelow.tone, SavingsTone.healthy);
    });

    test('spending exactly the income keeps 0% and is steady', () {
      final i = SavingsInsight.from(incomeMinor: 250000, spentMinor: 250000);
      expect(i.savedMinor, 0);
      expect(i.keptPct, 0);
      expect(i.tone, SavingsTone.steady);
    });

    test('overspending reports the percentage past income', () {
      final i = SavingsInsight.from(incomeMinor: 100000, spentMinor: 150000);
      expect(i.savedMinor, -50000);
      expect(i.isDeficit, isTrue);
      expect(i.keptPct, 0);
      expect(i.overPct, 50);
      expect(i.ratePct, -50);
      expect(i.tone, SavingsTone.deficit);
    });

    test('rounds the kept percentage to a whole number', () {
      final i = SavingsInsight.from(incomeMinor: 300000, spentMinor: 200000);
      expect(i.keptPct, 33);
    });

    test('negative totals are clamped instead of producing a negative rate', () {
      final i = SavingsInsight.from(incomeMinor: -5000, spentMinor: -100);
      expect(i.incomeMinor, 0);
      expect(i.spentMinor, 0);
      expect(i.hasIncome, isFalse);
      expect(i.ratePct, 0);
    });
  });
}
