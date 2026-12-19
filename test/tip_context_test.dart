import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/features/tips/tip_context.dart';
import 'package:dhan_diary/features/tips/tips_models.dart';

void main() {
  DateTime ist(int y, int m, int d, [int h = 10]) => DateTime.utc(y, m, d, h);

  /// Build date keys for [count] consecutive days ending at [end] (inclusive).
  Set<String> streakEnding(DateTime end, int count) => {
        for (var i = 0; i < count; i++)
          tipDateKey(DateTime.utc(end.year, end.month, end.day - i)),
      };

  Set<String> evaluate({
    DateTime? now,
    bool hasBudget = false,
    double budgetUsage = 0,
    bool emiDueSoon = false,
    bool hasEntriesToday = true,
    DateTime? firstSeen,
    int? incomeDay,
    Set<String> logged = const {},
    Set<int>? festivalMonths,
    Set<int>? milestones,
  }) =>
      evaluateTipContext(
        nowIst: now ?? ist(2026, 7, 15),
        hasBudget: hasBudget,
        budgetUsage: budgetUsage,
        emiDueSoon: emiDueSoon,
        hasEntriesToday: hasEntriesToday,
        firstSeenIst: firstSeen,
        incomeDay: incomeDay,
        loggedDateKeys: logged,
        festivalMonths: festivalMonths ?? kTipFestivalMonths,
        streakMilestones: milestones ?? kTipStreakMilestones,
      );

  test('istWallClock converts UTC to IST (UTC+5:30) including day rollover',
      () {
    final late = istWallClock(DateTime.utc(2026, 12, 19, 20, 0));
    expect(late, DateTime.utc(2026, 12, 20, 1, 30));
    expect(tipDateKey(late), '2026-12-20');

    final before = istWallClock(DateTime.utc(2026, 1, 1, 18, 29));
    expect(before, DateTime.utc(2026, 1, 1, 23, 59));
    expect(before.month, 1);
  });

  test('emi_due is active only when the due signal is true', () {
    expect(evaluate(emiDueSoon: true), contains('emi_due'));
    expect(evaluate(emiDueSoon: false), isNot(contains('emi_due')));
  });

  test('budget_over_80 requires a budget and usage strictly over 80%', () {
    expect(evaluate(hasBudget: false, budgetUsage: 0.95),
        isNot(contains('budget_over_80')));
    expect(evaluate(hasBudget: true, budgetUsage: 0.80),
        isNot(contains('budget_over_80')));
    expect(evaluate(hasBudget: true, budgetUsage: 0.81),
        contains('budget_over_80'));
  });

  test('salary_day fires on incomeDay and clamps to short month ends', () {
    expect(evaluate(now: ist(2026, 7, 10), incomeDay: 10),
        contains('salary_day'));
    expect(evaluate(now: ist(2026, 7, 9), incomeDay: 10),
        isNot(contains('salary_day')));
    // Day 31 in February (non-leap 2026 -> 28) fires on the 28th.
    expect(evaluate(now: ist(2026, 2, 28), incomeDay: 31),
        contains('salary_day'));
    expect(evaluate(now: ist(2026, 2, 27), incomeDay: 31),
        isNot(contains('salary_day')));
    // Day 31 in a 30-day month fires on the 30th.
    expect(evaluate(now: ist(2026, 4, 30), incomeDay: 31),
        contains('salary_day'));
    expect(evaluate(now: ist(2026, 7, 10), incomeDay: null),
        isNot(contains('salary_day')));
  });

  test('first_week fires for the first 7 days from firstSeen', () {
    final seen = DateTime.utc(2026, 7, 1, 9);
    expect(evaluate(now: ist(2026, 7, 1), firstSeen: seen),
        contains('first_week'));
    expect(evaluate(now: ist(2026, 7, 7), firstSeen: seen),
        contains('first_week'));
    expect(evaluate(now: ist(2026, 7, 8), firstSeen: seen),
        isNot(contains('first_week')));
    // A future / clock-skewed firstSeen does not trigger the rule.
    expect(evaluate(now: ist(2026, 7, 1), firstSeen: DateTime.utc(2026, 7, 2)),
        isNot(contains('first_week')));
  });

  test('festival_season follows the default Oct/Nov/Jun months and is '
      'configurable', () {
    for (final m in [6, 10, 11]) {
      expect(evaluate(now: ist(2026, m, 15)), contains('festival_season'),
          reason: 'month $m');
    }
    for (final m in [1, 3, 7, 9, 12]) {
      expect(evaluate(now: ist(2026, m, 15)), isNot(contains('festival_season')),
          reason: 'month $m');
    }
    expect(
      evaluate(now: ist(2026, 3, 15), festivalMonths: {3}),
      contains('festival_season'),
    );
    expect(
      evaluate(now: ist(2026, 10, 15), festivalMonths: {3}),
      isNot(contains('festival_season')),
    );
  });

  test('no_entries_today fires only when today has no logged entry', () {
    expect(evaluate(hasEntriesToday: false), contains('no_entries_today'));
    expect(evaluate(hasEntriesToday: true), isNot(contains('no_entries_today')));
  });

  test('streak_milestone fires on 7, 14, 30, 50, 100 consecutive days', () {
    final now = ist(2026, 7, 15);
    for (final n in [7, 14, 30, 50, 100]) {
      final logged = streakEnding(now, n);
      expect(evaluate(now: now, logged: logged), contains('streak_milestone'),
          reason: '$n-day streak');
    }
    for (final n in [1, 6, 8, 13, 29, 31, 49, 51, 99, 101]) {
      final logged = streakEnding(now, n);
      expect(evaluate(now: now, logged: logged),
          isNot(contains('streak_milestone')),
          reason: '$n-day streak must not fire');
    }
    // A streak that ended yesterday (no entry yet today) still counts.
    final endingYesterday = streakEnding(DateTime.utc(2026, 7, 14), 7);
    expect(evaluate(now: now, logged: endingYesterday),
        contains('streak_milestone'));
    // A gap breaks the streak.
    final gapped = streakEnding(now, 4)
      ..addAll(streakEnding(DateTime.utc(2026, 7, 10), 5));
    expect(loggingStreak(gapped, now), 4);
    expect(evaluate(now: now, logged: gapped), isNot(contains('streak_milestone')));
  });

  test('rules combine and never fire negative or shaming flags', () {
    final now = ist(2026, 10, 10);
    final active = evaluate(
      now: now,
      hasBudget: true,
      budgetUsage: 0.92,
      emiDueSoon: true,
      hasEntriesToday: false,
      firstSeen: DateTime.utc(2026, 10, 8, 9),
      incomeDay: 10,
      logged: streakEnding(now, 7),
    );
    expect(
      active,
      containsAll([
        'emi_due',
        'budget_over_80',
        'salary_day',
        'first_week',
        'festival_season',
        'no_entries_today',
        'streak_milestone',
      ]),
    );
    // Every emitted key is a known catalog condition.
    expect(active.every((c) => kTipConditionKeys.contains(c)), isTrue);
    // Clean slate: nothing active.
    expect(evaluate(now: ist(2026, 7, 15), firstSeen: DateTime.utc(2026, 1, 1)),
        isEmpty);
  });
}
