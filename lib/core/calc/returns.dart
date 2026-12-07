/// Return measures: CAGR, XIRR (Newton with a bisection fallback), IRR,
/// SIP / lumpsum future value and annuity helpers.
///
/// Percentages are returned as percent (e.g. `12.5` = 12.5% p.a.). Money stays
/// in integer paise at the boundaries; the solver internally uses doubles
/// because it is a root-finding problem, never a money accumulator.
library;

import 'dart:math' as math;

import 'rounding.dart';

/// A dated cash flow. Negative = invested, positive = received.
class CashFlow {
  final DateTime date;
  final int amountMinor;
  const CashFlow(this.date, this.amountMinor);
}

class Returns {
  Returns._();

  static double _pow(double base, double exp) => math.pow(base, exp).toDouble();

  /// Compound Annual Growth Rate as a percent.
  static double cagrPct({
    required int beginMinor,
    required int endMinor,
    required double years,
  }) {
    if (beginMinor <= 0 || years <= 0) return 0;
    if (endMinor <= 0) return -100;
    return (_pow(endMinor / beginMinor, 1 / years) - 1) * 100.0;
  }

  /// Future value of a lumpsum: `P × (1 + r)^years`, rounded to rupee.
  static int lumpsumFutureMinor({
    required int presentMinor,
    required double annualRatePct,
    required double years,
  }) {
    if (presentMinor <= 0) return 0;
    if (years <= 0 || annualRatePct <= 0) return presentMinor;
    final fv = presentMinor / 100.0 * _pow(1 + annualRatePct / 100.0, years);
    return CalcRound.rupeesToRupeePaise(fv);
  }

  /// Future value of a monthly SIP.
  /// `FV = P × ((1+i)^n − 1)/i × (1+i if due at start)`, i monthly.
  static int sipFutureMinor({
    required int monthlyMinor,
    required double annualRatePct,
    required int months,
    bool dueAtStart = true,
  }) {
    if (monthlyMinor <= 0 || months <= 0) return 0;
    final i = annualRatePct / 100.0 / 12.0;
    if (i <= 0) return monthlyMinor * months;
    final growth = _pow(1 + i, months.toDouble()) - 1;
    var fv = monthlyMinor / 100.0 * growth / i;
    if (dueAtStart) fv *= (1 + i);
    return CalcRound.rupeesToRupeePaise(fv);
  }

  /// XIRR as a percent. [flows] must contain at least one negative and one
  /// positive amount. Newton-Raphson first, bisection fallback.
  static double xirrPct(List<CashFlow> flows) {
    if (flows.length < 2) return 0;
    final hasNeg = flows.any((f) => f.amountMinor < 0);
    final hasPos = flows.any((f) => f.amountMinor > 0);
    if (!hasNeg || !hasPos) return 0;

    final t0 = flows.map((f) => f.date).reduce((a, b) => a.isBefore(b) ? a : b);
    final ts = [
      for (final f in flows)
        f.date.difference(t0).inDays / 365.0,
    ];
    final cfs = [for (final f in flows) f.amountMinor / 100.0];

    double f(double r) {
      if (r <= -1) return double.nan;
      var sum = 0.0;
      for (var i = 0; i < cfs.length; i++) {
        sum += cfs[i] / _pow(1 + r, ts[i]);
      }
      return sum;
    }

    double df(double r) {
      if (r <= -1) return double.nan;
      var sum = 0.0;
      for (var i = 0; i < cfs.length; i++) {
        sum += -ts[i] * cfs[i] / _pow(1 + r, ts[i] + 1);
      }
      return sum;
    }

    // Newton from a few guesses.
    for (final guess in const [0.1, 0.05, 0.2, 0.0]) {
      var r = guess;
      var ok = true;
      for (var i = 0; i < 100; i++) {
        final fv = f(r);
        final dv = df(r);
        if (fv.isNaN || dv.isNaN || dv.abs() < 1e-12) {
          ok = false;
          break;
        }
        final next = r - fv / dv;
        if (next.isNaN || next.isInfinite || next <= -0.999999) {
          ok = false;
          break;
        }
        if ((next - r).abs() < 1e-10) {
          r = next;
          return r * 100.0;
        }
        r = next;
      }
      if (ok && !f(r).isNaN && f(r).abs() < 1e-6) return r * 100.0;
    }

    // Bisection fallback on a wide bracket.
    var lo = -0.9999;
    var hi = 1.0;
    var flo = f(lo);
    var fhi = f(hi);
    var guard = 0;
    while (flo * fhi > 0 && guard < 80) {
      hi *= 2;
      fhi = f(hi);
      guard++;
    }
    if (flo * fhi > 0) return 0; // no bracket — give up gracefully
    for (var i = 0; i < 300; i++) {
      final mid = (lo + hi) / 2;
      final fm = f(mid);
      if (fm.abs() < 1e-9) return mid * 100.0;
      if (flo * fm <= 0) {
        hi = mid;
        fhi = fm;
      } else {
        lo = mid;
        flo = fm;
      }
    }
    return ((lo + hi) / 2) * 100.0;
  }

  /// IRR as a percent for periodic (usually annual) cash flows.
  /// `flows[0]` is period 0. Newton with bisection fallback.
  static double irrPct(List<int> flows) {
    if (flows.length < 2) return 0;
    final hasNeg = flows.any((v) => v < 0);
    final hasPos = flows.any((v) => v > 0);
    if (!hasNeg || !hasPos) return 0;

    double f(double r) {
      if (r <= -1) return double.nan;
      var sum = 0.0;
      for (var i = 0; i < flows.length; i++) {
        sum += flows[i] / _pow(1 + r, i.toDouble());
      }
      return sum;
    }

    double df(double r) {
      if (r <= -1) return double.nan;
      var sum = 0.0;
      for (var i = 1; i < flows.length; i++) {
        sum += -i * flows[i] / _pow(1 + r, i + 1.0);
      }
      return sum;
    }

    var r = 0.1;
    for (var i = 0; i < 100; i++) {
      final fv = f(r);
      final dv = df(r);
      if (fv.isNaN || dv.isNaN || dv.abs() < 1e-12) break;
      final next = r - fv / dv;
      if (next.isNaN || next.isInfinite || next <= -0.999999) break;
      if ((next - r).abs() < 1e-10) return next * 100.0;
      r = next;
    }

    var lo = -0.9999;
    var hi = 1.0;
    var flo = f(lo);
    var fhi = f(hi);
    var guard = 0;
    while (flo * fhi > 0 && guard < 80) {
      hi *= 2;
      fhi = f(hi);
      guard++;
    }
    if (flo * fhi > 0) return 0;
    for (var i = 0; i < 300; i++) {
      final mid = (lo + hi) / 2;
      final fm = f(mid);
      if (fm.abs() < 1e-9) return mid * 100.0;
      if (flo * fm <= 0) {
        hi = mid;
        fhi = fm;
      } else {
        lo = mid;
        flo = fm;
      }
    }
    return ((lo + hi) / 2) * 100.0;
  }
}
