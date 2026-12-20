/// Savings-rate math for the dashboard insight card.
///
/// A small, pure model so the percentage, tone and edge cases (no income,
/// spending exactly the income, overspending) are unit-tested once and the
/// widget only renders them.
library;

enum SavingsTone {
  /// Kept at least 20% of income.
  healthy,

  /// Kept 0-19% of income.
  steady,

  /// Spent more than the income recorded for the period.
  deficit,

  /// No income recorded, so a rate would be meaningless.
  unknown,
}

class SavingsInsight {
  final int incomeMinor;
  final int spentMinor;

  /// Income minus spending. Negative when the period overspent.
  final int savedMinor;

  /// Signed savings rate in percent (negative when overspent).
  final double ratePct;

  const SavingsInsight._({
    required this.incomeMinor,
    required this.spentMinor,
    required this.savedMinor,
    required this.ratePct,
  });

  factory SavingsInsight.from({
    required int incomeMinor,
    required int spentMinor,
  }) {
    // Negative totals are data errors; clamp them so the UI never shows a
    // nonsensical negative income or spend.
    final income = incomeMinor < 0 ? 0 : incomeMinor;
    final spent = spentMinor < 0 ? 0 : spentMinor;
    final saved = income - spent;
    final rate = income <= 0 ? 0.0 : saved / income * 100.0;
    return SavingsInsight._(
      incomeMinor: income,
      spentMinor: spent,
      savedMinor: saved,
      ratePct: rate,
    );
  }

  bool get hasIncome => incomeMinor > 0;

  bool get isDeficit => hasIncome && savedMinor < 0;

  /// Whole percent kept, 0-100. Always 0 for a deficit (use [overPct]).
  int get keptPct {
    if (!hasIncome || savedMinor < 0) return 0;
    return (savedMinor * 100 / incomeMinor).round();
  }

  /// Whole percent spent above income; 0 when not overspent.
  int get overPct {
    if (!isDeficit) return 0;
    return ((-savedMinor) * 100 / incomeMinor).round();
  }

  SavingsTone get tone {
    if (!hasIncome) return SavingsTone.unknown;
    if (isDeficit) return SavingsTone.deficit;
    if (keptPct >= 20) return SavingsTone.healthy;
    return SavingsTone.steady;
  }
}
