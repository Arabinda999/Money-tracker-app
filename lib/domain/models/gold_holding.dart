/// Domain model for Gold Holding with valuation math.
library;

import '../../core/formatting/money.dart';
import 'enums.dart';

/// Represents a gold holding (jewellery, coin, bar).
class GoldHolding {
  const GoldHolding({
    required this.id,
    required this.dateKey,
    required this.purity,
    required this.grams,
    required this.purchasePricePerGramMinor,
    required this.makingChargesMinor,
    required this.accountId,
    this.vendor,
    this.notes,
    this.isSold = false,
    this.soldDateKey,
    this.soldPricePerGramMinor,
    this.isDemo = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String dateKey; // purchase date (yyyy-MM-dd)
  final GoldPurity purity;
  final double grams;
  final int purchasePricePerGramMinor; // paise per gram at purchase
  final int makingChargesMinor; // total making/wastage charges paid
  final int accountId; // source account
  final String? vendor;
  final String? notes;
  final bool isSold;
  final String? soldDateKey;
  final int? soldPricePerGramMinor;
  final bool isDemo;
  final int createdAt;
  final int updatedAt;

  /// Total invested amount (purchase + making charges).
  ///
  /// Uses integer math on [gramsMilli] so repeated per-item rounding cannot
  /// drift portfolio totals by a few paise.
  int get investedMinor =>
      (purchasePricePerGramMinor * gramsMilli + 500) ~/ 1000 +
      makingChargesMinor;

  /// Grams * 1000 for deterministic integer math.
  int get gramsMilli => (grams * 1000).round();

  /// Purity in parts-per-thousand (750, 916, 999) for integer math.
  int get purityMilli {
    switch (purity) {
      case GoldPurity.k18:
        return 750;
      case GoldPurity.k22:
        return 916;
      case GoldPurity.k24:
        return 999;
    }
  }

  /// Purity as decimal (0.75, 0.916, 0.999) — for display/tests only.
  double get purityDecimal => purityMilli / 1000;

  /// Purity display string
  String get purityLabel {
    switch (purity) {
      case GoldPurity.k18:
        return '18K';
      case GoldPurity.k22:
        return '22K';
      case GoldPurity.k24:
        return '24K';
    }
  }

  /// Create a copy with updated fields
  GoldHolding copyWith({
    int? id,
    String? dateKey,
    GoldPurity? purity,
    double? grams,
    int? purchasePricePerGramMinor,
    int? makingChargesMinor,
    int? accountId,
    String? vendor,
    String? notes,
    bool? isSold,
    String? soldDateKey,
    int? soldPricePerGramMinor,
    bool? isDemo,
    int? createdAt,
    int? updatedAt,
  }) {
    return GoldHolding(
      id: id ?? this.id,
      dateKey: dateKey ?? this.dateKey,
      purity: purity ?? this.purity,
      grams: grams ?? this.grams,
      purchasePricePerGramMinor:
          purchasePricePerGramMinor ?? this.purchasePricePerGramMinor,
      makingChargesMinor: makingChargesMinor ?? this.makingChargesMinor,
      accountId: accountId ?? this.accountId,
      vendor: vendor ?? this.vendor,
      notes: notes ?? this.notes,
      isSold: isSold ?? this.isSold,
      soldDateKey: soldDateKey ?? this.soldDateKey,
      soldPricePerGramMinor:
          soldPricePerGramMinor ?? this.soldPricePerGramMinor,
      isDemo: isDemo ?? this.isDemo,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  String toString() {
    return 'GoldHolding(id: $id, $purityLabel ${grams}g, '
        'invested: ${Money.inr(investedMinor)})';
  }
}

/// Gold valuation result
class GoldValuation {
  const GoldValuation({
    required this.holding,
    required this.currentRatePerGramMinor, // current market rate per gram (24K equivalent)
    required this.asOf,
  });

  final GoldHolding holding;
  final int currentRatePerGramMinor; // 24K rate in paise/gram
  final DateTime asOf;

  /// Current value based on the purity-adjusted rate.
  ///
  /// Integer math on [GoldHolding.gramsMilli] and
  /// [GoldHolding.purityMilli]: rate × purity × grams, rounded once.
  int get currentValueMinor =>
      (currentRatePerGramMinor * holding.purityMilli * holding.gramsMilli +
          500000) ~/
      1000000;

  /// Absolute P&L
  int get pnlMinor => currentValueMinor - holding.investedMinor;

  /// P&L percentage
  double get pnlPct {
    if (holding.investedMinor == 0) return 0;
    return (pnlMinor / holding.investedMinor) * 100;
  }

  /// Realized P&L if sold
  int get realizedPnlMinor {
    if (!holding.isSold || holding.soldPricePerGramMinor == null) return 0;
    final soldValue =
        (holding.soldPricePerGramMinor! * holding.gramsMilli + 500) ~/ 1000;
    return soldValue - holding.investedMinor;
  }
}

/// Portfolio-level gold summary
class GoldPortfolioSummary {
  const GoldPortfolioSummary({
    required this.holdings,
    required this.currentRatePerGramMinor,
    required this.asOf,
  });

  final List<GoldHolding> holdings;
  final int currentRatePerGramMinor;
  final DateTime asOf;

  List<GoldValuation> get valuations => holdings
      .where((h) => !h.isSold)
      .map(
        (h) => GoldValuation(
          holding: h,
          currentRatePerGramMinor: currentRatePerGramMinor,
          asOf: asOf,
        ),
      )
      .toList();

  double get totalGrams =>
      holdings.where((h) => !h.isSold).fold(0, (sum, h) => sum + h.grams);

  int get totalInvestedMinor => holdings
      .where((h) => !h.isSold)
      .fold(0, (sum, h) => sum + h.investedMinor);

  int get totalCurrentValueMinor =>
      valuations.fold(0, (sum, v) => sum + v.currentValueMinor);

  int get totalPnlMinor => totalCurrentValueMinor - totalInvestedMinor;

  double get totalPnlPct {
    if (totalInvestedMinor == 0) return 0;
    return (totalPnlMinor / totalInvestedMinor) * 100;
  }

  int get realizedPnlMinor => holdings
      .where((h) => h.isSold)
      .fold(
        0,
        (sum, h) =>
            sum +
            (GoldValuation(
              holding: h,
              currentRatePerGramMinor: 0,
              asOf: asOf,
            ).realizedPnlMinor),
      );

  Map<GoldPurity, double> get gramsByPurity {
    final map = <GoldPurity, double>{};
    for (final h in holdings.where((h) => !h.isSold)) {
      map[h.purity] = (map[h.purity] ?? 0) + h.grams;
    }
    return map;
  }
}
