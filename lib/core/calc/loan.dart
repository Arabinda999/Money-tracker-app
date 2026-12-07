/// Loan primitives: EMI / PMT, NPER and RATE.
///
/// Money is int paise; rates are percentages. The EMI is rounded to the
/// nearest rupee (half-up); callers that build a schedule let the final
/// instalment absorb the residue so the balance closes at exactly zero.
library;

import 'dart:math' as math;

import 'rounding.dart';

class LoanCalc {
  LoanCalc._();

  /// Monthly periodic rate from an annual percentage.
  static double monthlyRate(double annualRatePct) => annualRatePct / 100.0 / 12.0;

  static double _pow(double base, double exp) => math.pow(base, exp).toDouble();

  /// Equated Monthly Instalment. `r = annualRatePct/1200`.
  /// Zero rate → principal / months. Rounded to the nearest rupee.
  static int emiMinor({
    required int principalMinor,
    required double annualRatePct,
    required int months,
  }) {
    if (principalMinor <= 0 || months <= 0) return 0;
    final r = monthlyRate(annualRatePct);
    if (r <= 0) return CalcRound.rupeesToRupeePaise(principalMinor / 100.0 / months);
    final factor = _pow(1 + r, months.toDouble());
    final emi = principalMinor / 100.0 * r * factor / (factor - 1);
    return CalcRound.rupeesToRupeePaise(emi);
  }

  /// PMT — identical algebra to EMI, exposed for goal/SIP planning where the
  /// "loan" is really a required contribution.
  static int pmtMinor({
    required int presentMinor,
    required double annualRatePct,
    required int months,
    bool dueAtStart = false,
  }) {
    if (presentMinor <= 0 || months <= 0) return 0;
    final r = monthlyRate(annualRatePct);
    if (r <= 0) return CalcRound.rupeesToRupeePaise(presentMinor / 100.0 / months);
    final factor = _pow(1 + r, months.toDouble());
    var pmt = presentMinor / 100.0 * r * factor / (factor - 1);
    if (dueAtStart) pmt /= (1 + r);
    return CalcRound.rupeesToRupeePaise(pmt);
  }

  /// Number of months to repay [principalMinor] at [emiMinor].
  /// `n = -ln(1 − P·r/PMT) / ln(1+r)`. Returns a fractional month count.
  static double nperMonths({
    required int principalMinor,
    required int emiMinor,
    required double annualRatePct,
  }) {
    if (principalMinor <= 0) return 0;
    if (emiMinor <= 0) return double.infinity;
    final r = monthlyRate(annualRatePct);
    if (r <= 0) return principalMinor / emiMinor;
    final ratio = principalMinor / 100.0 * r / (emiMinor / 100.0);
    if (ratio >= 1) return double.infinity;
    return -math.log(1 - ratio) / math.log(1 + r);
  }

  /// Solve for the periodic rate that makes the EMI formula reproduce
  /// [emiMinor]. Returns the **annual** percentage. Uses bisection for
  /// robustness (monotonic in r for fixed P, n, EMI).
  static double annualRateFromEmi({
    required int principalMinor,
    required int emiMinor,
    required int months,
  }) {
    if (principalMinor <= 0 || emiMinor <= 0 || months <= 0) return 0;
    // Monthly payment must at least cover principal / months.
    final minPmt = principalMinor / months;
    if (emiMinor <= minPmt) return 0;

    double f(double monthlyR) {
      if (monthlyR <= 0) return emiMinor - principalMinor / months;
      final factor = _pow(1 + monthlyR, months.toDouble());
      final emi = principalMinor / 100.0 * monthlyR * factor / (factor - 1);
      return emiMinor / 100.0 - emi;
    }

    var lo = 0.0;
    var hi = 1.0; // 100% monthly — far beyond any real loan
    // Ensure a sign change.
    while (f(hi) > 0 && hi < 1e6) {
      hi *= 2;
    }
    for (var i = 0; i < 200; i++) {
      final mid = (lo + hi) / 2;
      final v = f(mid);
      if (v > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    final monthly = (lo + hi) / 2;
    return monthly * 12 * 100;
  }
}
