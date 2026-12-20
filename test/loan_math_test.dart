import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/loan_math.dart';

/// Phase 5 loan maths: bank-style EMI rounding, amortization invariants,
/// effective flat rate, and the prepayment what-if (both modes + charges).
void main() {
  group('emiMinor', () {
    test('reducing balance: standard ₹1L @ 12% for 12 months', () {
      // Exact 8,884.88 → bank EMI rounded half-up to ₹8,885.
      expect(
        LoanMath.emiMinor(
          principalMinor: 10000000,
          annualRatePct: 12,
          kind: RateKind.reducing,
          tenureMonths: 12,
        ),
        888500,
      );
    });

    test('reducing balance: paise rounding is available on request', () {
      expect(
        LoanMath.emiMinor(
          principalMinor: 10000000,
          annualRatePct: 12,
          kind: RateKind.reducing,
          tenureMonths: 12,
          rounding: EmiRounding.paise,
        ),
        888488,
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
        1058300, // (200000+54000)/24 = ₹10,583.33 → ₹10,583
      );
    });

    test('reference cases match the bank quote within ₹1', () {
      // EMI, expected rupees (rounded).
      final cases = <({int p, double r, int n, int emi})>[
        (p: 1000000, r: 10, n: 15, emi: 71200), // ₹10,000 @10% 15m
        (p: 50000000, r: 9, n: 60, emi: 1037900), // ₹5,00,000 @9% 60m
        (p: 250000000, r: 8.5, n: 240, emi: 2169700), // ₹25L @8.5% 240m
      ];
      for (final c in cases) {
        final emi = LoanMath.emiMinor(
          principalMinor: c.p,
          annualRatePct: c.r,
          kind: RateKind.reducing,
          tenureMonths: c.n,
        );
        expect((emi - c.emi).abs(), lessThanOrEqualTo(100),
            reason: '₹${c.p / 100} @${c.r}% ${c.n}m');
      }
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
    /// Asserts the schedule's principal lands on exactly the borrowed amount.
    void expectClears(List<ScheduleRow> rows, int principalMinor) {
      final principalSum =
          rows.fold<int>(0, (s, r) => s + r.principalPartMinor);
      expect(principalSum, principalMinor, reason: 'principal must sum');
      for (final r in rows) {
        expect(r.principalPartMinor, greaterThan(0));
        expect(r.emiMinor, r.principalPartMinor + r.interestPartMinor);
      }
    }

    test('reducing: lands on exactly zero, principal sums to the balance', () {
      final rows = LoanMath.schedule(
        balanceMinor: 10000000, // ₹1,00,000
        annualRatePct: 12,
        kind: RateKind.reducing,
        emiMinor: 888500,
        firstDue: DateTime(2026, 12, 5),
      );
      expect(rows, hasLength(12));
      expectClears(rows, 10000000);
      expect(rows.first.interestPartMinor,
          greaterThan(rows.last.interestPartMinor));
      for (final r in rows) {
        expect(r.due.day, 5);
      }
    });

    test('reference tenures clear to zero within one extra month', () {
      final cases = <({int p, double r, int n})>[
        (p: 1000000, r: 10, n: 15),
        (p: 50000000, r: 9, n: 60),
        (p: 250000000, r: 8.5, n: 240),
      ];
      for (final c in cases) {
        final emi = LoanMath.emiMinor(
          principalMinor: c.p,
          annualRatePct: c.r,
          kind: RateKind.reducing,
          tenureMonths: c.n,
        );
        final rows = LoanMath.schedule(
          balanceMinor: c.p,
          annualRatePct: c.r,
          kind: RateKind.reducing,
          emiMinor: emi,
          firstDue: DateTime(2026, 1, 5),
          tenureMonths: c.n,
        );
        expect(rows.length, inInclusiveRange(c.n - 1, c.n + 1),
            reason: '₹${c.p / 100} @${c.r}% ${c.n}m');
        expectClears(rows, c.p);
        // The final closing balance is zero by construction (last principal
        // equals the remaining balance).
        final sum = rows.fold<int>(0, (s, r) => s + r.principalPartMinor);
        expect(sum - c.p, 0);
      }
    });

    test('flat: same interest every month, balance still clears', () {
      final rows = LoanMath.schedule(
        balanceMinor: 20000000,
        annualRatePct: 13.5,
        kind: RateKind.flat,
        emiMinor: 1058300,
        firstDue: DateTime(2027, 1, 10),
        flatPrincipalMinor: 20000000,
        tenureMonths: 24,
      );
      expect(rows, hasLength(24));
      expect(rows.first.interestPartMinor, 225000);
      expect(rows.last.interestPartMinor, 225000);
      expectClears(rows, 20000000);
    });

    test('zero interest, one-month and very large loans all clear', () {
      final zero = LoanMath.schedule(
        balanceMinor: 12000000,
        annualRatePct: 0,
        kind: RateKind.reducing,
        emiMinor: 1000000,
        firstDue: DateTime(2026, 12, 1),
      );
      expect(zero, hasLength(12));
      expectClears(zero, 12000000);

      final one = LoanMath.schedule(
        balanceMinor: 5000000,
        annualRatePct: 10,
        kind: RateKind.reducing,
        emiMinor: LoanMath.emiMinor(
            principalMinor: 5000000,
            annualRatePct: 10,
            kind: RateKind.reducing,
            tenureMonths: 1),
        firstDue: DateTime(2026, 12, 1),
      );
      expect(one, hasLength(1));
      expectClears(one, 5000000);

      final big = LoanMath.schedule(
        balanceMinor: 10000000000, // ₹10 crore
        annualRatePct: 8.5,
        kind: RateKind.reducing,
        emiMinor: LoanMath.emiMinor(
            principalMinor: 10000000000,
            annualRatePct: 8.5,
            kind: RateKind.reducing,
            tenureMonths: 240),
        firstDue: DateTime(2026, 1, 1),
        tenureMonths: 240,
      );
      expectClears(big, 10000000000);
      expect(big.length, inInclusiveRange(239, 241));
    });

    test('due-day clamps into short months (31st → 28th in Feb)', () {
      final rows = LoanMath.schedule(
        balanceMinor: 2000000,
        annualRatePct: 0,
        kind: RateKind.reducing,
        emiMinor: 500000,
        firstDue: DateTime(2027, 1, 31),
        dueDay: 31,
      );
      expect(rows[1].due, DateTime(2027, 2, 28));
      // Month-end anchor recovers to the 31st in March.
      expect(rows[2].due, DateTime(2027, 3, 31));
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

  group('effective flat rate', () {
    test('flat 13.5% over 24 months is a higher reducing rate', () {
      final eff = LoanMath.effectiveAnnualRatePct(
        principalMinor: 20000000,
        annualRatePct: 13.5,
        kind: RateKind.flat,
        tenureMonths: 24,
      );
      // ~24-25% reducing is equivalent to 13.5% flat over two years.
      expect(eff, inInclusiveRange(23, 27));
    });

    test('reducing loans report their own rate', () {
      expect(
        LoanMath.effectiveAnnualRatePct(
          principalMinor: 20000000,
          annualRatePct: 13.5,
          kind: RateKind.reducing,
          tenureMonths: 24,
        ),
        13.5,
      );
    });
  });

  group('prepay', () {
    // ₹1L @ 12% reducing, 12 EMIs of ₹8,885.
    final base = (
      balance: 10000000,
      rate: 12.0,
      emi: 888500,
      firstDue: DateTime(2026, 12, 5),
    );

    test('reduce-tenure keeps the EMI, shortens the loan and saves interest',
        () {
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
      expect(p.mode, PrepayMode.reduceTenure);
      expect(p.newEmiMinor, base.emi);
      expect(p.monthsSaved, greaterThan(0));
      expect(p.interestSavedMinor, greaterThan(0));
      expect(p.remainingMonths, lessThan(12));
      expect(p.newOutstandingMinor,
          base.balance - firstPrincipal - 2000000);
      // Results card is derived from two full schedules: saved = before-after.
      expect(p.interestSavedMinor,
          p.interestBeforeMinor - p.interestAfterMinor);
    });

    test('reduce-EMI keeps the tenure and lowers the EMI', () {
      final p = LoanMath.prepay(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        kind: RateKind.reducing,
        emiMinor: base.emi,
        firstDue: base.firstDue,
        extraMinor: 2000000,
        mode: PrepayMode.reduceEmi,
      );
      expect(p.mode, PrepayMode.reduceEmi);
      expect(p.newEmiMinor, lessThan(base.emi));
      expect(p.remainingMonths, inInclusiveRange(10, 12));
    });

    test('charges and GST are applied to the prepaid amount', () {
      final p = LoanMath.prepay(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        kind: RateKind.reducing,
        emiMinor: base.emi,
        firstDue: base.firstDue,
        extraMinor: 2000000,
        chargesPct: 2,
        gstPct: 18,
      );
      expect(p.chargesMinor, 40000); // 2% of ₹20,000
      expect(p.gstMinor, 7200); // 18% of the charge
      expect(p.totalOutflowMinor, 2000000 + 40000 + 7200);
    });

    test('below the minimum prepayment is a no-op', () {
      final p = LoanMath.prepay(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        kind: RateKind.reducing,
        emiMinor: base.emi,
        firstDue: base.firstDue,
        extraMinor: 500000,
        minPrepayMinor: 1000000,
      );
      expect(p.monthsSaved, 0);
      expect(p.interestSavedMinor, 0);
      expect(p.newOutstandingMinor, base.balance);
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
      expect(p.remainingMonths, 1);
      expect(p.monthsSaved, 11);
      expect(p.newOutstandingMinor, 0);
      expect(p.interestSavedMinor, greaterThan(0));
    });

    test('full foreclosure payoff covers principal, interest and charges', () {
      final payoff = LoanMath.foreclosurePayoff(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        chargesPct: 2,
        gstPct: 18,
      );
      // Principal + one month's interest (₹1,000) + 2% charge + GST.
      expect(payoff, greaterThan(base.balance + 100000));
      expect(payoff, lessThan(base.balance + 400000));
      // The itemised breakdown sums to the headline (same engine).
      final b = LoanMath.foreclosureBreakdown(
        balanceMinor: base.balance,
        annualRatePct: base.rate,
        chargesPct: 2,
        gstPct: 18,
      );
      expect(b.outstandingMinor, base.balance);
      expect(b.accruedInterestMinor, 100000);
      expect(b.chargesMinor, base.balance * 2 ~/ 100);
      expect(b.gstMinor, (b.chargesMinor * 0.18).round());
      expect(b.totalMinor, payoff);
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

  group('APR / IRR / Cost Summary', () {
    test('reducing loan with no charges: APR ≈ nominal rate (with EMI rounding)', () {
      // EMI is rounded to ₹8,885 (888500 paise) vs exact ₹8,884.88
      // This makes the effective APR slightly higher than the nominal 12%
      final summary = LoanMath.costSummary(
        principalMinor: 10000000, // ₹1,00,000
        annualRatePct: 12.0,
        kind: RateKind.reducing,
        tenureMonths: 12,
        emiMinor: 888500,
        upfrontChargesMinor: 0,
        upfrontGstMinor: 0,
      );
      // With EMI rounded up, monthly IRR ~1.0002%, APR ~12.68% (0.68% higher due to rounding)
      expect(summary.aprPct, closeTo(12.68, 0.1));
      expect(summary.irrPct, closeTo(1.0002, 0.001)); // monthly IRR ~1.0002%
      expect(summary.nominalAprPct, closeTo(12.0, 0.1)); // monthly * 12
      expect(summary.totalCostOfCreditMinor, summary.totalInterestMinor);
      expect(summary.upfrontChargesMinor, 0);
      expect(summary.netDisbursedMinor, summary.principalMinor);
    });

    test('reducing loan with upfront charges: APR > nominal rate', () {
      final summary = LoanMath.costSummary(
        principalMinor: 10000000, // ₹1,00,000
        annualRatePct: 12.0,
        kind: RateKind.reducing,
        tenureMonths: 12,
        emiMinor: 888500,
        upfrontChargesMinor: 200000, // ₹2,000 processing fee
        upfrontGstMinor: 36000, // ₹360 GST (18%)
      );
      // With charges, APR should be higher than the no-charges APR (~12.68%)
      expect(summary.aprPct, greaterThan(12.68));
      // Monthly IRR should be > 1.0002%
      expect(summary.irrPct, greaterThan(1.0002));
      expect(summary.upfrontChargesMinor, 236000);
      expect(summary.netDisbursedMinor, 10000000 - 236000);
      expect(summary.totalCostOfCreditMinor, summary.upfrontChargesMinor + summary.totalInterestMinor);
    });

    test('flat loan with charges: APR computed via IRR', () {
      final emi = LoanMath.emiMinor(
        principalMinor: 20000000, // ₹2,00,000
        annualRatePct: 13.5,
        kind: RateKind.flat,
        tenureMonths: 24,
      );
      final summary = LoanMath.costSummary(
        principalMinor: 20000000,
        annualRatePct: 13.5,
        kind: RateKind.flat,
        tenureMonths: 24,
        emiMinor: emi,
        upfrontChargesMinor: 300000, // ₹3,000
        upfrontGstMinor: 54000, // ₹540 GST (18%)
      );
      // Flat 13.5% → ~24-25% effective reducing, plus charges should push APR higher
      expect(summary.aprPct, greaterThan(25.0));
      expect(summary.irrPct, greaterThan(25.0 / 12)); // monthly IRR
      expect(summary.totalInterestMinor, LoanMath.flatInterestMinor(
        principalMinor: 20000000, annualRatePct: 13.5, tenureMonths: 24));
    });

    test('zero charges: net disbursed equals principal', () {
      final summary = LoanMath.costSummary(
        principalMinor: 5000000,
        annualRatePct: 10.0,
        kind: RateKind.reducing,
        tenureMonths: 60,
        emiMinor: 1062300, // approx EMI
        upfrontChargesMinor: 0,
        upfrontGstMinor: 0,
      );
      expect(summary.netDisbursedMinor, summary.principalMinor);
      expect(summary.upfrontChargesMinor, 0);
      expect(summary.totalCostOfCreditMinor, summary.totalInterestMinor);
    });

    test('charges-only loan (0% interest): APR = charges effect', () {
      final summary = LoanMath.costSummary(
        principalMinor: 1000000, // ₹10,000
        annualRatePct: 0.0,
        kind: RateKind.reducing,
        tenureMonths: 12,
        emiMinor: 83334, // ₹10,000 / 12 ≈ 833.33
        upfrontChargesMinor: 10000, // ₹100
        upfrontGstMinor: 1800, // ₹18 GST
      );
      expect(summary.totalInterestMinor, 0);
      expect(summary.upfrontChargesMinor, 11800);
      expect(summary.totalCostOfCreditMinor, 11800);
      // With 0% interest but charges, APR should be positive
      expect(summary.aprPct, greaterThan(0));
    });

    test('PrepayPreview includes APR/IRR when applicable', () {
      final p = LoanMath.prepay(
        balanceMinor: 10000000,
        annualRatePct: 12.0,
        kind: RateKind.reducing,
        emiMinor: 888500,
        firstDue: DateTime(2026, 12, 5),
        extraMinor: 2000000,
      );
      expect(p.aprPct, isNull); // prepay preview doesn't compute APR by default
      expect(p.irrPct, isNull);
    });
  });
}
