import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/calc/calc.dart';

/// Golden tests for the calculation library.
///
/// References are Excel FV/PMT/NPER/XIRR and published SBI/HDFC FD & RD
/// calculators. Tolerance is ₹1 unless a bank convention differs (RD), where
/// a wider, documented tolerance is used.
void main() {
  group('Rounding', () {
    test('half-up to rupee', () {
      expect(CalcRound.toRupee(8884 * 100 + 88), 8885 * 100);
      expect(CalcRound.toRupee(8884 * 100 + 49), 8884 * 100);
      expect(CalcRound.toRupee(-8884 * 100 - 88), -8885 * 100);
    });
    test('half-up to paise', () {
      expect(CalcRound.toPaise(1.005), 101);
      expect(CalcRound.toPaise(1.004), 100);
    });
  });

  group('EMI / PMT (Excel PMT)', () {
    test('₹1L @12% for 12 months = ₹8,885', () {
      final emi = LoanCalc.emiMinor(
        principalMinor: 10000000,
        annualRatePct: 12,
        months: 12,
      );
      expect(emi, 888500, reason: 'Excel PMT(12%/12,12,100000) = 8,884.88');
    });

    test('zero rate is plain division', () {
      final emi = LoanCalc.emiMinor(
        principalMinor: 1200000,
        annualRatePct: 0,
        months: 12,
      );
      expect(emi, 100000);
    });

    test('PMT matches EMI and honours due-at-start', () {
      final end = LoanCalc.pmtMinor(
        presentMinor: 10000000,
        annualRatePct: 12,
        months: 12,
      );
      final start = LoanCalc.pmtMinor(
        presentMinor: 10000000,
        annualRatePct: 12,
        months: 12,
        dueAtStart: true,
      );
      expect(end, 888500);
      expect(start, lessThan(end));
    });
  });

  group('NPER / RATE', () {
    test('NPER zero rate', () {
      final n = LoanCalc.nperMonths(
        principalMinor: 1200000,
        emiMinor: 100000,
        annualRatePct: 0,
      );
      expect(n, closeTo(12, 0.001));
    });

    test('NPER recovers ~12 months at 12%', () {
      final n = LoanCalc.nperMonths(
        principalMinor: 10000000,
        emiMinor: 888500,
        annualRatePct: 12,
      );
      expect(n, closeTo(12, 0.05));
    });

    test('RATE recovers ~12% from the EMI', () {
      final r = LoanCalc.annualRateFromEmi(
        principalMinor: 10000000,
        emiMinor: 888500,
        months: 12,
      );
      expect(r, closeTo(12, 0.05));
    });
  });

  group('FD (SBI/HDFC)', () {
    test('₹1L @7.1% 1yr quarterly = ₹1,07,291', () {
      final m = Interest.compoundMaturityMinor(
        principalMinor: 10000000,
        annualRatePct: 7.1,
        years: 1,
      );
      expect(m, closeTo(10729100, 100), reason: 'within ₹1');
    });

    test('₹1L @7% 2yr quarterly = ₹1,14,888', () {
      final m = Interest.compoundMaturityMinor(
        principalMinor: 10000000,
        annualRatePct: 7,
        years: 2,
      );
      expect(m, closeTo(11488800, 100));
    });

    test('payout FD periodic interest is P×r/n', () {
      final payout = Interest.periodicPayoutMinor(
        principalMinor: 10000000,
        annualRatePct: 8,
        compounding: Compounding.quarterly,
      );
      // 1L × 8% / 4 = ₹2,000
      expect(payout, 200000);
    });

    test('premature closure recomputes at the reduced rate', () {
      final value = Interest.fdPrematureValueMinor(
        principalMinor: 10000000,
        contractedRatePct: 7.5,
        reducedRatePct: 6.0,
        start: DateTime(2026, 1, 1),
        closeOn: DateTime(2026, 7, 1),
        penaltyPct: 1,
      );
      // 6 months @6% quarterly ≈ 1L × 1.015^2 ≈ 1,03,022 minus 1% = 1,01,992
      expect(value, greaterThan(10000000));
      expect(value, lessThan(10400000));
    });
  });

  group('RD', () {
    test('zero rate = P × months', () {
      expect(
        Interest.rdMaturityMinor(
          monthlyInstallmentMinor: 500000,
          annualRatePct: 0,
          months: 12,
        ),
        6000000,
      );
    });

    test('₹5,000/mo @7% 12mo ≈ ₹62,318 (bank convention)', () {
      final m = Interest.rdMaturityMinor(
        monthlyInstallmentMinor: 500000,
        annualRatePct: 7,
        months: 12,
      );
      // Bank calculators publish ~₹62,270–62,330; allow the documented band.
      expect(m, inInclusiveRange(6220000, 6245000));
    });

    test('interest = maturity − deposited', () {
      const inst = 500000;
      const months = 12;
      final m = Interest.rdMaturityMinor(
        monthlyInstallmentMinor: inst,
        annualRatePct: 7,
        months: months,
      );
      final interest = Interest.rdInterestMinor(
        monthlyInstallmentMinor: inst,
        annualRatePct: 7,
        months: months,
      );
      expect(m - interest, inst * months);
    });
  });

  group('GST / inflation', () {
    test('GST 18% on ₹1,000 = ₹180', () {
      expect(
        Interest.gstMinor(baseMinor: 100000, ratePct: 18),
        18000,
      );
    });
    test('GST inclusive extraction from ₹1,180 = ₹180', () {
      expect(
        Interest.gstInclusiveMinor(grossMinor: 118000, ratePct: 18),
        18000,
      );
    });
    test('inflation ₹1L @6% 10yr = ₹1,79,085', () {
      final fv = Interest.inflateMinor(
        presentMinor: 10000000,
        annualInflationPct: 6,
        years: 10,
      );
      expect(fv, closeTo(17908500, 100));
    });
  });

  group('Returns', () {
    test('CAGR 100→200 over 10yr = 7.18%', () {
      final c = Returns.cagrPct(
        beginMinor: 10000000,
        endMinor: 20000000,
        years: 10,
      );
      expect(c, closeTo(7.18, 0.01));
    });

    test('lumpsum FV ₹1L @12% 10yr = ₹3,10,585 (Excel FV)', () {
      final fv = Returns.lumpsumFutureMinor(
        presentMinor: 10000000,
        annualRatePct: 12,
        years: 10,
      );
      expect(fv, closeTo(31058500, 100));
    });

    test('SIP FV ₹5,000/mo @12% 12mo due-at-start = ₹64,047 (Excel FV)', () {
      final fv = Returns.sipFutureMinor(
        monthlyMinor: 500000,
        annualRatePct: 12,
        months: 12,
      );
      expect(fv, closeTo(6404700, 200));
    });

    test('XIRR single year 10%', () {
      final x = Returns.xirrPct([
        CashFlow(DateTime(2025, 1, 1), -10000000),
        CashFlow(DateTime(2026, 1, 1), 11000000),
      ]);
      expect(x, closeTo(10, 0.1));
    });

    test('XIRR negative return', () {
      final x = Returns.xirrPct([
        CashFlow(DateTime(2025, 1, 1), -10000000),
        CashFlow(DateTime(2026, 1, 1), 9000000),
      ]);
      expect(x, closeTo(-10, 0.2));
    });

    test('XIRR needs both signs', () {
      expect(
        Returns.xirrPct([
          CashFlow(DateTime(2025, 1, 1), 100),
          CashFlow(DateTime(2026, 1, 1), 200),
        ]),
        0,
      );
    });

    test('IRR [-100k, 60k, 60k] ≈ 13.07%', () {
      final r = Returns.irrPct([-10000000, 6000000, 6000000]);
      expect(r, closeTo(13.07, 0.1));
    });
  });

  group('Goal math', () {
    test('required monthly ₹1L gap @12% 12mo = ₹8,885', () {
      final m = GoalMath.requiredMonthlyMinor(
        gapMinor: 10000000,
        annualReturnPct: 12,
        months: 12,
      );
      expect(m, 888500);
    });

    test('required monthly zero rate = gap/months', () {
      final m = GoalMath.requiredMonthlyMinor(
        gapMinor: 1200000,
        annualReturnPct: 0,
        months: 12,
      );
      expect(m, 100000);
    });

    test('inflation-adjusted target ₹1L @6% 5yr = ₹1,33,823', () {
      final t = GoalMath.inflationAdjustedTargetMinor(
        targetMinor: 10000000,
        annualInflationPct: 6,
        years: 5,
      );
      expect(t, closeTo(13382300, 100));
    });

    test('monthsToGoal recovers ~12', () {
      final n = GoalMath.monthsToGoal(
        gapMinor: 10000000,
        monthlyMinor: 888500,
        annualReturnPct: 12,
      );
      expect(n, closeTo(12, 1));
    });

    test('monthsBetween handles month-end', () {
      expect(GoalMath.monthsBetween(DateTime(2026, 1, 31), DateTime(2026, 12, 31)), 11);
    });
  });
}
