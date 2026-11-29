import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/models/loan_math.dart';

/// Phase 5 loan maths: EMI formulas, amortization invariants and the
/// prepayment what-if.
void main() {
  group('emiMinor', () {
    test('reducing balance: standard ₹1L @ 12% for 12 months', () {
      // P·r·(1+r)^n/((1+r)^n−1), r = 0.01 → 8,884.88…
      expect(
        LoanMath.emiMinor(
          principalMinor: 10000000,
          annualRatePct: 12,
          kind: RateKind.reducing,
          tenureMonths: 12,
        ),
        888488, // ₹8,884.88
      );
    });

    test('reducing balance: zero rate is plain division', () {
      expect(
        LoanMath.emiMinor(
          principalMinor: 12000000,
          annualRatePct: 0,
          kind: RateKind.reducing,
          tenureMonths: 12,
        ),
        1000000, // ₹10,000
      );
    });

    test('flat rate: interest charged up front on the full principal', () {
      // 2L @ 13.5% flat for 24m → interest 54,000 → EMI (200000+54000)/24.
      final interest = LoanMath.flatInterestMinor(
          principalMinor: 20000000, annualRatePct: 13.5, tenureMonths: 24);
      expect(interest, 5400000); // ₹54,000
      expect(
        LoanMath.emiMinor(
          principalMinor: 20000000,
          annualRatePct: 13.5,
          kind: RateKind.flat,
          tenureMonths: 24,
        ),
        1058333, // (200000+54000)/24 = ₹10,583.33
      );
    });

    test('degenerate inputs return 0', () {
      expect(
        LoanMath.emiMinor(
            principalMinor: 0,
            annualRatePct: 10,
            kind: RateKind.reducing,
            tenureMonths: 12),
        0,
      );
      expect(
        LoanMath.emiMinor(
            principalMinor: 1000000,
            annualRatePct: 10,
            kind: RateKind.reducing,
            tenureMonths: 0),
        0,
      );
    });
  });

  group('schedule', () {
    test('reducing: lands on exactly zero, principal sums to the balance', () {
      final rows = LoanMath.schedule(
        balanceMinor: 10000000, // ₹1,00,000
        annualRatePct: 12,
        kind: RateKind.reducing,
        emiMinor: 888488,
        firstDue: DateTime(2026, 12, 5),
      );
      expect(rows, hasLength(12));
      final principalSum =
          rows.fold<int>(0, (s, r) => s + r.principalPartMinor);
      expect(principalSum, 10000000);
      // Interest shrinks as the balance falls.
      expect(rows.first.interestPartMinor,
          greaterThan(rows.last.interestPartMinor));
      // Every due date is the 5th, one month apart, clamped safe.
      for (final r in rows) {
        expect(r.due.day, inInclusiveRange(5, 5));
      }
      // The last EMI is adjusted to clear the balance exactly.
      expect(
        rows.last.emiMinor,
        rows.last.principalPartMinor + rows.last.interestPartMinor,
      );
    });

    test('flat: same interest every month, balance still clears', () {
      final rows = LoanMath.schedule(
        balanceMinor: 20000000,
        annualRatePct: 13.5,
        kind: RateKind.flat,
        emiMinor: 1058333,
        firstDue: DateTime(2027, 1, 10),
        flatPrincipalMinor: 20000000,
        tenureMonths: 24,
      );
      expect(rows, hasLength(24));
      // 54,000 / 24 = ₹2,250 interest every month.
      expect(rows.first.interestPartMinor, 225000);
      expect(rows.last.interestPartMinor, 225000);
      final principalSum =
          rows.fold<int>(0, (s, r) => s + r.principalPartMinor);
      expect(principalSum, 20000000);
    });

    test('due-day clamps into short months (31st → 28th in Feb)', () {
      final rows = LoanMath.schedule(
        balanceMinor: 2000000,
        annualRatePct: 0,
        kind: RateKind.reducing,
        emiMinor: 500000,
        firstDue: DateTime(2027, 1, 31),
      );
      // 4 EMIs of ₹5,000 clear it; Feb's due date clamps to the 28th.
      expect(rows[1].due, DateTime(2027, 2, 28));
      expect(rows.length, 4);
    });

    test('empty when nothing outstanding or a zero EMI', () {
      expect(
        LoanMath.schedule(
            balanceMinor: 0,
            annualRatePct: 10,
            kind: RateKind.reducing,
            emiMinor: 100000,
            firstDue: DateTime(2026, 12, 1)),
        isEmpty,
      );
      expect(
        LoanMath.schedule(
            balanceMinor: 1000000,
            annualRatePct: 10,
            kind: RateKind.reducing,
            emiMinor: 0,
            firstDue: DateTime(2026, 12, 1)),
        isEmpty,
      );
    });
  });

  group('prepay', () {
    // ₹1L @ 12% reducing, 12 EMIs of ₹8,884.88.
    final base = (
      balance: 10000000,
      rate: 12.0,
      emi: 888488,
      firstDue: DateTime(2026, 12, 5),
    );

    test('extra principal shortens the tenure and saves interest', () {
      final schedule = LoanMath.schedule(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        kind: RateKind.reducing,
        emiMinor: base.emi,
        firstDue: base.firstDue,
      );
      final firstPrincipal = schedule.first.principalPartMinor;
      final p = LoanMath.prepay(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        kind: RateKind.reducing,
        emiMinor: base.emi,
        firstDue: base.firstDue,
        extraMinor: 2000000, // ₹20,000 extra with the next EMI
      );
      expect(p.monthsSaved, greaterThan(0));
      expect(p.interestSavedMinor, greaterThan(0));
      expect(p.remainingMonths, lessThan(12));
      expect(
        p.newOutstandingMinor,
        base.balance - firstPrincipal - 2000000,
      );
    });

    test('paying off everything leaves a single month and big savings', () {
      final p = LoanMath.prepay(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        kind: RateKind.reducing,
        emiMinor: base.emi,
        firstDue: base.firstDue,
        extraMinor: 10000000, // clear it entirely
      );
      expect(p.remainingMonths, 1); // only the month the extra is paid with
      expect(p.monthsSaved, 11);
      expect(p.newOutstandingMinor, 0);
      expect(p.interestSavedMinor, greaterThan(0));
    });

    test('zero extra is a no-op', () {
      final p = LoanMath.prepay(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        kind: RateKind.reducing,
        emiMinor: base.emi,
        firstDue: base.firstDue,
        extraMinor: 0,
      );
      expect(p.monthsSaved, 0);
      expect(p.interestSavedMinor, 0);
      expect(p.remainingMonths, 12);
      expect(p.newOutstandingMinor, base.balance);
    });
  });
}
