/// Decimal-safe rounding rules for the whole calculation library.
///
/// Money is always stored and returned as **int paise** (1 rupee = 100 paise).
/// Floating point is only ever used for the *rate factor* of an exponential
/// (e.g. `(1 + r/n)^t`) and is rounded to a paise/rupee boundary immediately
/// afterwards. We never accumulate money in a `double`.
///
/// Rounding policy per product (documented, unit-tested):
/// * **Bank interest / FD maturity** — round to the nearest **rupee** per
///   credit period, half-up (banks credit interest in whole rupees).
/// * **Loan EMI / schedules** — round the EMI to the nearest **rupee**,
///   half-up; the final instalment absorbs the residue so the schedule closes
///   at exactly zero.
/// * **Returns / XIRR / CAGR** — reported as percentages to 2 dp; money
///   inputs stay integer paise.
/// * **GST** — round to the nearest **paise**, half-up.
library;

import 'dart:math' as math;

class CalcRound {
  CalcRound._();

  /// Half-up rounding tolerant of floating-point noise. Works for negatives.
  static int roundHalfUp(double v) {
    if (v.isNaN || v.isInfinite) return 0;
    final neg = v < 0;
    final a = v.abs();
    final floor = a.floor();
    final frac = a - floor;
    final rounded = frac >= 0.5 - 1e-9 ? floor + 1 : floor;
    return neg ? -rounded : rounded;
  }

  /// Round a rupee amount to the nearest paise (half-up).
  static int toPaise(double rupees) {
    if (rupees.isNaN || rupees.isInfinite) return 0;
    return roundHalfUp(rupees * 100.0);
  }

  /// Round an amount expressed in paise to the nearest rupee, half-up.
  /// Returns paise (a multiple of 100).
  static int toRupee(int paise) {
    final rupees = roundHalfUp(paise / 100.0);
    return rupees * 100;
  }

  /// Round a rupee amount to the nearest rupee, returning paise.
  static int rupeesToRupeePaise(double rupees) => toRupee(toPaise(rupees));

  /// Percent helper: returns [numerator]/[denominator] * 100, guarding zero.
  static double percent(int numerator, int denominator) {
    if (denominator == 0) return 0;
    return numerator / denominator * 100.0;
  }

  /// Rounds a percentage to [dp] decimals.
  static double pct(double v, {int dp = 2}) {
    if (v.isNaN || v.isInfinite) return 0;
    final f = math.pow(10, dp).toDouble();
    return (v * f).roundToDouble() / f;
  }
}
