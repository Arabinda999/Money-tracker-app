/// Interest, deposit and indirect-tax math.
///
/// All money is int paise. See `rounding.dart` for the documented rounding
/// policy. Rates are passed as percentages (e.g. `7.1` = 7.1% p.a.).
library;

import 'dart:math' as math;

import 'rounding.dart';

/// Compounding frequency for deposits and loans.
enum Compounding {
  monthly(12, 'Monthly'),
  quarterly(4, 'Quarterly'),
  halfYearly(2, 'Half-yearly'),
  yearly(1, 'Yearly'),
  atMaturity(1, 'At maturity');

  const Compounding(this.perYear, this.label);
  final int perYear;
  final String label;
}

class Interest {
  Interest._();

  static double _pow(double base, double exp) => math.pow(base, exp).toDouble();

  /// Simple interest in paise: `P × r × t`, t in years. Rounded to paise.
  static int simpleInterestMinor({
    required int principalMinor,
    required double annualRatePct,
    required double years,
  }) {
    final interest = principalMinor * (annualRatePct / 100.0) * years;
    return CalcRound.roundHalfUp(interest);
  }

  /// Compound maturity in paise: `P × (1 + r/n)^(n·t)`, t in years.
  /// Rounded to the nearest rupee (bank convention for credited interest).
  static int compoundMaturityMinor({
    required int principalMinor,
    required double annualRatePct,
    required double years,
    Compounding compounding = Compounding.quarterly,
  }) {
    if (principalMinor <= 0) return 0;
    if (annualRatePct <= 0 || years <= 0) return principalMinor;
    final n = compounding.perYear;
    final factor = _pow(1 + (annualRatePct / 100.0) / n, n * years);
    return CalcRound.rupeesToRupeePaise(principalMinor / 100.0 * factor);
  }

  /// Periodic interest payout for a non-cumulative FD (e.g. monthly payout).
  /// `P × r / n` rounded to the nearest rupee.
  static int periodicPayoutMinor({
    required int principalMinor,
    required double annualRatePct,
    Compounding compounding = Compounding.quarterly,
  }) {
    final payout = principalMinor * (annualRatePct / 100.0) / compounding.perYear;
    return CalcRound.rupeesToRupeePaise(payout / 100.0);
  }

  /// Interest accrued on an FD from [start] to [now] (cumulative).
  /// Returns the *interest portion only* (maturity − principal), rounded to
  /// the nearest rupee.
  static int fdAccruedInterestMinor({
    required int principalMinor,
    required double annualRatePct,
    required DateTime start,
    required DateTime now,
    Compounding compounding = Compounding.quarterly,
  }) {
    final days = CalcDate.daysBetween(start, now);
    if (days <= 0) return 0;
    final years = days / 365.0;
    final maturity = compoundMaturityMinor(
      principalMinor: principalMinor,
      annualRatePct: annualRatePct,
      years: years,
      compounding: compounding,
    );
    return maturity - principalMinor;
  }

  /// Premature-closure value: recompute at the (lower) card rate for the
  /// actual period held, minus the penalty percentage of principal.
  static int fdPrematureValueMinor({
    required int principalMinor,
    required double contractedRatePct,
    required double reducedRatePct,
    required DateTime start,
    required DateTime closeOn,
    double penaltyPct = 0,
    Compounding compounding = Compounding.quarterly,
  }) {
    final days = CalcDate.daysBetween(start, closeOn);
    if (days <= 0) return principalMinor;
    final years = days / 365.0;
    final rate = reducedRatePct.clamp(0, contractedRatePct).toDouble();
    final gross = compoundMaturityMinor(
      principalMinor: principalMinor,
      annualRatePct: rate,
      years: years,
      compounding: compounding,
    );
    final penalty = CalcRound.roundHalfUp(principalMinor * penaltyPct / 100.0);
    return math.max(0, gross - penalty);
  }

  /// RD maturity using the bank formula with quarterly compounding and
  /// month-end instalments:
  ///
  ///   M = P × ((1+i)^n − 1) / (1 − (1+i)^(−1/3))
  ///
  /// where `i = r/400` (quarterly rate) and `n = months / 3` (quarters).
  /// Rounded to the nearest rupee. Zero rate falls back to `P × months`.
  static int rdMaturityMinor({
    required int monthlyInstallmentMinor,
    required double annualRatePct,
    required int months,
    Compounding compounding = Compounding.quarterly,
  }) {
    if (monthlyInstallmentMinor <= 0 || months <= 0) return 0;
    if (annualRatePct <= 0) return monthlyInstallmentMinor * months;
    // Honour the requested compounding; the classic formula assumes quarterly.
    final perYear = compounding.perYear;
    final i = (annualRatePct / 100.0) / perYear;
    final n = months * perYear / 12.0;
    final growth = _pow(1 + i, n) - 1;
    final denom = 1 - _pow(1 + i, -perYear / 12.0);
    if (denom.abs() < 1e-12) return monthlyInstallmentMinor * months;
    final maturity = monthlyInstallmentMinor * growth / denom;
    return CalcRound.rupeesToRupeePaise(maturity / 100.0);
  }

  /// Total interest on an RD = maturity − total deposited.
  static int rdInterestMinor({
    required int monthlyInstallmentMinor,
    required double annualRatePct,
    required int months,
    Compounding compounding = Compounding.quarterly,
  }) {
    final maturity = rdMaturityMinor(
      monthlyInstallmentMinor: monthlyInstallmentMinor,
      annualRatePct: annualRatePct,
      months: months,
      compounding: compounding,
    );
    return maturity - monthlyInstallmentMinor * months;
  }

  /// GST amount on an exclusive base: `base × rate/100`, rounded to paise.
  static int gstMinor({required int baseMinor, required double ratePct}) {
    return CalcRound.roundHalfUp(baseMinor * ratePct / 100.0);
  }

  /// GST component already included in a gross amount:
  /// `gross × rate/(100+rate)`, rounded to paise.
  static int gstInclusiveMinor({required int grossMinor, required double ratePct}) {
    if (ratePct <= 0) return 0;
    return CalcRound.roundHalfUp(grossMinor * ratePct / (100.0 + ratePct));
  }

  /// Future value of a present amount after [years] of inflation:
  /// `PV × (1 + inf)^years`, rounded to the nearest rupee.
  static int inflateMinor({
    required int presentMinor,
    required double annualInflationPct,
    required double years,
  }) {
    if (years <= 0 || annualInflationPct <= 0) return presentMinor;
    final fv = presentMinor / 100.0 * _pow(1 + annualInflationPct / 100.0, years);
    return CalcRound.rupeesToRupeePaise(fv);
  }
}

/// Minimal date helpers so the calc library has no dependency on the UI layer.
class CalcDate {
  CalcDate._();
  static int daysBetween(DateTime a, DateTime b) =>
      DateTime(b.year, b.month, b.day)
          .difference(DateTime(a.year, a.month, a.day))
          .inDays;

  static DateTime addMonths(DateTime d, int n) {
    final total = d.month - 1 + n;
    final mod = (total % 12 + 12) % 12;
    final y = d.year + (total - mod) ~/ 12;
    final m = mod + 1;
    final day = math.min(d.day, _daysInMonth(y, m));
    return DateTime(y, m, day, d.hour, d.minute, d.second, d.millisecond);
  }

  static int _daysInMonth(int y, int m) {
    const dm = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    if (m == 2 && ((y % 4 == 0 && y % 100 != 0) || y % 400 == 0)) return 29;
    return dm[m - 1];
  }
}
