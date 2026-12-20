import 'dart:math' as math;

import 'enums.dart';

/// How the EMI is rounded when it is derived from the exact formula.
///
/// Banks quote EMIs in whole rupees; the last paise are absorbed by the final
/// instalment. [rupee] is the default (half-up), [paise] keeps the exact
/// paise for tools/tests that want the unrounded figure.
enum EmiRounding { rupee, paise }

/// One amortization month, before it is persisted.
class ScheduleRow {
  final int seq; // 1-based within the loan
  final DateTime due;
  final int emiMinor;
  final int principalPartMinor;
  final int interestPartMinor;

  const ScheduleRow({
    required this.seq,
    required this.due,
    required this.emiMinor,
    required this.principalPartMinor,
    required this.interestPartMinor,
  });

  bool get isLastPrincipal => principalPartMinor > 0 && emiMinor > 0;
}

/// Result of a prepayment what-if. Every figure is derived from two full
/// schedules (before and after), so the results card can never disagree with
/// itself the way ad-hoc formulas can.
class PrepayPreview {
  /// Interest you no longer pay (before − after), floored at 0.
  final int interestSavedMinor;

  /// How many EMIs drop out of the schedule.
  final int monthsSaved;

  /// Remaining months after the prepayment (including the current EMI month).
  final int remainingMonths;

  /// Outstanding right after applying the extra payment.
  final int newOutstandingMinor;

  /// The prepayment mode this preview was computed for.
  final PrepayMode mode;

  /// The EMI after the prepayment (equal to the old EMI for [reduceTenure]).
  final int newEmiMinor;

  /// Foreclosure / processing charge on the prepaid amount.
  final int chargesMinor;

  /// GST charged on [chargesMinor].
  final int gstMinor;

  /// The extra principal the user typed.
  final int extraMinor;

  /// What actually leaves the bank today: extra + charges + GST.
  final int totalOutflowMinor;

  /// Payoff to close the whole loan today (principal + one month's interest +
  /// charges + GST). Useful for a full-foreclosure quote.
  final int foreclosurePayoffMinor;

  /// Interest already scheduled before the prepayment.
  final int interestBeforeMinor;

  /// Interest still scheduled after the prepayment.
  final int interestAfterMinor;

  /// APR (Annual Percentage Rate) including upfront charges.
  final double? aprPct;

  /// IRR (Internal Rate of Return) - monthly rate annualised as (1+irr)^12 - 1.
  final double? irrPct;

  const PrepayPreview({
    required this.interestSavedMinor,
    required this.monthsSaved,
    required this.remainingMonths,
    required this.newOutstandingMinor,
    this.mode = PrepayMode.reduceTenure,
    this.newEmiMinor = 0,
    this.chargesMinor = 0,
    this.gstMinor = 0,
    this.extraMinor = 0,
    this.totalOutflowMinor = 0,
    this.foreclosurePayoffMinor = 0,
    this.interestBeforeMinor = 0,
    this.interestAfterMinor = 0,
    this.aprPct,
    this.irrPct,
  });
}

/// Cost summary for a loan (total cost, APR, IRR).
class LoanCostSummary {
  /// Total principal disbursed (loan amount).
  final int principalMinor;

  /// Total upfront charges paid at disbursement (processing fee + insurance + GST).
  final int upfrontChargesMinor;

  /// Total EMI payments over the full tenure.
  final int totalEmiMinor;

  /// Total interest paid over the full tenure.
  final int totalInterestMinor;

  /// Total cost of credit = upfront charges + total interest.
  final int totalCostOfCreditMinor;

  /// Net amount received by borrower = principal - upfront charges.
  final int netDisbursedMinor;

  /// APR (Annual Percentage Rate) including upfront charges.
  final double aprPct;

  /// IRR (Internal Rate of Return) - monthly rate annualised as (1+irr)^12 - 1.
  final double irrPct;

  /// Nominal annual rate (monthly IRR × 12).
  final double nominalAprPct;

  const LoanCostSummary({
    required this.principalMinor,
    required this.upfrontChargesMinor,
    required this.totalEmiMinor,
    required this.totalInterestMinor,
    required this.totalCostOfCreditMinor,
    required this.netDisbursedMinor,
    required this.aprPct,
    required this.irrPct,
    required this.nominalAprPct,
  });
}

/// Pure, testable loan maths. The data layer feeds raw numbers; this file
/// never touches the database.
///
/// Itemised "close the loan today" quote. Every component comes from the
/// same [LoanMath.foreclosureBreakdown] call, so the headline and the
/// breakdown can never disagree.
class PayoffBreakdown {
  final int outstandingMinor;
  final int accruedInterestMinor;
  final int chargesMinor;
  final int gstMinor;

  const PayoffBreakdown({
    required this.outstandingMinor,
    required this.accruedInterestMinor,
    required this.chargesMinor,
    required this.gstMinor,
  });

  int get totalMinor =>
      outstandingMinor + accruedInterestMinor + chargesMinor + gstMinor;
}

/// Money = int minor units (paise). EMIs are whole rupees by default (bank
/// style), and the final instalment is always trimmed so the schedule lands
/// on exactly zero principal.
class LoanMath {
  LoanMath._();

  static double _monthlyRate(double annualRatePct) => annualRatePct / 12 / 100;

  /// The standard EMI for a loan.
  ///
  /// * Reducing balance: `P·r·(1+r)^n / ((1+r)^n − 1)` — the bank-standard
  ///   formula, where interest is charged on the outstanding balance.
  /// * Flat rate: interest = `P·rate·n/12` charged up front, split evenly.
  /// * Zero rate (friends & family): plain `P / n`.
  ///
  /// The result is rounded to a whole rupee (half-up) by default.
  static int emiMinor({
    required int principalMinor,
    required double annualRatePct,
    required RateKind kind,
    required int tenureMonths,
    EmiRounding rounding = EmiRounding.rupee,
  }) {
    if (tenureMonths <= 0 || principalMinor <= 0) return 0;
    if (kind == RateKind.flat) {
      final totalInterest = flatInterestMinor(
        principalMinor: principalMinor,
        annualRatePct: annualRatePct,
        tenureMonths: tenureMonths,
      );
      return _roundEmi((principalMinor + totalInterest) / tenureMonths, rounding);
    }
    final exact = _emiExact(
      principalMinor: principalMinor.toDouble(),
      annualRatePct: annualRatePct,
      tenureMonths: tenureMonths,
    );
    return _roundEmi(exact, rounding);
  }

  /// Unrounded reducing-balance EMI (paise) — used by the effective-rate
  /// solver and by tests that want the raw figure.
  static double _emiExact({
    required double principalMinor,
    required double annualRatePct,
    required int tenureMonths,
  }) {
    final r = _monthlyRate(annualRatePct);
    if (r <= 0) return principalMinor / tenureMonths;
    final pow = math.pow(1 + r, tenureMonths).toDouble();
    return principalMinor * r * pow / (pow - 1);
  }

  /// Total interest for a flat-rate loan, charged on the full principal.
  static int flatInterestMinor({
    required int principalMinor,
    required double annualRatePct,
    required int tenureMonths,
  }) =>
      _roundToPaise(principalMinor * annualRatePct / 100 * tenureMonths / 12);

  /// The reducing-balance annual rate that produces the same EMI as a flat
  /// rate loan. Solved numerically (bisection) so it is honest, not the rough
  /// `2n/(n+1)` rule of thumb. Returns 0 for zero-interest / degenerate loans.
  static double effectiveAnnualRatePct({
    required int principalMinor,
    required double annualRatePct,
    required RateKind kind,
    required int tenureMonths,
  }) {
    if (principalMinor <= 0 || tenureMonths <= 0 || annualRatePct <= 0) {
      return 0;
    }
    if (kind == RateKind.reducing) return annualRatePct;
    final target = _emiExact(
      principalMinor: principalMinor.toDouble(),
      annualRatePct: 0,
      tenureMonths: tenureMonths,
    );
    // The flat EMI is (principal + flat interest) / n. Its exact equivalent.
    final flatTotal =
        principalMinor + flatInterestMinor(
          principalMinor: principalMinor,
          annualRatePct: annualRatePct,
          tenureMonths: tenureMonths,
        );
    final targetEmi = flatTotal / tenureMonths;
    var lo = 0.0;
    var hi = 100.0;
    for (var i = 0; i < 80; i++) {
      final mid = (lo + hi) / 2;
      final emi = _emiExact(
        principalMinor: principalMinor.toDouble(),
        annualRatePct: mid,
        tenureMonths: tenureMonths,
      );
      if (emi > targetEmi) {
        hi = mid;
      } else {
        lo = mid;
      }
    }
    // Guard against the degenerate branch (target <= zero-rate EMI).
    if (target <= 0) return 0;
    return (lo + hi) / 2;
  }

  /// Full amortization schedule: one row per month until the balance clears.
  ///
  /// * Reducing: interest accrues on the outstanding balance each month.
  /// * Flat: the same interest every month ([flatPrincipalMinor] +
  ///   [tenureMonths] define it; balance is display-only).
  /// * The last month is trimmed so the principal lands on exactly zero.
  /// * [dueDay] anchors the day-of-month across short months (31 → month end);
  ///   when omitted the first row's day is used.
  static List<ScheduleRow> schedule({
    required int balanceMinor,
    required double annualRatePct,
    required RateKind kind,
    required int emiMinor,
    required DateTime firstDue,
    int? flatPrincipalMinor,
    int? tenureMonths,
    int? dueDay,
    int? finalSeq,
    int maxMonths = 600,
  }) {
    if (balanceMinor <= 0 || emiMinor <= 0) return const [];
    final r = _monthlyRate(annualRatePct);
    final anchorDay = (dueDay ?? firstDue.day).clamp(1, 31);
    final monthlyFlatInterest = kind == RateKind.flat &&
            flatPrincipalMinor != null &&
            tenureMonths != null &&
            tenureMonths > 0
        ? flatInterestMinor(
              principalMinor: flatPrincipalMinor,
              annualRatePct: annualRatePct,
              tenureMonths: tenureMonths,
            ) /
            tenureMonths
        : 0.0;

    var balance = balanceMinor;
    final rows = <ScheduleRow>[];
    var due = firstDue;
    for (var seq = 1; seq <= maxMonths; seq++) {
      final interest = kind == RateKind.flat
          ? _roundToPaise(monthlyFlatInterest)
          : _roundToPaise(balance * r);
      var principal = emiMinor - interest;
      if (principal <= 0) {
        // The EMI cannot cover the interest — the schedule would never end.
        // The editor prevents this input (EMI is auto-computed).
        break;
      }
      // The final instalment absorbs the rounding residue and zeroes the
      // balance exactly — never leave a ₹1 stub or a tiny extra month. When
      // the tenure is known, the last scheduled month is forced to clear the
      // balance so the loan keeps its advertised number of EMIs.
      if (principal >= balance || (finalSeq != null && seq >= finalSeq)) {
        principal = balance;
      }
      final remaining = balance - principal;
      if (remaining > 0 && remaining <= 1000) {
        // Sub-₹10 residue: fold it into this instalment and finish.
        rows.add(ScheduleRow(
          seq: seq,
          due: due,
          emiMinor: principal + remaining + interest,
          principalPartMinor: principal + remaining,
          interestPartMinor: interest,
        ));
        break;
      }
      rows.add(ScheduleRow(
        seq: seq,
        due: due,
        emiMinor: principal + interest,
        principalPartMinor: principal,
        interestPartMinor: interest,
      ));
      balance = remaining;
      if (balance <= 0) break;
      due = _dueForMonth(due.year, due.month + 1, anchorDay);
    }
    return rows;
  }

  /// A prepayment what-if. The default ([PrepayMode.reduceTenure]) keeps the
  /// EMI and shortens the loan; [PrepayMode.reduceEmi] keeps the tenure and
  /// lowers the EMI. Charges and GST are computed on the prepaid amount.
  static PrepayPreview prepay({
    required int balanceMinor,
    required double annualRatePct,
    required RateKind kind,
    required int emiMinor,
    required DateTime firstDue,
    required int extraMinor,
    int? flatPrincipalMinor,
    int? tenureMonths,
    int? dueDay,
    PrepayMode mode = PrepayMode.reduceTenure,
    double chargesPct = 0,
    double gstPct = 18,
    int minPrepayMinor = 0,
  }) {
    final before = schedule(
      balanceMinor: balanceMinor,
      annualRatePct: annualRatePct,
      kind: kind,
      emiMinor: emiMinor,
      firstDue: firstDue,
      flatPrincipalMinor: flatPrincipalMinor,
      tenureMonths: tenureMonths,
      dueDay: dueDay,
      finalSeq: tenureMonths,
    );
    final foreclosure = foreclosurePayoff(
      balanceMinor: balanceMinor,
      annualRatePct: annualRatePct,
      chargesPct: chargesPct,
      gstPct: gstPct,
    );
    if (before.isEmpty || extraMinor <= 0 || extraMinor < minPrepayMinor) {
      return PrepayPreview(
        interestSavedMinor: 0,
        monthsSaved: 0,
        remainingMonths: before.length,
        newOutstandingMinor: balanceMinor,
        mode: mode,
        newEmiMinor: emiMinor,
        extraMinor: extraMinor,
        interestBeforeMinor: _interestOf(before),
        interestAfterMinor: _interestOf(before),
        foreclosurePayoffMinor: foreclosure,
      );
    }

    final first = before.first;
    final charges = _roundToPaise(extraMinor * chargesPct / 100);
    final gst = _roundToPaise(charges * gstPct / 100);
    final principalAfterFirst = balanceMinor - first.principalPartMinor;
    final newBalance = math.max(0, principalAfterFirst - extraMinor);

    var newEmi = emiMinor;
    List<ScheduleRow> after;
    if (newBalance == 0) {
      after = const <ScheduleRow>[];
    } else if (mode == PrepayMode.reduceEmi) {
      final remaining = math.max(1, before.length - 1);
      newEmi = emiMinorForRemaining(
        balanceMinor: newBalance,
        annualRatePct: annualRatePct,
        kind: kind,
        tenureMonths: remaining,
        flatPrincipalMinor: flatPrincipalMinor,
        flatTenureMonths: tenureMonths,
      );
      after = schedule(
        balanceMinor: newBalance,
        annualRatePct: annualRatePct,
        kind: kind,
        emiMinor: newEmi,
        firstDue: _dueForMonth(first.due.year, first.due.month + 1,
            (dueDay ?? first.due.day).clamp(1, 31)),
        flatPrincipalMinor: flatPrincipalMinor,
        tenureMonths: tenureMonths,
        dueDay: dueDay,
        finalSeq: math.max(1, before.length - 1),
      );
    } else {
      after = schedule(
        balanceMinor: newBalance,
        annualRatePct: annualRatePct,
        kind: kind,
        emiMinor: emiMinor,
        firstDue: _dueForMonth(first.due.year, first.due.month + 1,
            (dueDay ?? first.due.day).clamp(1, 31)),
        flatPrincipalMinor: flatPrincipalMinor,
        tenureMonths: tenureMonths,
        dueDay: dueDay,
        finalSeq: math.max(1, before.length - 1),
      );
    }

    final interestBefore = _interestOf(before);
    final interestAfter = first.interestPartMinor + _interestOf(after);
    return PrepayPreview(
      interestSavedMinor: math.max(0, interestBefore - interestAfter),
      monthsSaved: math.max(0, before.length - (after.length + 1)),
      remainingMonths: after.length + 1,
      newOutstandingMinor: newBalance,
      mode: mode,
      newEmiMinor: newEmi,
      chargesMinor: charges,
      gstMinor: gst,
      extraMinor: extraMinor,
      totalOutflowMinor: extraMinor + charges + gst,
      foreclosurePayoffMinor: foreclosure,
      interestBeforeMinor: interestBefore,
      interestAfterMinor: interestAfter,
    );
  }

  /// The EMI needed to clear [balanceMinor] over [tenureMonths], honouring a
  /// flat loan's original principal (flat interest does not reduce after a
  /// prepayment — the bank keeps the same monthly interest, only the principal
  /// tail shrinks). Used by [PrepayMode.reduceEmi].
  static int emiMinorForRemaining({
    required int balanceMinor,
    required double annualRatePct,
    required RateKind kind,
    required int tenureMonths,
    int? flatPrincipalMinor,
    int? flatTenureMonths,
  }) {
    if (tenureMonths <= 0 || balanceMinor <= 0) return 0;
    if (kind == RateKind.flat &&
        flatPrincipalMinor != null &&
        flatTenureMonths != null &&
        flatTenureMonths > 0) {
      final monthlyInterest = flatInterestMinor(
            principalMinor: flatPrincipalMinor,
            annualRatePct: annualRatePct,
            tenureMonths: flatTenureMonths,
          ) /
          flatTenureMonths;
      return _roundEmi(balanceMinor / tenureMonths + monthlyInterest,
          EmiRounding.rupee);
    }
    return emiMinor(
      principalMinor: balanceMinor,
      annualRatePct: annualRatePct,
      kind: kind,
      tenureMonths: tenureMonths,
    );
  }

  /// What it costs to close the loan today: outstanding principal + one
  /// month's accrued interest + foreclosure charges + GST on those charges.
  static PayoffBreakdown foreclosureBreakdown({
    required int balanceMinor,
    required double annualRatePct,
    double chargesPct = 0,
    double gstPct = 18,
  }) {
    if (balanceMinor <= 0) {
      return const PayoffBreakdown(
        outstandingMinor: 0,
        accruedInterestMinor: 0,
        chargesMinor: 0,
        gstMinor: 0,
      );
    }
    final accrued = _roundToPaise(balanceMinor * _monthlyRate(annualRatePct));
    final charges = _roundToPaise(balanceMinor * chargesPct / 100);
    final gst = _roundToPaise(charges * gstPct / 100);
    return PayoffBreakdown(
      outstandingMinor: balanceMinor,
      accruedInterestMinor: accrued,
      chargesMinor: charges,
      gstMinor: gst,
    );
  }

  static int foreclosurePayoff({
    required int balanceMinor,
    required double annualRatePct,
    double chargesPct = 0,
    double gstPct = 18,
  }) {
    return foreclosureBreakdown(
      balanceMinor: balanceMinor,
      annualRatePct: annualRatePct,
      chargesPct: chargesPct,
      gstPct: gstPct,
    ).totalMinor;
  }

  /// Total interest in a schedule.
  static int interestOf(List<ScheduleRow> rows) => _interestOf(rows);

  static int _interestOf(List<ScheduleRow> rows) =>
      rows.fold<int>(0, (s, x) => s + x.interestPartMinor);

  /// Computes the loan cost summary including APR and IRR.
  ///
  /// APR includes upfront charges in the cost of credit, computed by solving
  /// for the rate that equates the present value of all payments to the net
  /// amount disbursed (principal - upfront charges).
  ///
  /// IRR is the monthly internal rate of return that makes NPV = 0, then
  /// annualised as (1+monthly_irr)^12 - 1. The nominal APR is monthly_irr * 12.
  static LoanCostSummary costSummary({
    required int principalMinor,
    required double annualRatePct,
    required RateKind kind,
    required int tenureMonths,
    required int emiMinor,
    required int upfrontChargesMinor,
    required int upfrontGstMinor,
  }) {
    final totalUpfrontCharges = upfrontChargesMinor + upfrontGstMinor;
    final netDisbursed = principalMinor - totalUpfrontCharges;

    // For flat loans, total interest is known upfront
    int totalInterest;
    if (kind == RateKind.flat) {
      totalInterest = flatInterestMinor(
        principalMinor: principalMinor,
        annualRatePct: annualRatePct,
        tenureMonths: tenureMonths,
      );
    } else {
      // For reducing balance, compute from schedule
      final schedule = LoanMath.schedule(
        balanceMinor: principalMinor,
        annualRatePct: annualRatePct,
        kind: kind,
        emiMinor: emiMinor,
        firstDue: DateTime.now(), // date doesn't matter for interest calc
        tenureMonths: tenureMonths,
      );
      totalInterest = _interestOf(schedule);
    }

    final totalEmi = emiMinor * tenureMonths;
    final totalCostOfCredit = totalUpfrontCharges + totalInterest;

    // APR: solve for rate where PV of payments = net disbursed
    // For flat loans, APR = effective rate + upfront charges effect
    // For reducing, we solve numerically
    double apr = 0;
    double irr = 0;

    if (netDisbursed > 0 && tenureMonths > 0) {
      // Monthly IRR solver (bisection)
      irr = _monthlyIrr(
        netDisbursed: netDisbursed.toDouble(),
        emiMinor: emiMinor.toDouble(),
        tenureMonths: tenureMonths,
        totalUpfrontCharges: totalUpfrontCharges.toDouble(),
      );

      // APR = (1 + monthly_irr)^12 - 1
      apr = math.pow(1 + irr, 12) - 1;
    }

    final nominalApr = irr * 12;

    return LoanCostSummary(
      principalMinor: principalMinor,
      upfrontChargesMinor: totalUpfrontCharges,
      totalEmiMinor: totalEmi,
      totalInterestMinor: totalInterest,
      totalCostOfCreditMinor: totalCostOfCredit,
      netDisbursedMinor: netDisbursed,
      aprPct: apr * 100,
      irrPct: irr * 100,
      nominalAprPct: nominalApr * 100,
    );
  }

  /// Solves for the monthly IRR that makes NPV = 0.
  ///
  /// Cash flow: -net_disbursed at t=0, then +emi each month for tenure_months.
  /// Uses bisection on the monthly rate.
  static double _monthlyIrr({
    required double netDisbursed,
    required double emiMinor,
    required int tenureMonths,
    required double totalUpfrontCharges,
  }) {
    if (netDisbursed <= 0 || emiMinor <= 0 || tenureMonths <= 0) return 0;

    // Check if even zero rate works
    if (emiMinor * tenureMonths <= netDisbursed) return 0;

    var lo = 0.0;
    var hi = 0.5; // 50% monthly = huge, should be enough

    // NPV function: -netDisbursed + Σ(emi / (1+r)^t)
    double npv(double r) {
      if (r <= 0) return emiMinor * tenureMonths - netDisbursed;
      double sum = 0;
      double factor = 1 + r;
      double denom = factor;
      for (int t = 1; t <= tenureMonths; t++) {
        sum += emiMinor / denom;
        denom *= factor;
      }
      return sum - netDisbursed;
    }

    // Bisection
    for (int i = 0; i < 80; i++) {
      final mid = (lo + hi) / 2;
      if (npv(mid) > 0) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo + hi) / 2;
  }

  /// Computes the equivalent APR for a flat-rate loan including upfront charges.
  /// Returns the IRR-based APR.
  static double flatLoanApr({
    required int principalMinor,
    required double annualRatePct,
    required int tenureMonths,
    required int upfrontChargesMinor,
    required int upfrontGstMinor,
  }) {
    final emi = emiMinor(
      principalMinor: principalMinor,
      annualRatePct: annualRatePct,
      kind: RateKind.flat,
      tenureMonths: tenureMonths,
    );
    return costSummary(
      principalMinor: principalMinor,
      annualRatePct: annualRatePct,
      kind: RateKind.flat,
      tenureMonths: tenureMonths,
      emiMinor: emi,
      upfrontChargesMinor: upfrontChargesMinor,
      upfrontGstMinor: upfrontGstMinor,
    ).aprPct;
  }

  /// The [day] of the given month, clamped to the month length. Handles
  /// month-end anchors (31 → 28/29/30) and odd-day starts.
  static DateTime _dueForMonth(int year, int month, int day) {
    var y = year;
    var m = month;
    while (m > 12) {
      m -= 12;
      y++;
    }
    while (m < 1) {
      m += 12;
      y--;
    }
    return DateTime(y, m, math.min(day, _Date.daysInMonth(y, m)));
  }

  /// Half-up to a whole rupee when [rounding] is [EmiRounding.rupee].
  static int _roundEmi(double minor, EmiRounding rounding) {
    if (rounding == EmiRounding.paise) return _roundToPaise(minor);
    return ((minor / 100).round()) * 100;
  }

  static int _roundToPaise(double minor) => minor.round();
}

/// Minimal date helpers so this file stays pure. Mirrors [AppDate] semantics.
class _Date {
  static int daysInMonth(int y, int m) {
    const dm = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    if (m == 2 && _leap(y)) return 29;
    return dm[m - 1];
  }

  static bool _leap(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;
}
