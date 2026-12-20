import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/domain/models/report_math.dart';
import 'package:dhan_diary/features/reports/month_summary_text.dart';

/// Item 3 quick win: shareable monthly summary text.
void main() {
  MonthReport report({
    int spent = 125000,
    int income = 500000,
    int txCount = 3,
    int activeDays = 2,
    List<ReportCategory> categories = const [
      ReportCategory(
        id: 1,
        name: 'Food',
        emoji: '🍔',
        colorValue: 0xFFE05780,
        totalMinor: 125000,
      ),
    ],
    List<MerchantSpend> merchants = const [
      MerchantSpend(label: 'Cafe', totalMinor: 50000, count: 2),
    ],
  }) {
    return MonthReport(
      month: DateTime(2026, 12, 1),
      spentMinor: spent,
      incomeMinor: income,
      txCount: txCount,
      expenseCount: 2,
      activeDays: activeDays,
      dayCount: 20,
      byCategory: categories,
      merchants: merchants,
      byDay: const {},
      countByDay: const {},
      biggest: null,
      busiestDayKey: null,
      busiestMinor: 0,
    );
  }

  test('builds a clean English summary with spend, income, savings and tops',
      () {
    final text = buildMonthSummaryShareText(
      report: report(),
      strings: AppStrings('en'),
    );
    expect(text, contains('Dhan Diary · December 2026'));
    expect(text, contains('Spent: ₹1,250'));
    expect(text, contains('Income: ₹5,000'));
    expect(text, contains('Saved: ₹3,750 (75% of income)'));
    expect(text, contains('Top category: Food ₹1,250'));
    expect(text, contains('Top merchant: Cafe ₹500'));
    expect(text, contains('3 entries · 2 active days'));
    expect(text, contains('Shared from Dhan Diary'));
    expect(text.split('\n').first, 'Dhan Diary · December 2026');
  });

  test('overspending is stated factually without shaming', () {
    final text = buildMonthSummaryShareText(
      report: report(spent: 150000, income: 100000),
      strings: AppStrings('en'),
    );
    expect(text, contains('Spent more than income by ₹500'));
    expect(text, isNot(contains('Saved:')));
  });

  test('without income it still shares spending and tops', () {
    final text = buildMonthSummaryShareText(
      report: report(income: 0),
      strings: AppStrings('en'),
    );
    expect(text, contains('Spent: ₹1,250'));
    expect(text, isNot(contains('Income:')));
    expect(text, isNot(contains('Saved:')));
    expect(text, contains('Top category: Food ₹1,250'));
  });

  test('Hindi and Odia summaries use translated labels', () {
    final hi = buildMonthSummaryShareText(
      report: report(),
      strings: AppStrings('hi'),
    );
    final or = buildMonthSummaryShareText(
      report: report(),
      strings: AppStrings('or'),
    );
    expect(hi, contains('खर्च: ₹1,250'));
    expect(hi, isNot(contains('Spent: ₹1,250')));
    expect(or, contains('ଖର୍ଚ୍ଚ: ₹1,250'));
    expect(or, isNot(contains('Spent: ₹1,250')));
  });
}
