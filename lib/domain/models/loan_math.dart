import 'dart:math' as math;

import 'enums.dart';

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
}

/// Result of a prepayment what-if.
class PrepayPreview {
  /// Interest you no longer pay (before − after), floored at 0.
  final int interestSavedMinor;

  /// How many EMIs drop out of the schedule.
  final int monthsSaved;

  /// Remaining months after the prepayment.
  final int remainingMonths;

  /// Outstanding right after applying the extra payment.
  final int newOutstandingMinor;

  const PrepayPreview({
    required this.interestSavedMinor,
    required this.monthsSaved,
    required this.remainingMonths,
    required this.newOutstandingMinor,
  });
}

/// Pure, testable loan maths. The data layer feeds raw numbers; this file
/// never touches the database.
///
/// Money = int minor units (paise). All EMIs and parts are whole rupees
/// (minor units divisible by 100); rounding drift is absorbed by the final
/// month, so a schedule always lands on exactly zero.
class LoanMath {
  LoanMath._();

  static double _monthlyRate(double annualRatePct) => annualRatePct / 12 / 100;

  /// The standard EMI for a loan.
  ///
  /// * Reducing balance: `P·r·(1+r)^n / ((1+r)^n − 1)` — the bank-standard
  ///   formula, where interest is charged on the outstanding balance.
  /// * Flat rate: interest = `P·rate·n/12` charged up front, split evenly.
  /// * Zero rate (friends & family): plain `P / n`.
  static int emiMinor({
    required int principalMinor,
    required double annualRatePct,
    required RateKind kind,
    required int tenureMonths,
  }) {
    if (tenureMonths <= 0 || principalMinor <= 0) return 0;
    if (kind == RateKind.flat) {
      final totalInterest = flatInterestMinor(
        principalMinor: principalMinor,
        annualRatePct: annualRatePct,
        tenureMonths: tenureMonths,
      );
      return _roundRupee((principalMinor + totalInterest) / tenureMonths);
    }
    final r = _monthlyRate(annualRatePct);
    if (r <= 0) return _roundRupee(principalMinor / tenureMonths);
    final pow = math.pow(1 + r, tenureMonths).toDouble();
    return _roundRupee(principalMinor * r * pow / (pow - 1));
  }

  /// Total interest for a flat-rate loan, charged on the full principal.
  static int flatInterestMinor({
    required int principalMinor,
    required double annualRatePct,
    required int tenureMonths,
  }) =>
      _roundRupee(principalMinor * annualRatePct / 100 * tenureMonths / 12);

  /// Full amortization schedule: one row per month until the balance clears.
  ///
  /// * Reducing: interest accrues on the outstanding balance each month.
  /// * Flat: the same interest every month ([flatPrincipalMinor] +
  ///   [tenureMonths] define it; balance is display-only).
  /// * The last month is adjusted so the balance lands exactly on zero.
  static List<ScheduleRow> schedule({
    required int balanceMinor,
    required double annualRatePct,
    required RateKind kind,
    required int emiMinor,
    required DateTime firstDue,
    int? flatPrincipalMinor,
    int? tenureMonths,
    int maxMonths = 600,
  }) {
    if (balanceMinor <= 0 || emiMinor <= 0) return const [];
    final r = _monthlyRate(annualRatePct);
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
          ? _roundRupee(monthlyFlatInterest)
          : _roundRupee(balance * r);
      var principal = emiMinor - interest;
      if (principal <= 0) {
        // The EMI cannot cover the interest — the schedule would never end.
        // Bail out; the editor prevents this input (EMI is auto-computed).
        break;
      }
      // The fixed integer EMI drifts from the exact one by ≤½ paise per
      // month; once the leftover is within that accumulated drift, sweep it
      // into this month so the schedule lands on exactly zero with no stub.
      if (balance - principal <= 0.5 * (seq + 1)) {
        principal = balance;
      }
      rows.add(ScheduleRow(
        seq: seq,
        due: due,
        emiMinor: principal + interest,
        principalPartMinor: principal,
        interestPartMinor: interest,
      ));
      balance -= principal;
      if (balance <= 0) break;
      due = _nextDue(due);
    }
    return rows;
  }

  /// A prepayment what-if: extra principal paid along with the **next**
  /// installment shortens the tenure (the EMI stays the same).
  static PrepayPreview prepay({
    required int balanceMinor,
    required double annualRatePct,
    required RateKind kind,
    required int emiMinor,
    required DateTime firstDue,
    required int extraMinor,
    int? flatPrincipalMinor,
    int? tenureMonths,
  }) {
    final before = schedule(
      balanceMinor: balanceMinor,
      annualRatePct: annualRatePct,
      kind: kind,
      emiMinor: emiMinor,
      firstDue: firstDue,
      flatPrincipalMinor: flatPrincipalMinor,
      tenureMonths: tenureMonths,
    );
    if (before.isEmpty || extraMinor <= 0) {
      return PrepayPreview(
        interestSavedMinor: 0,
        monthsSaved: 0,
        remainingMonths: before.length,
        newOutstandingMinor: balanceMinor,
      );
    }

    final first = before.first;
    final newBalance =
        math.max(0, balanceMinor - first.principalPartMinor - extraMinor);
    final after = newBalance == 0
        ? const <ScheduleRow>[]
        : schedule(
            balanceMinor: newBalance,
            annualRatePct: annualRatePct,
            kind: kind,
            emiMinor: emiMinor,
            firstDue: _nextDue(first.due),
            flatPrincipalMinor: flatPrincipalMinor,
            tenureMonths: tenureMonths,
          );

    int interestOf(List<ScheduleRow> rows) =>
        rows.fold<int>(0, (s, x) => s + x.interestPartMinor);
    return PrepayPreview(
      interestSavedMinor:
          math.max(0, interestOf(before) - (first.interestPartMinor + interestOf(after))),
      monthsSaved: math.max(0, before.length - (after.length + 1)),
      remainingMonths: after.length + 1,
      newOutstandingMinor: newBalance,
    );
  }

  /// The same due-day next month, clamped to short months (31st → 30th/28th).
  static DateTime _nextDue(DateTime d) {
    final total = d.month; // month-1 + 1
    final y = d.year + total ~/ 12;
    final m = total % 12 + 1;
    final day = math.min(d.day, _Date.daysInMonth(y, m));
    return DateTime(y, m, day);
  }

  static int _roundRupee(double minor) => minor.round();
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
