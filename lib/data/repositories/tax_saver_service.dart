import '../db/app_database.dart';
import 'transaction_repository.dart';
import '../../domain/models/enums.dart';

/// A statutory income-tax deduction section tracked by the Tax saver dashboard.
///
/// Only the three most common India-first sections are modelled:
/// * **80C** — investments & savings (PPF, ELSS, LIC, EPF, tuition, home-loan
///   principal, …), capped at ₹1,50,000.
/// * **80D** — health insurance premiums, capped at ₹25,000 (self/family,
///   non-senior base limit).
/// * **24(b)** — home-loan interest, capped at ₹2,00,000 (self-occupied).
enum TaxSection { sec80c, sec80d, sec24b }

extension TaxSectionX on TaxSection {
  /// Short statutory label, e.g. `80C`, `80D`, `24(b)`.
  String get label => switch (this) {
        TaxSection.sec80c => '80C',
        TaxSection.sec80d => '80D',
        TaxSection.sec24b => '24(b)',
      };

  /// Human title for the section card.
  String get title => switch (this) {
        TaxSection.sec80c => 'Investments & savings',
        TaxSection.sec80d => 'Health insurance',
        TaxSection.sec24b => 'Home-loan interest',
      };

  /// Statutory cap in paise.
  int get limitMinor => switch (this) {
        TaxSection.sec80c => 150000 * 100,
        TaxSection.sec80d => 25000 * 100,
        TaxSection.sec24b => 200000 * 100,
      };
}

/// One rolled-up line inside a section (e.g. "LIC — ₹12,000 × 2 txns").
class TaxContribution {
  final String label;
  final int amountMinor;
  final int count;

  const TaxContribution({
    required this.label,
    required this.amountMinor,
    required this.count,
  });
}

/// A section's totals after classifying the financial year's transactions.
class TaxSectionResult {
  final TaxSection section;
  final int contributedMinor;
  final List<TaxContribution> contributions;

  const TaxSectionResult({
    required this.section,
    required this.contributedMinor,
    required this.contributions,
  });

  int get limitMinor => section.limitMinor;

  /// Amount that actually counts toward the deduction (capped at the limit).
  int get claimedMinor =>
      contributedMinor > limitMinor ? limitMinor : contributedMinor;

  /// Head-room left under the cap.
  int get remainingMinor {
    final left = limitMinor - contributedMinor;
    return left < 0 ? 0 : left;
  }

  /// 0.0 – 1.0+ (deliberately >1 when over the cap so the UI can flag it).
  double get utilization => limitMinor == 0 ? 0 : contributedMinor / limitMinor;

  bool get isOverLimit => contributedMinor > limitMinor;
}

/// Complete Tax saver snapshot for one financial year.
class TaxSaverSummary {
  /// Financial year starting April 1 of this calendar year.
  final int fyStartYear;
  final List<TaxSectionResult> sections;

  const TaxSaverSummary({
    required this.fyStartYear,
    required this.sections,
  });

  /// Sum of the *capped* claims across all sections — the useful deductible
  /// total (not the raw outlay).
  int get totalClaimedMinor =>
      sections.fold(0, (sum, s) => sum + s.claimedMinor);

  /// The maximum possible deduction if every section were fully used.
  int get totalLimitMinor => sections.fold(0, (sum, s) => sum + s.limitMinor);

  /// Raw spend/investment matched across all sections (may exceed the caps).
  int get totalContributedMinor =>
      sections.fold(0, (sum, s) => sum + s.contributedMinor);

  bool get hasAnyContribution => totalContributedMinor > 0;

  /// `2026-27` style label.
  String get fyLabel {
    final end = (fyStartYear + 1) % 100;
    return '$fyStartYear-${end.toString().padLeft(2, '0')}';
  }

  TaxSectionResult section(TaxSection s) =>
      sections.firstWhere((r) => r.section == s);
}

/// Pure-Dart tax rollup over existing transactions. No new tables, no network.
///
/// Classification is keyword based, over the transaction's category name,
/// merchant and note (all lowercased). It is intentionally conservative and
/// only ever *suggests* — the screen carries a "verify with your CA" note.
class TaxSaverService {
  final TransactionRepository _txRepo;

  TaxSaverService(this._txRepo);

  // ---- Financial-year helpers (April 1 → March 31) ----

  /// Financial year starting year for [now]. Jan–Mar still belongs to the
  /// previous year's FY (e.g. Feb 2026 → FY 2025-26).
  static int currentFyStartYear(DateTime now) =>
      now.month >= 4 ? now.year : now.year - 1;

  static String fyStartKey(int fyStartYear) => '$fyStartYear-04-01';

  /// Exclusive upper bound — the next financial year's April 1.
  static String fyEndKey(int fyStartYear) => '${fyStartYear + 1}-04-01';

  static String fyLabel(int fyStartYear) {
    final end = (fyStartYear + 1) % 100;
    return '$fyStartYear-${end.toString().padLeft(2, '0')}';
  }

  /// Analyse the given financial year straight from the database.
  Future<TaxSaverSummary> compute({required int fyStartYear}) async {
    final rows = await _txRepo.inRange(
      fyStartKey(fyStartYear),
      fyEndKey(fyStartYear),
    );
    return summarize(rows, fyStartYear: fyStartYear);
  }

  /// Pure classification over an already-fetched transaction list. Kept
  /// separate so it is trivially unit-testable without a database.
  TaxSaverSummary summarize(
    List<TxWithRefs> rows, {
    required int fyStartYear,
  }) {
    final bySection = <TaxSection, Map<String, _Bucket>>{
      for (final s in TaxSection.values) s: <String, _Bucket>{},
    };

    for (final ref in rows) {
      final tx = ref.tx;
      if (tx.deletedAt != null) continue;
      if (tx.kind != TxKind.expense) continue;

      final section = classify(tx, ref.category);
      if (section == null) continue;

      final label = _contributionLabel(tx, ref.category);
      final bucket =
          bySection[section]!.putIfAbsent(label, () => _Bucket(label));
      bucket.add(tx.amountMinor);
    }

    final sections = [
      for (final s in TaxSection.values)
        TaxSectionResult(
          section: s,
          contributedMinor: bySection[s]!.values.fold(0, (a, b) => a + b.total),
          contributions: bySection[s]!
              .values
              .map((b) => TaxContribution(
                    label: b.label,
                    amountMinor: b.total,
                    count: b.count,
                  ))
              .toList()
            ..sort((a, b) => b.amountMinor.compareTo(a.amountMinor)),
        ),
    ];

    return TaxSaverSummary(fyStartYear: fyStartYear, sections: sections);
  }

  /// Decide which (if any) section a single expense belongs to.
  ///
  /// 24(b) and 80D are checked before 80C because their phrases are more
  /// specific; a plain "home loan" without "interest" is treated as principal
  /// repayment, which is an 80C item.
  static TaxSection? classify(Transaction tx, Category? category) {
    final haystack = [
      category?.name ?? '',
      tx.merchant ?? '',
      tx.note ?? '',
    ].join(' ').toLowerCase();
    if (haystack.trim().isEmpty) return null;

    // 24(b): home / housing / mortgage loan *interest*.
    final mentionsHomeLoan = _any(haystack, _homeLoanWords);
    if (mentionsHomeLoan && haystack.contains('interest')) {
      return TaxSection.sec24b;
    }

    // 80D: health insurance premiums.
    if (_any(haystack, _healthWords)) return TaxSection.sec80d;

    // 80C: everything else in the savings basket, including home-loan
    // principal repayment.
    if (_any(haystack, _savings80cWords)) return TaxSection.sec80c;

    return null;
  }

  static String _contributionLabel(Transaction tx, Category? category) {
    final merchant = tx.merchant?.trim();
    if (merchant != null && merchant.isNotEmpty) return merchant;
    final cat = category?.name.trim();
    if (cat != null && cat.isNotEmpty) return cat;
    final note = tx.note?.trim();
    if (note != null && note.isNotEmpty) return note;
    return 'Other';
  }

  static bool _any(String haystack, List<String> needles) =>
      needles.any(haystack.contains);

  static const _homeLoanWords = [
    'home loan',
    'housing loan',
    'home-loan',
    'housing-loan',
    'mortgage',
    'home emi',
  ];

  static const _healthWords = [
    'health insurance',
    'medical insurance',
    'mediclaim',
    'health policy',
    'health premium',
    'star health',
    'niva bupa',
    'hdfc ergo',
    'icici lombard',
    'care health',
    'max bupa',
  ];

  static const _savings80cWords = [
    'ppf',
    'public provident',
    'elss',
    'lic',
    'life insurance',
    'nsc',
    'national savings',
    'sukanya',
    'tuition',
    'school fee',
    'college fee',
    'epf',
    'vpf',
    'provident fund',
    'tax saver',
    'tax-saver',
    'ulip',
    '5 year fd',
    '5-year fd',
    'fixed deposit',
    'mutual fund',
    'principal repayment',
    'home loan principal',
    'housing loan principal',
  ];
}

class _Bucket {
  final String label;
  int total = 0;
  int count = 0;

  _Bucket(this.label);

  void add(int amountMinor) {
    total += amountMinor;
    count++;
  }
}
