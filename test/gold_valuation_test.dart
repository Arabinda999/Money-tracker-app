import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/models/gold_holding.dart';

GoldHolding _holding({
  GoldPurity purity = GoldPurity.k24,
  double grams = 10,
  int purchasePricePerGramMinor = 600000,
  int makingChargesMinor = 0,
  bool isSold = false,
  int? soldPricePerGramMinor,
}) {
  return GoldHolding(
    id: 1,
    dateKey: '2024-01-01',
    purity: purity,
    grams: grams,
    purchasePricePerGramMinor: purchasePricePerGramMinor,
    makingChargesMinor: makingChargesMinor,
    accountId: 1,
    isSold: isSold,
    soldDateKey: isSold ? '2025-01-01' : null,
    soldPricePerGramMinor: soldPricePerGramMinor,
    createdAt: 0,
    updatedAt: 0,
  );
}

void main() {
  group('GoldHolding math', () {
    test('invested amount uses integer math and includes making charges', () {
      // 10.5 g @ ₹5,200/g = ₹54,600, plus ₹1,500 making = ₹56,100.
      final h = _holding(
        purity: GoldPurity.k22,
        grams: 10.5,
        purchasePricePerGramMinor: 520000,
        makingChargesMinor: 150000,
      );
      expect(h.gramsMilli, 10500);
      expect(h.investedMinor, 5610000);
    });

    test('purity is exposed in parts-per-thousand', () {
      expect(_holding(purity: GoldPurity.k18).purityMilli, 750);
      expect(_holding(purity: GoldPurity.k22).purityMilli, 916);
      expect(_holding(purity: GoldPurity.k24).purityMilli, 999);
      expect(_holding(purity: GoldPurity.k22).purityDecimal, 0.916);
    });
  });

  group('GoldValuation', () {
    test('values 22K gold at the purity-adjusted rate', () {
      // 10.5 g @ ₹6,500/g × 0.916 = ₹62,517.
      final h = _holding(
        purity: GoldPurity.k22,
        grams: 10.5,
        purchasePricePerGramMinor: 520000,
        makingChargesMinor: 150000,
      );
      final v = GoldValuation(
        holding: h,
        currentRatePerGramMinor: 650000,
        asOf: DateTime(2026, 1, 1),
      );

      expect(v.currentValueMinor, 6251700);
      expect(v.pnlMinor, 6251700 - 5610000);
      expect(v.pnlPct, closeTo(11.44, 0.01));
    });

    test('18K is 75% of the 24K rate', () {
      final v = GoldValuation(
        holding: _holding(purity: GoldPurity.k18, grams: 20),
        currentRatePerGramMinor: 650000,
        asOf: DateTime(2026, 1, 1),
      );
      // 20 g × ₹6,500 × 0.75 = ₹97,500.
      expect(v.currentValueMinor, 9750000);
    });

    test('sold gold reports realized P&L against the sale price', () {
      final h = _holding(
        purity: GoldPurity.k18,
        grams: 20,
        purchasePricePerGramMinor: 380000,
        makingChargesMinor: 200000,
        isSold: true,
        soldPricePerGramMinor: 450000,
      );
      final v = GoldValuation(
        holding: h,
        currentRatePerGramMinor: 650000,
        asOf: DateTime(2026, 1, 1),
      );

      // Invested ₹78,000; sold for 20 g × ₹4,500 = ₹90,000 → +₹12,000.
      expect(h.investedMinor, 7800000);
      expect(v.realizedPnlMinor, 1200000);
    });

    test('unsold gold has no realized P&L', () {
      final v = GoldValuation(
        holding: _holding(),
        currentRatePerGramMinor: 650000,
        asOf: DateTime(2026, 1, 1),
      );
      expect(v.realizedPnlMinor, 0);
    });
  });

  group('GoldPortfolioSummary', () {
    final active = _holding(
      purity: GoldPurity.k22,
      grams: 10,
      purchasePricePerGramMinor: 500000,
      makingChargesMinor: 100000,
    );
    final sold = _holding(
      purity: GoldPurity.k18,
      grams: 5,
      purchasePricePerGramMinor: 400000,
      isSold: true,
      soldPricePerGramMinor: 500000,
    );

    test('totals cover active holdings only', () {
      final summary = GoldPortfolioSummary(
        holdings: [active, sold],
        currentRatePerGramMinor: 650000,
        asOf: DateTime(2026, 1, 1),
      );

      expect(summary.valuations, hasLength(1));
      expect(summary.totalGrams, 10);
      // 10 g @ ₹5,000 = ₹50,000 + ₹1,000 making = ₹51,000.
      expect(summary.totalInvestedMinor, 5100000);
      // 10 g @ ₹6,500 × 0.916 = ₹59,540.
      expect(summary.totalCurrentValueMinor, 5954000);
      expect(summary.totalPnlMinor, 5954000 - 5100000);
    });

    test('realized P&L includes sold holdings', () {
      final summary = GoldPortfolioSummary(
        holdings: [active, sold],
        currentRatePerGramMinor: 650000,
        asOf: DateTime(2026, 1, 1),
      );
      // 5 g bought @ ₹4,000 (₹20,000) sold @ ₹5,000 (₹25,000) → +₹5,000.
      expect(summary.realizedPnlMinor, 500000);
    });

    test('gramsByPurity groups only active holdings', () {
      final second = _holding(
        purity: GoldPurity.k22,
        grams: 2.5,
        purchasePricePerGramMinor: 500000,
      );
      final summary = GoldPortfolioSummary(
        holdings: [active, second, sold],
        currentRatePerGramMinor: 650000,
        asOf: DateTime(2026, 1, 1),
      );
      expect(summary.gramsByPurity[GoldPurity.k22], 12.5);
      expect(summary.gramsByPurity.containsKey(GoldPurity.k18), isFalse);
    });
  });
}
