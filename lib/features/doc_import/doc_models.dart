import 'package:flutter/foundation.dart';

import '../../domain/models/enums.dart';

/// The kind of document the scanner believes it is looking at. Detection is
/// deliberately coarse: it decides which field set to show, never what to
/// save. The user confirms everything on the review screen.
enum DocKind {
  loanSanction,
  loanStatement,
  goldBill,
  sovereignGoldBond,
  fixedDeposit,
  recurringDeposit,
  ppf,
  mutualFund,
  equity,
  insurance,
  cardStatement,
  unknown,
}

enum DocTarget { loan, asset }

extension DocKindX on DocKind {
  DocTarget get target {
    switch (this) {
      case DocKind.loanSanction:
      case DocKind.loanStatement:
        return DocTarget.loan;
      case DocKind.unknown:
        return DocTarget.loan;
      default:
        return DocTarget.asset;
    }
  }

  String get label {
    switch (this) {
      case DocKind.loanSanction:
        return 'Loan sanction letter';
      case DocKind.loanStatement:
        return 'Loan statement';
      case DocKind.goldBill:
        return 'Gold / jewellery bill';
      case DocKind.sovereignGoldBond:
        return 'Sovereign Gold Bond';
      case DocKind.fixedDeposit:
        return 'Fixed deposit receipt';
      case DocKind.recurringDeposit:
        return 'Recurring deposit passbook';
      case DocKind.ppf:
        return 'PPF statement';
      case DocKind.mutualFund:
        return 'Mutual fund statement';
      case DocKind.equity:
        return 'Stock / demat note';
      case DocKind.insurance:
        return 'Insurance policy';
      case DocKind.cardStatement:
        return 'Credit card statement';
      case DocKind.unknown:
        return 'Document';
    }
  }
}

/// Where a value came from, so the review screen can show the exact line.
@immutable
class SourceSnippet {
  final String text;
  final int line;
  final int pageNumber;

  const SourceSnippet({
    required this.text,
    required this.line,
    this.pageNumber = 1,
  });

  @override
  String toString() => text;

  SourceSnippet copyWith({String? text, int? line, int? pageNumber}) {
    return SourceSnippet(
      text: text ?? this.text,
      line: line ?? this.line,
      pageNumber: pageNumber ?? this.pageNumber,
    );
  }
}

/// Alternative candidate value for a field found during extraction.
@immutable
class FieldCandidate {
  final String display;
  final double confidence;
  final SourceSnippet? snippet;
  final String reason;

  const FieldCandidate({
    required this.display,
    required this.confidence,
    this.snippet,
    this.reason = '',
  });
}

/// One extracted value with its confidence and provenance.
@immutable
class ExtractedValue {
  /// Human-readable form of what was read (already masked where sensitive).
  final String display;
  final double confidence;
  final SourceSnippet? snippet;

  /// True when the value was solved for (rate from EMI, tenure from dates)
  /// rather than read off the page.
  final bool derived;

  /// Alternative candidates considered during extraction.
  final List<FieldCandidate> candidates;

  const ExtractedValue({
    required this.display,
    required this.confidence,
    this.snippet,
    this.derived = false,
    this.candidates = const [],
  });

  bool get hasSource => snippet != null;

  ExtractedValue copyWith({
    String? display,
    double? confidence,
    SourceSnippet? snippet,
    bool? derived,
    List<FieldCandidate>? candidates,
  }) {
    return ExtractedValue(
      display: display ?? this.display,
      confidence: confidence ?? this.confidence,
      snippet: snippet ?? this.snippet,
      derived: derived ?? this.derived,
      candidates: candidates ?? this.candidates,
    );
  }
}

/// Field keys shared by the extractor, the review screen and the tests.
abstract final class DocFields {
  static const lender = 'lender';
  static const loanType = 'loanType';
  static const accountLast4 = 'accountLast4';
  static const principal = 'principal';
  static const outstanding = 'outstanding';
  static const annualRate = 'annualRate';
  static const rateKind = 'rateKind';
  static const tenure = 'tenure';
  static const emi = 'emi';
  static const firstEmiDate = 'firstEmiDate';
  static const startDate = 'startDate';
  static const dueDay = 'dueDay';
  static const processingFee = 'processingFee';
  static const gst = 'gst';
  static const insurance = 'insurance';
  static const foreclosure = 'foreclosure';
  static const minPrepay = 'minPrepay';
  static const repaymentMode = 'repaymentMode';
  static const borrower = 'borrower';

  static const assetName = 'assetName';
  static const assetType = 'assetType';
  static const institution = 'institution';
  static const invested = 'invested';
  static const currentValue = 'currentValue';
  static const maturity = 'maturity';
  static const monthly = 'monthly';
  static const units = 'units';
  static const purity = 'purity';
  static const grams = 'grams';
  static const notes = 'notes';
}

/// A partially-filled loan. Every field is nullable on purpose: the review
/// screen only creates the loan after the user has seen and accepted it.
@immutable
class LoanDraft {
  final String? lender;
  final LoanType? type;
  final String? accountLast4;
  final int? principalMinor;
  final int? outstandingMinor;
  final double? annualRatePct;
  final RateKind? rateKind;
  final int? tenureMonths;
  final int? emiMinor;

  /// The date printed as "First EMI Date", when the document states it. The
  /// schedule can start on this exact date instead of guessing from [startDate].
  final DateTime? firstEmiDate;
  final DateTime? startDate;
  final int? dueDay;
  final int? processingFeeMinor;
  final int? gstMinor;
  final int? insuranceMinor;
  final double? foreclosurePct;
  final int? minPrepayMinor;
  final String? repaymentMode;
  final String? borrowerName;
  final String? notes;

  const LoanDraft({
    this.lender,
    this.type,
    this.accountLast4,
    this.principalMinor,
    this.outstandingMinor,
    this.annualRatePct,
    this.rateKind,
    this.tenureMonths,
    this.emiMinor,
    this.firstEmiDate,
    this.startDate,
    this.dueDay,
    this.processingFeeMinor,
    this.gstMinor,
    this.insuranceMinor,
    this.foreclosurePct,
    this.minPrepayMinor,
    this.repaymentMode,
    this.borrowerName,
    this.notes,
  });

  bool get hasCore =>
      (principalMinor ?? 0) > 0 &&
      (tenureMonths ?? 0) > 0 &&
      (lender ?? '').isNotEmpty;

  LoanDraft copyWith({
    String? lender,
    LoanType? type,
    String? accountLast4,
    int? principalMinor,
    int? outstandingMinor,
    double? annualRatePct,
    RateKind? rateKind,
    int? tenureMonths,
    int? emiMinor,
    DateTime? firstEmiDate,
    DateTime? startDate,
    int? dueDay,
    int? processingFeeMinor,
    int? gstMinor,
    int? insuranceMinor,
    double? foreclosurePct,
    int? minPrepayMinor,
    String? repaymentMode,
    String? borrowerName,
    String? notes,
  }) {
    return LoanDraft(
      lender: lender ?? this.lender,
      type: type ?? this.type,
      accountLast4: accountLast4 ?? this.accountLast4,
      principalMinor: principalMinor ?? this.principalMinor,
      outstandingMinor: outstandingMinor ?? this.outstandingMinor,
      annualRatePct: annualRatePct ?? this.annualRatePct,
      rateKind: rateKind ?? this.rateKind,
      tenureMonths: tenureMonths ?? this.tenureMonths,
      emiMinor: emiMinor ?? this.emiMinor,
      firstEmiDate: firstEmiDate ?? this.firstEmiDate,
      startDate: startDate ?? this.startDate,
      dueDay: dueDay ?? this.dueDay,
      processingFeeMinor: processingFeeMinor ?? this.processingFeeMinor,
      gstMinor: gstMinor ?? this.gstMinor,
      insuranceMinor: insuranceMinor ?? this.insuranceMinor,
      foreclosurePct: foreclosurePct ?? this.foreclosurePct,
      minPrepayMinor: minPrepayMinor ?? this.minPrepayMinor,
      repaymentMode: repaymentMode ?? this.repaymentMode,
      borrowerName: borrowerName ?? this.borrowerName,
      notes: notes ?? this.notes,
    );
  }
}

/// A partially-filled asset. Same rule: nothing is written until confirmed.
@immutable
class AssetDraft {
  final String? name;
  final AssetType? type;
  final String? institution;
  final int? investedMinor;
  final int? currentValueMinor;
  final double? annualRatePct;
  final DepositCompounding? compounding;
  final DepositPayout? payout;
  final int? monthlyInstallmentMinor;
  final int? tenureMonths;
  final double? units;
  final DateTime? startDate;
  final DateTime? maturityDate;
  final String? notes;
  final String? purity;
  final double? grams;

  const AssetDraft({
    this.name,
    this.type,
    this.institution,
    this.investedMinor,
    this.currentValueMinor,
    this.annualRatePct,
    this.compounding,
    this.payout,
    this.monthlyInstallmentMinor,
    this.tenureMonths,
    this.units,
    this.startDate,
    this.maturityDate,
    this.notes,
    this.purity,
    this.grams,
  });

  bool get hasCore =>
      (name ?? '').isNotEmpty &&
      ((investedMinor ?? 0) > 0 || (currentValueMinor ?? 0) > 0);

  AssetDraft copyWith({
    String? name,
    AssetType? type,
    String? institution,
    int? investedMinor,
    int? currentValueMinor,
    double? annualRatePct,
    DepositCompounding? compounding,
    DepositPayout? payout,
    int? monthlyInstallmentMinor,
    int? tenureMonths,
    double? units,
    DateTime? startDate,
    DateTime? maturityDate,
    String? notes,
    String? purity,
    double? grams,
  }) {
    return AssetDraft(
      name: name ?? this.name,
      type: type ?? this.type,
      institution: institution ?? this.institution,
      investedMinor: investedMinor ?? this.investedMinor,
      currentValueMinor: currentValueMinor ?? this.currentValueMinor,
      annualRatePct: annualRatePct ?? this.annualRatePct,
      compounding: compounding ?? this.compounding,
      payout: payout ?? this.payout,
      monthlyInstallmentMinor:
          monthlyInstallmentMinor ?? this.monthlyInstallmentMinor,
      tenureMonths: tenureMonths ?? this.tenureMonths,
      units: units ?? this.units,
      startDate: startDate ?? this.startDate,
      maturityDate: maturityDate ?? this.maturityDate,
      notes: notes ?? this.notes,
      purity: purity ?? this.purity,
      grams: grams ?? this.grams,
    );
  }
}

/// The complete output of one scan. Immutable so it can cross an isolate.
@immutable
class ExtractionResult {
  final DocKind kind;
  final LoanDraft? loan;
  final AssetDraft? asset;
  final String rawText;

  /// Per-field provenance/confidence. Empty fields are absent.
  final Map<String, ExtractedValue> fields;
  final List<String> warnings;

  /// Lines that looked like PAN / Aadhaar / full card numbers and were masked
  /// before the text was stored or (optionally) sent to an LLM.
  final List<String> redactions;

  /// True when the OCR text looked like Odia, which ML Kit does not support.
  final bool scriptUnsupported;

  const ExtractionResult({
    required this.kind,
    required this.rawText,
    required this.fields,
    this.loan,
    this.asset,
    this.warnings = const [],
    this.redactions = const [],
    this.scriptUnsupported = false,
  });

  DocTarget get target => kind.target;

  double get confidence {
    if (fields.isEmpty) return 0;
    final total = fields.values.fold<double>(0, (s, f) => s + f.confidence);
    return total / fields.length;
  }

  bool get hasAnything => fields.isNotEmpty;

  ExtractionResult withWarning(String warning) => ExtractionResult(
    kind: kind,
    rawText: rawText,
    fields: fields,
    loan: loan,
    asset: asset,
    warnings: [...warnings, warning],
    redactions: redactions,
    scriptUnsupported: scriptUnsupported,
  );

  ExtractionResult copyWith({
    DocKind? kind,
    String? rawText,
    Map<String, ExtractedValue>? fields,
    LoanDraft? loan,
    AssetDraft? asset,
    List<String>? warnings,
    List<String>? redactions,
    bool? scriptUnsupported,
  }) {
    return ExtractionResult(
      kind: kind ?? this.kind,
      rawText: rawText ?? this.rawText,
      fields: fields ?? this.fields,
      loan: loan ?? this.loan,
      asset: asset ?? this.asset,
      warnings: warnings ?? this.warnings,
      redactions: redactions ?? this.redactions,
      scriptUnsupported: scriptUnsupported ?? this.scriptUnsupported,
    );
  }
}
