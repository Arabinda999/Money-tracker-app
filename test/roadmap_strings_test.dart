import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';

/// Item 3 surface strings: every new label exists in English, Hindi and Odia
/// and is not silently falling back to the key.
void main() {
  test('savings-rate, round-up and share strings exist in en/hi/or', () {
    final en = AppStrings('en');
    final hi = AppStrings('hi');
    final or = AppStrings('or');

    String sample(AppStrings s) => [
          s.savingsRateTitle,
          s.savingsRateKept(42),
          s.savingsRateKeptSub('₹10', '₹100'),
          s.savingsRateOver(12),
          s.savingsRateOverSub('₹100', '₹112'),
          s.roundupTitle,
          s.roundupExplainer,
          s.roundupThisMonth,
          s.roundupFromExpenses(3),
          s.roundupEmpty,
          s.roundupCreateGoal,
          s.roundupGoalName,
          s.roundupStepSemantic('₹20'),
          s.shareSummaryTooltip,
          s.shareSummarySubject('December 2026'),
          s.shareSummaryHeader('December 2026'),
          s.shareSummarySpent('₹10'),
          s.shareSummaryIncome('₹100'),
          s.shareSummarySaved('₹50', 50),
          s.shareSummaryOverspent('₹10'),
          s.shareSummaryTopCategory('Food', '₹10'),
          s.shareSummaryTopMerchant('Cafe', '₹10'),
          s.shareSummaryTxCount(3),
          s.shareSummaryDayCount(2),
          s.shareSummaryFooter,
          s.shareSummaryEmpty,
          s.shareSummaryFailed,
        ].join('|');

    for (final s in [en, hi, or]) {
      final text = sample(s);
      expect(text, isNot(contains('savingsRate')));
      expect(text, isNot(contains('roundup')));
      expect(text, isNot(contains('shareSummary')));
      expect(text, isNot(contains('{')));
    }
    expect(hi.savingsRateTitle, isNot(en.savingsRateTitle));
    expect(or.savingsRateTitle, isNot(en.savingsRateTitle));
    expect(hi.roundupTitle, isNot(en.roundupTitle));
    expect(or.roundupTitle, isNot(en.roundupTitle));
    expect(hi.shareSummaryTooltip, isNot(en.shareSummaryTooltip));
    expect(or.shareSummaryTooltip, isNot(en.shareSummaryTooltip));
  });
}
