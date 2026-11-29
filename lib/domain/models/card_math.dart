/// Pure credit-card cycle maths — no drift, no Flutter, fully unit-tested.
///
/// Conventions (Indian cards):
/// * The billing cycle ends on the **statement day**; the statement covers
///   the day after the previous statement date through the statement date.
/// * The bill is due [dueDay] days-of-month later: the same month when the
///   due day falls after the statement date, otherwise the next month.
/// * Statement and due days are clamped to 1–28 (statement days beyond 28
///   would skip short months entirely).
library;

import '../../core/formatting/app_date.dart';

/// How much of the credit limit is used — mirrors the shared ring colours.
enum CardUtilization { healthy, watch, high }

/// One statement cycle with its derived dates.
class CardCycle {
  /// First day covered (inclusive).
  final DateTime cycleStart;

  /// Statement date = last day covered (inclusive).
  final DateTime statementDate;

  /// When the bill must be paid.
  final DateTime dueDate;

  const CardCycle({
    required this.cycleStart,
    required this.statementDate,
    required this.dueDate,
  });
}

class CardMath {
  CardMath._();

  /// Most recent statement date on or before [today], clamped to short
  /// months (the 28th statement of a card still lands in February).
  static DateTime lastStatementDate(DateTime today, int statementDay) {
    final day = statementDay.clamp(1, 28);
    if (today.day >= day) return DateTime(today.year, today.month, day);
    final prev = AppDate.addMonths(DateTime(today.year, today.month, 1), -1);
    return DateTime(prev.year, prev.month, day);
  }

  /// Next statement date strictly after [today].
  static DateTime nextStatementDate(DateTime today, int statementDay) {
    final day = statementDay.clamp(1, 28);
    if (today.day < day) return DateTime(today.year, today.month, day);
    final next = AppDate.addMonths(DateTime(today.year, today.month, 1), 1);
    return DateTime(next.year, next.month, day);
  }

  /// The statement date one cycle before [statementDate].
  static DateTime previousStatementDate(
      DateTime statementDate, int statementDay) {
    final prev =
        AppDate.addMonths(DateTime(statementDate.year, statementDate.month, 1),
            -1);
    return DateTime(prev.year, prev.month,
        statementDay.clamp(1, AppDate.daysInMonth(prev.year, prev.month)));
  }

  /// The cycle a statement covers plus its due date.
  static CardCycle cycleForStatement(
      DateTime statementDate, int statementDay, int dueDay) {
    return CardCycle(
      cycleStart: previousStatementDate(statementDate, statementDay)
          .add(const Duration(days: 1)),
      statementDate: statementDate,
      dueDate: dueDateForStatement(statementDate, dueDay),
    );
  }

  /// Bill due date: [dueDay] of the statement month when it falls after the
  /// statement date, else the next month — clamped to short months.
  static DateTime dueDateForStatement(DateTime statementDate, int dueDay) {
    final day = dueDay.clamp(1, 28);
    if (day > statementDate.day) {
      return DateTime(statementDate.year, statementDate.month, day);
    }
    final next =
        AppDate.addMonths(DateTime(statementDate.year, statementDate.month, 1),
            1);
    return DateTime(
        next.year, next.month, day.clamp(1, AppDate.daysInMonth(next.year, next.month)));
  }

  /// Minimum due: greater of 5% (rounded up to the next rupee) and the ₹200
  /// regulatory floor, never more than the total.
  static int minDueMinor(int totalDueMinor) {
    if (totalDueMinor <= 0) return 0;
    final totalRupees = (totalDueMinor + 99) ~/ 100;
    final fivePctMinor = ((totalRupees * 5 + 99) ~/ 100) * 100;
    var minDue = fivePctMinor < 20000 ? 20000 : fivePctMinor;
    if (minDue > totalDueMinor) minDue = totalDueMinor;
    return minDue;
  }

  static CardUtilization utilization(double fraction) {
    if (fraction < 0.3) return CardUtilization.healthy;
    if (fraction < 0.7) return CardUtilization.watch;
    return CardUtilization.high;
  }
}
