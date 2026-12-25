/// Round-up savings planner: round each expense up to the next ₹10/₹20/₹50
/// and total the spare change. Pure math, integer paise only.
library;

class RoundUpPlan {
  /// Steps offered in the UI, in paise.
  static const allowedStepsMinor = <int>[1000, 2000, 5000];

  /// Pref key storing the round-up step the user picked.
  static const prefsStepKey = 'roundup.step.v1';

  /// The saved step, or the default ₹10 step when unset/invalid.
  static int normalizeStep(int? saved) =>
      saved != null && allowedStepsMinor.contains(saved)
          ? saved
          : allowedStepsMinor.first;

  final int stepMinor;
  final int expenseCount;

  /// Sum of all expenses considered, in paise.
  final int spendMinor;

  /// Total spare change from rounding up, in paise.
  final int savingsMinor;

  const RoundUpPlan._({
    required this.stepMinor,
    required this.expenseCount,
    required this.spendMinor,
    required this.savingsMinor,
  });

  factory RoundUpPlan.fromExpenses(
    Iterable<int> expenseAmountsMinor, {
    required int stepMinor,
  }) {
    if (stepMinor <= 0) {
      throw ArgumentError.value(stepMinor, 'stepMinor', 'must be positive');
    }
    var count = 0;
    var spend = 0;
    var savings = 0;
    for (final amount in expenseAmountsMinor) {
      if (amount <= 0) continue;
      count++;
      spend += amount;
      final remainder = amount % stepMinor;
      if (remainder != 0) savings += stepMinor - remainder;
    }
    return RoundUpPlan._(
      stepMinor: stepMinor,
      expenseCount: count,
      spendMinor: spend,
      savingsMinor: savings,
    );
  }

  bool get hasExpenses => expenseCount > 0;

  bool get hasSavings => savingsMinor > 0;

  /// Round-up total in whole rupees (paise), for a goal target the editor can
  /// show without decimals.
  int get wholeRupeeSavingsMinor => ((savingsMinor + 99) ~/ 100) * 100;

  /// A 12-month target based on this month's round-up.
  int get annualTargetMinor => wholeRupeeSavingsMinor * 12;
}
