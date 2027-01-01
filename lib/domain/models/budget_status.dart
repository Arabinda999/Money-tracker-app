import 'dart:math' as math;

/// Pure, testable budget math. The data layer feeds raw sums; this file
/// never touches the database.
///
/// Health thresholds mirror the shared [ProgressRing] colours:
/// under 80% of the effective budget is on track, 80%+ is "watch out",
/// 100%+ is over.
enum BudgetHealth { onTrack, watch, over }

class BudgetStatus {
  /// The budget row this status was computed for.
  final int id;

  /// Null for the overall monthly budget, else the category envelope.
  final int? categoryId;
  final String? categoryName;
  final String? categoryEmoji;
  final int categoryColorValue;

  final int amountMinor;

  /// Unused budget from the previous window rolled into this one.
  final int rolloverMinor;

  /// [amountMinor] + [rolloverMinor] — what this window actually affords.
  final int effectiveMinor;

  /// Spent against this budget in the current window.
  final int spentMinor;

  /// Spent in the previous window (drives the rollover + hint chips).
  final int prevSpentMinor;

  /// Whether the user turned rollover on for this budget.
  final bool rolloverEnabled;

  const BudgetStatus({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    required this.categoryEmoji,
    this.categoryColorValue = 0,
    required this.amountMinor,
    required this.rolloverMinor,
    required this.effectiveMinor,
    required this.spentMinor,
    required this.prevSpentMinor,
    required this.rolloverEnabled,
  });

  /// 0..1+ fraction of the effective budget already spent.
  double get usage =>
      effectiveMinor > 0 ? spentMinor / effectiveMinor : 0.0;

  BudgetHealth get health {
    if (usage >= 1) return BudgetHealth.over;
    if (usage >= 0.8) return BudgetHealth.watch;
    return BudgetHealth.onTrack;
  }

  /// How much of the budget is still available this window (can be negative).
  int get remainingMinor => effectiveMinor - spentMinor;

  /// Amount spent beyond the effective budget, floored at zero.
  int get overMinor => math.max(0, spentMinor - effectiveMinor);

  /// Rollover surplus from the previous window: unused budget only —
  /// overspending never carries a negative balance forward.
  static int rolloverFor({
    required bool enabled,
    required int amountMinor,
    required int prevSpentMinor,
  }) {
    if (!enabled) return 0;
    return math.max(0, amountMinor - prevSpentMinor);
  }

  static BudgetStatus compute({
    required int id,
    required int? categoryId,
    required String? categoryName,
    required String? categoryEmoji,
    int categoryColorValue = 0,
    required int amountMinor,
    required bool rolloverEnabled,
    required int spentMinor,
    required int prevSpentMinor,
  }) {
    final carry = rolloverFor(
      enabled: rolloverEnabled,
      amountMinor: amountMinor,
      prevSpentMinor: prevSpentMinor,
    );
    return BudgetStatus(
      id: id,
      categoryId: categoryId,
      categoryName: categoryName,
      categoryEmoji: categoryEmoji,
      categoryColorValue: categoryColorValue,
      amountMinor: amountMinor,
      rolloverMinor: carry,
      effectiveMinor: amountMinor + carry,
      spentMinor: spentMinor,
      prevSpentMinor: prevSpentMinor,
      rolloverEnabled: rolloverEnabled,
    );
  }
}
