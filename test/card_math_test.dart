import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/domain/models/card_math.dart';

/// Phase 6: pure credit-card cycle maths — statement/due dates, cycle
/// windows, minimum-due computation and utilization bands.
void main() {
  group('lastStatementDate', () {
    test('returns this month when the day has passed', () {
      final d = CardMath.lastStatementDate(DateTime(2026, 11, 17), 5);
      expect(d, DateTime(2026, 11, 5));
    });

    test('today on the statement day still counts', () {
      final d = CardMath.lastStatementDate(DateTime(2026, 11, 5), 5);
      expect(d, DateTime(2026, 11, 5));
    });

    test('rolls back a month before the statement day', () {
      final d = CardMath.lastStatementDate(DateTime(2026, 11, 3), 5);
      expect(d, DateTime(2026, 10, 5));
    });

    test('year rollover backwards', () {
      final d = CardMath.lastStatementDate(DateTime(2026, 1, 2), 5);
      expect(d, DateTime(2025, 12, 5));
    });

    test('days beyond 28 clamp so short months are never skipped', () {
      final d = CardMath.lastStatementDate(DateTime(2026, 11, 30), 30);
      expect(d.day, 28);
      expect(d, DateTime(2026, 11, 28));
    });

    test('a 28-day statement still lands in February', () {
      final d = CardMath.lastStatementDate(DateTime(2026, 3, 1), 28);
      expect(d, DateTime(2026, 2, 28));
    });
  });

  group('nextStatementDate', () {
    test('later this month', () {
      expect(CardMath.nextStatementDate(DateTime(2026, 11, 17), 20),
          DateTime(2026, 11, 20));
    });

    test('on the statement day the next one is next month', () {
      expect(CardMath.nextStatementDate(DateTime(2026, 11, 20), 20),
          DateTime(2026, 12, 20));
    });

    test('next month when the day has passed', () {
      expect(CardMath.nextStatementDate(DateTime(2026, 11, 30), 5),
          DateTime(2026, 12, 5));
    });

    test('year rollover forwards', () {
      expect(CardMath.nextStatementDate(DateTime(2026, 12, 25), 5),
          DateTime(2027, 1, 5));
    });
  });

  group('previousStatementDate', () {
    test('one month back, same day', () {
      expect(CardMath.previousStatementDate(DateTime(2026, 11, 5), 5),
          DateTime(2026, 10, 5));
    });

    test('year rollover backwards', () {
      expect(CardMath.previousStatementDate(DateTime(2026, 1, 5), 5),
          DateTime(2025, 12, 5));
    });

    test('clamps into short months (28 Mar → 28 Feb)', () {
      expect(CardMath.previousStatementDate(DateTime(2026, 3, 28), 28),
          DateTime(2026, 2, 28));
    });
  });

  group('cycleForStatement', () {
    test('cycle = day after the previous statement → statement date', () {
      final c = CardMath.cycleForStatement(DateTime(2026, 11, 5), 5, 25);
      expect(c.cycleStart, DateTime(2026, 10, 6));
      expect(c.statementDate, DateTime(2026, 11, 5));
      expect(c.dueDate, DateTime(2026, 11, 25)); // 25 > 5 → same month
    });

    test('due day before the statement day lands next month', () {
      final c = CardMath.cycleForStatement(DateTime(2026, 10, 20), 20, 5);
      expect(c.cycleStart, DateTime(2026, 9, 21));
      expect(c.dueDate, DateTime(2026, 11, 5));
    });

    test('consecutive cycles tile with no gap', () {
      final a = CardMath.cycleForStatement(DateTime(2026, 11, 5), 5, 25);
      final b = CardMath.cycleForStatement(DateTime(2026, 12, 5), 5, 25);
      expect(b.cycleStart, a.statementDate.add(const Duration(days: 1)));
    });
  });

  group('dueDateForStatement', () {
    test('same month when the due day follows the statement day', () {
      expect(CardMath.dueDateForStatement(DateTime(2026, 11, 5), 25),
          DateTime(2026, 11, 25));
    });

    test('next month otherwise', () {
      expect(CardMath.dueDateForStatement(DateTime(2026, 11, 25), 5),
          DateTime(2026, 12, 5));
    });

    test('equal days roll to the next month', () {
      expect(CardMath.dueDateForStatement(DateTime(2026, 11, 5), 5),
          DateTime(2026, 12, 5));
    });

    test('clamps into short months (28 Feb + 28 → 28 Mar)', () {
      expect(CardMath.dueDateForStatement(DateTime(2026, 2, 28), 28),
          DateTime(2026, 3, 28));
    });
  });

  group('minDueMinor', () {
    test('no dues → no minimum', () {
      expect(CardMath.minDueMinor(0), 0);
    });

    test('regulatory ₹200 floor applies to small bills', () {
      // ₹3,869 → 5% is ₹193.45 → ₹200 floor wins.
      expect(CardMath.minDueMinor(386900), 20000);
      expect(CardMath.minDueMinor(300000), 20000); // ₹3,000 → ₹150 → ₹200
    });

    test('5% rounded up to the next rupee above the floor', () {
      expect(CardMath.minDueMinor(1000000), 50000); // ₹10,000 → ₹500
      expect(CardMath.minDueMinor(4000000), 200000); // ₹40,000 → ₹2,000
      // ₹4,050 → 5% = ₹202.50 → rounds up to ₹203.
      expect(CardMath.minDueMinor(405000), 20300);
      // ₹1,001 → 5% = ₹50.05 — still below the ₹200 floor.
      expect(CardMath.minDueMinor(100100), 20000);
    });

    test('never exceeds the total due', () {
      expect(CardMath.minDueMinor(10000), 10000); // ₹100 bill → ₹100 min
      expect(CardMath.minDueMinor(100), 100); // ₹1 bill → ₹1 min
    });
  });

  group('utilization', () {
    test('healthy below 30%', () {
      expect(CardMath.utilization(0), CardUtilization.healthy);
      expect(CardMath.utilization(0.29), CardUtilization.healthy);
    });

    test('watch from 30% up to 70%', () {
      expect(CardMath.utilization(0.3), CardUtilization.watch);
      expect(CardMath.utilization(0.69), CardUtilization.watch);
    });

    test('high at 70% and beyond', () {
      expect(CardMath.utilization(0.7), CardUtilization.high);
      expect(CardMath.utilization(1.0), CardUtilization.high);
    });
  });

  test('statement maths agree with the ISO date keys used by the db', () {
    final c = CardMath.cycleForStatement(DateTime(2026, 11, 5), 5, 25);
    expect(AppDate.dateKey(c.cycleStart), '2026-10-06');
    expect(AppDate.dateKey(c.dueDate), '2026-11-25');
  });
}
