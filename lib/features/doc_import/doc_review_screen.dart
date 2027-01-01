import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import 'doc_models.dart';
import 'doc_text.dart';

/// Outcome of the document review screen.
class ReviewOutcome {
  final ExtractionResult result;
  final LoanDraft? loan;
  final AssetDraft? asset;
  final bool keepCopy;

  /// True when the user asked to finish the draft in the full loan form.
  final bool editInForm;

  /// Derived fields the user explicitly confirmed on this screen.
  final Set<String> verifiedDerived;

  const ReviewOutcome({
    required this.result,
    this.loan,
    this.asset,
    this.keepCopy = false,
    this.editInForm = false,
    this.verifiedDerived = const {},
  });
}

/// Confidence tier for grouping fields in the review screen.
enum ConfidenceTier {
  high, // >= 0.85 - "Looks good"
  medium, // 0.60 - 0.85 - "Please verify"
  low, // < 0.60 - "Needs your check"
}

extension ConfidenceTierX on ConfidenceTier {
  String get label {
    switch (this) {
      case ConfidenceTier.high:
        return 'Looks good';
      case ConfidenceTier.medium:
        return 'Please verify';
      case ConfidenceTier.low:
        return 'Needs your check';
    }
  }
}

/// Convenience: map a confidence score to a tier.
ConfidenceTier tierForConfidence(double confidence) {
  if (confidence >= 0.85) return ConfidenceTier.high;
  if (confidence >= 0.60) return ConfidenceTier.medium;
  return ConfidenceTier.low;
}

/// The value type of a reviewable field. It drives the editor's parser and the
/// live "will save" preview.
enum _FieldKind { text, money, percent, months, day, date, loanType, rateKind }

class _FieldSpec {
  final String key;
  final String label;
  final _FieldKind kind;
  final bool required;
  final String hint;

  const _FieldSpec(
    this.key,
    this.label, {
    this.kind = _FieldKind.text,
    this.required = false,
    this.hint = '',
  });
}

const _loanSpecs = <_FieldSpec>[
  _FieldSpec(DocFields.lender, 'Lender', required: true, hint: 'e.g. HDFC'),
  _FieldSpec(DocFields.loanType, 'Loan type', kind: _FieldKind.loanType),
  _FieldSpec(DocFields.accountLast4, 'Account (last 4)', hint: 'Last 4 digits'),
  _FieldSpec(
    DocFields.principal,
    'Loan amount',
    kind: _FieldKind.money,
    required: true,
  ),
  _FieldSpec(DocFields.outstanding, 'Outstanding', kind: _FieldKind.money),
  _FieldSpec(
    DocFields.annualRate,
    'Annual rate',
    kind: _FieldKind.percent,
    required: true,
  ),
  _FieldSpec(DocFields.rateKind, 'Rate kind', kind: _FieldKind.rateKind),
  _FieldSpec(
    DocFields.tenure,
    'Tenure (months)',
    kind: _FieldKind.months,
    required: true,
  ),
  _FieldSpec(DocFields.emi, 'EMI', kind: _FieldKind.money, required: true),
  _FieldSpec(DocFields.firstEmiDate, 'First EMI date', kind: _FieldKind.date),
  _FieldSpec(DocFields.startDate, 'Start date', kind: _FieldKind.date),
  _FieldSpec(DocFields.dueDay, 'Due day', kind: _FieldKind.day),
  _FieldSpec(DocFields.processingFee, 'Processing fee', kind: _FieldKind.money),
  _FieldSpec(DocFields.gst, 'GST', kind: _FieldKind.money),
  _FieldSpec(DocFields.insurance, 'Insurance', kind: _FieldKind.money),
  _FieldSpec(DocFields.foreclosure, 'Foreclosure %', kind: _FieldKind.percent),
  _FieldSpec(DocFields.minPrepay, 'Min prepayment', kind: _FieldKind.money),
  _FieldSpec(DocFields.repaymentMode, 'Repayment mode'),
  _FieldSpec(DocFields.borrower, 'Borrower'),
];

const _assetSpecs = <_FieldSpec>[
  _FieldSpec(DocFields.assetName, 'Asset name', required: true),
  _FieldSpec(DocFields.assetType, 'Asset type'),
  _FieldSpec(DocFields.institution, 'Institution'),
  _FieldSpec(
    DocFields.invested,
    'Invested amount',
    kind: _FieldKind.money,
    required: true,
  ),
  _FieldSpec(DocFields.currentValue, 'Current value', kind: _FieldKind.money),
  _FieldSpec(DocFields.annualRate, 'Annual rate', kind: _FieldKind.percent),
  _FieldSpec(DocFields.startDate, 'Start date', kind: _FieldKind.date),
  _FieldSpec(DocFields.maturity, 'Maturity', kind: _FieldKind.date),
  _FieldSpec(DocFields.monthly, 'Monthly installment', kind: _FieldKind.money),
  _FieldSpec(DocFields.tenure, 'Tenure (months)', kind: _FieldKind.months),
  _FieldSpec(DocFields.units, 'Units'),
  _FieldSpec(DocFields.purity, 'Purity'),
  _FieldSpec(DocFields.grams, 'Grams'),
  _FieldSpec(DocFields.notes, 'Notes'),
];

class DocumentReviewScreen extends ConsumerStatefulWidget {
  final ExtractionResult result;
  final bool keepCopyAllowed;

  const DocumentReviewScreen({
    super.key,
    required this.result,
    this.keepCopyAllowed = true,
  });

  static Future<ReviewOutcome?> show(
    BuildContext context, {
    required ExtractionResult result,
    bool keepCopyAllowed = true,
  }) {
    return showModalBottomSheet<ReviewOutcome>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => DocumentReviewScreen(
        result: result,
        keepCopyAllowed: keepCopyAllowed,
      ),
    );
  }

  @override
  ConsumerState<DocumentReviewScreen> createState() =>
      _DocumentReviewScreenState();
}

class _DocumentReviewScreenState extends ConsumerState<DocumentReviewScreen> {
  late final List<_FieldSpec> _specs;
  late Map<String, ExtractedValue> _fieldValues;
  late Map<String, List<FieldCandidate>> _fieldCandidates;
  final Map<String, GlobalKey> _fieldKeys = {};
  final Set<String> _verifiedDerived = {};
  late bool _keepCopy;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _specs = widget.result.target == DocTarget.loan ? _loanSpecs : _assetSpecs;
    _fieldValues = Map<String, ExtractedValue>.from(widget.result.fields);
    _fieldCandidates = {};
    _keepCopy = widget.keepCopyAllowed;

    for (final spec in _specs) {
      _fieldKeys[spec.key] = GlobalKey();
      final value = _fieldValues[spec.key];
      final candidates = <FieldCandidate>[
        if (value != null) ...value.candidates,
      ];
      if (value != null && !candidates.any((c) => c.display == value.display)) {
        candidates.insert(
          0,
          FieldCandidate(
            display: value.display,
            confidence: value.confidence,
            snippet: value.snippet,
            reason: value.derived
                ? 'Derived from other fields'
                : 'Extracted from document',
          ),
        );
      }
      _fieldCandidates[spec.key] = candidates;
    }
  }

  bool get _isLoan => widget.result.target == DocTarget.loan;

  ConfidenceTier _tierFor(_FieldSpec spec) {
    final value = _fieldValues[spec.key];
    if (value == null) return ConfidenceTier.low;
    if (value.derived && !_verifiedDerived.contains(spec.key)) {
      return ConfidenceTier.low;
    }
    return tierForConfidence(value.confidence);
  }

  bool _needsCheck(_FieldSpec spec) => _tierFor(spec) != ConfidenceTier.high;

  int get _foundCount =>
      _specs.where((s) => _fieldValues[s.key] != null).length;

  /// Fields that were read but are not confidently right (including derived
  /// values the user has not confirmed). Missing fields are counted by
  /// [_foundCount], not here, so the summary reads "Found 7 of 9 · 2 need
  /// your check" instead of double-counting everything absent.
  int get _needsCheckCount =>
      _specs.where((s) => _fieldValues[s.key] != null && _needsCheck(s)).length;

  List<_FieldSpec> get _missingRequired =>
      _specs.where((s) => s.required && _fieldValues[s.key] == null).toList();

  String get _summary {
    final found = 'Found $_foundCount of ${_specs.length} fields';
    if (_needsCheckCount == 0) return found;
    final noun = _needsCheckCount == 1 ? 'needs' : 'need';
    return '$found - $_needsCheckCount $noun your check';
  }

  String _displayValue(_FieldSpec spec, ExtractedValue value) {
    switch (spec.kind) {
      case _FieldKind.loanType:
        return _loanTypeLabel(value.display);
      case _FieldKind.rateKind:
        return _rateKindLabel(value.display);
      default:
        return value.display;
    }
  }

  String _loanTypeLabel(String raw) {
    final lower = raw.toLowerCase();
    for (final type in LoanType.values) {
      if (lower == type.name.toLowerCase()) {
        return switch (type) {
          LoanType.home => 'Home loan',
          LoanType.personal => 'Personal loan',
          LoanType.vehicle => 'Vehicle loan',
          LoanType.education => 'Education loan',
          LoanType.gold => 'Gold loan',
          LoanType.friend => 'Friend / family',
          LoanType.other => 'Other',
        };
      }
    }
    return raw;
  }

  String _rateKindLabel(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('flat')) return 'Flat';
    if (lower.contains('reducing') || lower.contains('diminishing')) {
      return 'Reducing';
    }
    return raw;
  }

  Future<void> _requestClose() async {
    if (!_dirty) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard scan?'),
        content: const Text(
          'The fields you changed on this screen will be lost. The document '
          'itself has not been saved as a loan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep reviewing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard scan'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _editField(_FieldSpec spec) async {
    final current = _fieldValues[spec.key];
    final result = await showModalBottomSheet<_EditResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      builder: (_) => _FieldEditorSheet(
        spec: spec,
        value: current,
        candidates: _fieldCandidates[spec.key] ?? const [],
        tier: _tierFor(spec),
        isLoan: _isLoan,
      ),
    );
    if (result == null || !mounted) return;
    setState(() {
      if (result.remove) {
        _fieldValues.remove(spec.key);
      } else if (result.value != null) {
        _fieldValues[spec.key] = result.value!;
      }
      _verifiedDerived.remove(spec.key);
      _dirty = true;
      _error = null;
    });
  }

  void _verifyDerived(_FieldSpec spec) {
    setState(() {
      _verifiedDerived.add(spec.key);
      _dirty = true;
    });
  }

  Future<void> _scrollTo(String key) async {
    final ctx = _fieldKeys[key]?.currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      alignment: 0.15,
    );
  }

  Future<bool> _checkDerived() async {
    final pending = _specs
        .where(
          (s) =>
              _fieldValues[s.key]?.derived == true &&
              !_verifiedDerived.contains(s.key),
        )
        .toList();
    if (pending.isEmpty) return true;

    final names = pending.map((s) => s.label).join(', ');
    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Check the derived values'),
        content: Text(
          '$names ${pending.length == 1 ? 'was' : 'were'} calculated from the '
          'other fields, not read off the page. Please compare '
          '${pending.length == 1 ? 'it' : 'them'} with the document before '
          'creating the loan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Review'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('They look right'),
          ),
        ],
      ),
    );
    if (proceed != true) {
      if (pending.isNotEmpty) await _scrollTo(pending.first.key);
      return false;
    }
    setState(() {
      _verifiedDerived.addAll(pending.map((s) => s.key));
      _dirty = true;
    });
    return true;
  }

  Future<void> _create({required bool editInForm}) async {
    if (!editInForm) {
      final missing = _missingRequired;
      if (missing.isNotEmpty) {
        final first = missing.first;
        setState(() {
          _error = 'Add ${first.label.toLowerCase()} to create the loan.';
        });
        await _scrollTo(first.key);
        return;
      }
      if (!await _checkDerived()) return;
    }

    final loan = _isLoan ? _buildLoanDraft() : null;
    final asset = _isLoan ? null : _buildAssetDraft();

    final learningStore = ref.read(docLearningStoreProvider);
    for (final entry in _fieldValues.entries) {
      final original = widget.result.fields[entry.key];
      if (original == null || original.display != entry.value.display) {
        await learningStore.record(
          widget.result.kind,
          entry.key,
          entry.value.display,
        );
      }
    }

    if (!mounted) return;
    Navigator.of(context).pop(
      ReviewOutcome(
        result: widget.result.copyWith(fields: _fieldValues),
        loan: loan,
        asset: asset,
        keepCopy: _keepCopy && widget.keepCopyAllowed,
        editInForm: editInForm,
        verifiedDerived: Set.unmodifiable(_verifiedDerived),
      ),
    );
  }

  LoanDraft _buildLoanDraft() {
    int? parseMinor(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return parseIndianMoneyMinor(v);
    }

    double? parseRate(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return parsePercent(v);
    }

    int? parseInt(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return int.tryParse(v.replaceAll(RegExp(r'[^0-9]'), ''));
    }

    DateTime? parseDate(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return firstDateIn(v);
    }

    return LoanDraft(
      lender: _fieldValues[DocFields.lender]?.display,
      type: _parseLoanType(_fieldValues[DocFields.loanType]?.display),
      accountLast4: _fieldValues[DocFields.accountLast4]?.display,
      principalMinor: parseMinor(DocFields.principal),
      outstandingMinor: parseMinor(DocFields.outstanding),
      annualRatePct: parseRate(DocFields.annualRate),
      rateKind: _parseRateKind(_fieldValues[DocFields.rateKind]?.display),
      tenureMonths: parseInt(DocFields.tenure),
      emiMinor: parseMinor(DocFields.emi),
      firstEmiDate: parseDate(DocFields.firstEmiDate),
      startDate: parseDate(DocFields.startDate),
      dueDay: parseInt(DocFields.dueDay),
      processingFeeMinor: parseMinor(DocFields.processingFee),
      gstMinor: parseMinor(DocFields.gst),
      insuranceMinor: parseMinor(DocFields.insurance),
      foreclosurePct: parseRate(DocFields.foreclosure),
      minPrepayMinor: parseMinor(DocFields.minPrepay),
      repaymentMode: _fieldValues[DocFields.repaymentMode]?.display,
      borrowerName: _fieldValues[DocFields.borrower]?.display,
      notes: _fieldValues[DocFields.notes]?.display,
    );
  }

  AssetDraft _buildAssetDraft() {
    int? parseMinor(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return parseIndianMoneyMinor(v);
    }

    double? parseRate(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return parsePercent(v);
    }

    int? parseInt(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return int.tryParse(v.replaceAll(RegExp(r'[^0-9]'), ''));
    }

    double? parseDouble(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return double.tryParse(v.replaceAll(RegExp(r'[^0-9.]'), ''));
    }

    DateTime? parseDate(String key) {
      final v = _fieldValues[key]?.display;
      if (v == null) return null;
      return firstDateIn(v);
    }

    return AssetDraft(
      name: _fieldValues[DocFields.assetName]?.display,
      type: _parseAssetType(_fieldValues[DocFields.assetType]?.display),
      institution: _fieldValues[DocFields.institution]?.display,
      investedMinor: parseMinor(DocFields.invested),
      currentValueMinor: parseMinor(DocFields.currentValue),
      annualRatePct: parseRate(DocFields.annualRate),
      compounding: null,
      payout: null,
      monthlyInstallmentMinor: parseMinor(DocFields.monthly),
      tenureMonths: parseInt(DocFields.tenure),
      units: parseDouble(DocFields.units),
      startDate: parseDate(DocFields.startDate),
      maturityDate: parseDate(DocFields.maturity),
      notes: _fieldValues[DocFields.notes]?.display,
      purity: _fieldValues[DocFields.purity]?.display,
      grams: parseDouble(DocFields.grams),
    );
  }

  LoanType? _parseLoanType(String? display) {
    if (display == null) return null;
    final lower = display.toLowerCase();
    if (lower.contains('home') || lower.contains('housing')) {
      return LoanType.home;
    }
    if (lower.contains('personal')) return LoanType.personal;
    if (lower.contains('vehicle') ||
        lower.contains('car') ||
        lower.contains('bike')) {
      return LoanType.vehicle;
    }
    if (lower.contains('education') || lower.contains('student')) {
      return LoanType.education;
    }
    if (lower.contains('gold')) return LoanType.gold;
    if (lower.contains('friend')) return LoanType.friend;
    return LoanType.other;
  }

  RateKind? _parseRateKind(String? display) {
    if (display == null) return null;
    final lower = display.toLowerCase();
    if (lower.contains('flat')) return RateKind.flat;
    if (lower.contains('reducing') || lower.contains('diminishing')) {
      return RateKind.reducing;
    }
    return null;
  }

  AssetType _parseAssetType(String? display) {
    if (display == null) return AssetType.other;
    final lower = display.toLowerCase();
    if (lower.contains('fd') ||
        lower.contains('fixed deposit') ||
        lower.contains('term deposit')) {
      return AssetType.fixedDeposit;
    }
    if (lower.contains('rd') || lower.contains('recurring deposit')) {
      return AssetType.recurringDeposit;
    }
    if (lower.contains('ppf') || lower.contains('public provident')) {
      return AssetType.ppf;
    }
    if (lower.contains('mutual fund') ||
        lower.contains('mf') ||
        lower.contains('sip')) {
      return AssetType.mutualFund;
    }
    if (lower.contains('stock') ||
        lower.contains('demat') ||
        lower.contains('share')) {
      return AssetType.stocks;
    }
    if (lower.contains('gold') ||
        lower.contains('jewell') ||
        lower.contains('silver')) {
      return AssetType.goldSilver;
    }
    if (lower.contains('sgb') || lower.contains('sovereign gold')) {
      return AssetType.sgb;
    }
    if (lower.contains('insurance') ||
        lower.contains('policy') ||
        lower.contains('lic')) {
      return AssetType.insurance;
    }
    return AssetType.other;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    final needsCheck = _specs
        .where((s) => _tierFor(s) != ConfidenceTier.high)
        .toList();
    final looksGood = _specs
        .where((s) => _tierFor(s) == ConfidenceTier.high)
        .toList();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _requestClose();
      },
      child: Column(
        children: [
          _Header(
            title: _isLoan ? 'Review loan fields' : 'Review asset fields',
            summary: _summary,
            onClose: _requestClose,
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_error != null) ...[
                    _ErrorBanner(message: _error!),
                    const SizedBox(height: 12),
                  ],
                  if (widget.result.warnings.isNotEmpty) ...[
                    _WarningsCard(warnings: widget.result.warnings),
                    const SizedBox(height: 12),
                  ],
                  if (_isLoan && widget.keepCopyAllowed) ...[
                    _KeepCopyCard(
                      value: _keepCopy,
                      onChanged: (v) => setState(() {
                        _keepCopy = v;
                        _dirty = true;
                      }),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (needsCheck.isNotEmpty) ...[
                    _SectionHeader(
                      title: 'Needs your check',
                      count: needsCheck.length,
                      color: palette.warning,
                      icon: Icons.error_outline_rounded,
                    ),
                    const SizedBox(height: 8),
                    for (final spec in needsCheck)
                      _FieldTile(
                        key: _fieldKeys[spec.key],
                        spec: spec,
                        value: _fieldValues[spec.key],
                        displayValue: _fieldValues[spec.key] == null
                            ? null
                            : _displayValue(spec, _fieldValues[spec.key]!),
                        tier: _tierFor(spec),
                        verified: _verifiedDerived.contains(spec.key),
                        onTap: () => _editField(spec),
                        onVerify: () => _verifyDerived(spec),
                      ),
                    const SizedBox(height: 8),
                  ],
                  if (looksGood.isNotEmpty) ...[
                    _SectionHeader(
                      title: 'Looks good',
                      count: looksGood.length,
                      color: palette.success,
                      icon: Icons.check_circle_outline_rounded,
                    ),
                    const SizedBox(height: 8),
                    for (final spec in looksGood)
                      _FieldTile(
                        key: _fieldKeys[spec.key],
                        spec: spec,
                        value: _fieldValues[spec.key],
                        displayValue: _fieldValues[spec.key] == null
                            ? null
                            : _displayValue(spec, _fieldValues[spec.key]!),
                        tier: _tierFor(spec),
                        verified: _verifiedDerived.contains(spec.key),
                        onTap: () => _editField(spec),
                        onVerify: () => _verifyDerived(spec),
                      ),
                  ],
                ],
              ),
            ),
          ),
          _BottomBar(
            error: _error,
            createLabel: _isLoan ? 'Create loan' : 'Create asset',
            onCreate: () => _create(editInForm: false),
            onEditInForm: _isLoan ? () => _create(editInForm: true) : null,
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String title;
  final String summary;
  final VoidCallback onClose;

  const _Header({
    required this.title,
    required this.summary,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconButton(
            tooltip: 'Close review',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  summary,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.danger.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.danger.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, color: palette.danger, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: scheme.onSurface,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WarningsCard extends StatelessWidget {
  final List<String> warnings;

  const _WarningsCard({required this.warnings});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.warning.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: palette.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Warnings',
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final warning in warnings)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                warning,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onSurface,
                  height: 1.35,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _KeepCopyCard extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _KeepCopyCard({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Icon(Icons.lock_outline_rounded, color: scheme.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keep encrypted copy',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  'Stores the PDF or photos in an encrypted file on this phone '
                  '(AES-256-GCM). It is never uploaded and is deleted if you '
                  'remove the loan.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final int count;
  final Color color;
  final IconData icon;

  const _SectionHeader({
    required this.title,
    required this.count,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '$count',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _FieldTile extends StatelessWidget {
  final _FieldSpec spec;
  final ExtractedValue? value;
  final String? displayValue;
  final ConfidenceTier tier;
  final bool verified;
  final VoidCallback onTap;
  final VoidCallback onVerify;

  const _FieldTile({
    super.key,
    required this.spec,
    required this.value,
    required this.displayValue,
    required this.tier,
    required this.verified,
    required this.onTap,
    required this.onVerify,
  });

  Color _tierColor(BuildContext context) {
    final palette = AppPalette.of(context);
    if (value == null) return palette.danger;
    if (value!.derived && !verified) return palette.warning;
    switch (tier) {
      case ConfidenceTier.high:
        return palette.success;
      case ConfidenceTier.medium:
        return palette.warning;
      case ConfidenceTier.low:
        return palette.danger;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = _tierColor(context);
    final missing = value == null;
    final derived = value?.derived == true;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: color.withValues(alpha: 0.45),
                width: spec.required ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            spec.label,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (spec.required)
                            _Chip(
                              label: 'Required',
                              color: scheme.onSurfaceVariant,
                            ),
                          if (derived)
                            _Chip(
                              label: verified ? 'derived · checked' : 'derived',
                              color: AppPalette.of(context).warning,
                            ),
                        ],
                      ),
                    ),
                    if (value != null)
                      Text(
                        '${(value!.confidence * 100).round()}%',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    const SizedBox(width: 4),
                    Icon(
                      missing
                          ? Icons.add_circle_outline_rounded
                          : Icons.edit_outlined,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  missing ? 'Not found' : displayValue!,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontFamily: missing ? null : 'monospace',
                    fontWeight: FontWeight.w600,
                    color: missing ? scheme.onSurfaceVariant : scheme.onSurface,
                    fontStyle: missing ? FontStyle.italic : FontStyle.normal,
                  ),
                ),
                if (missing) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Tap Add to enter ${spec.label.toLowerCase()} yourself.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (derived && !verified) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Calculated from the other fields — please verify.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppPalette.of(context).warning,
                        ),
                      ),
                      TextButton(
                        onPressed: onVerify,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(48, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        child: const Text('Verify'),
                      ),
                    ],
                  ),
                ],
                if (value?.hasSource == true) ...[
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.notes_rounded,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          '${value!.snippet!.text} (p${value!.snippet!.pageNumber})',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;

  const _Chip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final String? error;
  final String createLabel;
  final VoidCallback onCreate;
  final VoidCallback? onEditInForm;

  const _BottomBar({
    required this.error,
    required this.createLabel,
    required this.onCreate,
    required this.onEditInForm,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(
        color: scheme.surface,
        elevation: 8,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: scheme.outlineVariant)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(14);
                final stacked = scale > 20 || constraints.maxWidth < 360;
                final primary = FilledButton(
                  key: const Key('review-create'),
                  onPressed: onCreate,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(createLabel),
                  ),
                );
                final secondary = onEditInForm == null
                    ? null
                    : OutlinedButton(
                        key: const Key('review-edit-in-form'),
                        onPressed: onEditInForm,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Edit in form'),
                        ),
                      );

                if (secondary == null) return primary;
                if (stacked) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [primary, const SizedBox(height: 8), secondary],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: secondary),
                    const SizedBox(width: 12),
                    Expanded(flex: 2, child: primary),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _EditResult {
  final ExtractedValue? value;
  final bool remove;

  const _EditResult({this.value, this.remove = false});
}

class _FieldEditorSheet extends StatefulWidget {
  final _FieldSpec spec;
  final ExtractedValue? value;
  final List<FieldCandidate> candidates;
  final ConfidenceTier tier;
  final bool isLoan;

  const _FieldEditorSheet({
    required this.spec,
    required this.value,
    required this.candidates,
    required this.tier,
    required this.isLoan,
  });

  @override
  State<_FieldEditorSheet> createState() => _FieldEditorSheetState();
}

class _FieldEditorSheetState extends State<_FieldEditorSheet> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value?.display ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  _FieldKind get _kind => widget.spec.kind;

  String? get _livePreview {
    final text = _controller.text.trim();
    if (text.isEmpty) return null;
    switch (_kind) {
      case _FieldKind.money:
        final minor = parseIndianMoneyMinor(text);
        return minor == null ? null : 'Will save ${formatRupeeText(minor)}';
      case _FieldKind.percent:
        final pct = parsePercent(text);
        if (pct == null) return null;
        final shown = pct % 1 == 0 ? pct.toInt() : pct;
        return 'Will save $shown% per year';
      case _FieldKind.months:
        final months = parseTenureMonths(text);
        return months == null ? null : 'Will save $months months';
      case _FieldKind.day:
        final day = int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), ''));
        if (day == null || day < 1 || day > 31) return null;
        return 'Due on day $day of every month';
      case _FieldKind.date:
        final date = firstDateIn(text);
        if (date == null) return null;
        return 'Will save ${date.day.toString().padLeft(2, '0')}/'
            '${date.month.toString().padLeft(2, '0')}/${date.year}';
      case _FieldKind.loanType:
      case _FieldKind.rateKind:
      case _FieldKind.text:
        return 'Will save “$text”';
    }
  }

  bool _isValid(String text) {
    if (text.isEmpty) return false;
    switch (_kind) {
      case _FieldKind.money:
        return parseIndianMoneyMinor(text) != null;
      case _FieldKind.percent:
        return parsePercent(text) != null;
      case _FieldKind.months:
        return parseTenureMonths(text) != null;
      case _FieldKind.day:
        final day = int.tryParse(text.replaceAll(RegExp(r'[^0-9]'), ''));
        return day != null && day >= 1 && day <= 31;
      case _FieldKind.date:
        return firstDateIn(text) != null;
      case _FieldKind.loanType:
      case _FieldKind.rateKind:
      case _FieldKind.text:
        return true;
    }
  }

  void _apply() {
    final text = _controller.text.trim();
    if (!_isValid(text)) {
      setState(
        () => _error =
            'That does not look like a valid ${widget.spec.label.toLowerCase()}.',
      );
      return;
    }

    String display = text;
    switch (_kind) {
      case _FieldKind.money:
        display = '${formatRupeeText(parseIndianMoneyMinor(text)!)}';
      case _FieldKind.percent:
        final pct = parsePercent(text)!;
        display = '${pct % 1 == 0 ? pct.toInt() : pct}%';
      case _FieldKind.months:
        display = '${parseTenureMonths(text)!}';
      case _FieldKind.day:
        display = '${int.parse(text.replaceAll(RegExp(r'[^0-9]'), ''))}';
      case _FieldKind.date:
        final date = firstDateIn(text)!;
        display =
            '${date.day.toString().padLeft(2, '0')}/'
            '${date.month.toString().padLeft(2, '0')}/${date.year}';
      case _FieldKind.loanType:
      case _FieldKind.rateKind:
      case _FieldKind.text:
        break;
    }

    Navigator.of(context).pop(
      _EditResult(
        value: ExtractedValue(
          display: display,
          confidence: 0.99,
          snippet: widget.value?.snippet,
          derived: false,
          candidates: [
            ...widget.candidates,
            FieldCandidate(
              display: display,
              confidence: 0.99,
              reason: 'Typed by you',
            ),
          ],
        ),
      ),
    );
  }

  void _useCandidate(FieldCandidate candidate) {
    _controller.text = candidate.display;
    setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.spec.label,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close editor',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (widget.value?.hasSource == true) ...[
                Text(
                  'Source (page ${widget.value!.snippet!.pageNumber})',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.4,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Text(
                    widget.value!.snippet!.text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      height: 1.3,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (widget.candidates.length > 1) ...[
                Text(
                  'Other readings',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                for (final candidate in widget.candidates)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: InkWell(
                      onTap: () => _useCandidate(candidate),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    candidate.display,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  if (candidate.reason.isNotEmpty)
                                    Text(
                                      candidate.reason,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                            Text(
                              '${(candidate.confidence * 100).round()}%',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
              ],
              if (_kind == _FieldKind.loanType)
                DropdownButtonFormField<String>(
                  initialValue: _loanTypeValue(),
                  decoration: const InputDecoration(
                    labelText: 'Loan type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'home', child: Text('Home loan')),
                    DropdownMenuItem(
                      value: 'personal',
                      child: Text('Personal loan'),
                    ),
                    DropdownMenuItem(
                      value: 'vehicle',
                      child: Text('Vehicle loan'),
                    ),
                    DropdownMenuItem(
                      value: 'education',
                      child: Text('Education loan'),
                    ),
                    DropdownMenuItem(value: 'gold', child: Text('Gold loan')),
                    DropdownMenuItem(
                      value: 'friend',
                      child: Text('Friend / family'),
                    ),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _controller.text = value);
                    }
                  },
                )
              else if (_kind == _FieldKind.rateKind)
                DropdownButtonFormField<String>(
                  initialValue: _rateKindValue(),
                  decoration: const InputDecoration(
                    labelText: 'Rate kind',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'reducing',
                      child: Text('Reducing'),
                    ),
                    DropdownMenuItem(value: 'flat', child: Text('Flat')),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _controller.text = value);
                    }
                  },
                )
              else
                TextField(
                  controller: _controller,
                  autofocus: true,
                  keyboardType: switch (_kind) {
                    _FieldKind.money ||
                    _FieldKind.percent ||
                    _FieldKind.months ||
                    _FieldKind.day => const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    _FieldKind.date => TextInputType.datetime,
                    _ => TextInputType.text,
                  },
                  decoration: InputDecoration(
                    labelText: widget.spec.label,
                    hintText: widget.spec.hint.isEmpty
                        ? null
                        : widget.spec.hint,
                    border: const OutlineInputBorder(),
                    suffixIcon: _controller.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear',
                            onPressed: () => setState(_controller.clear),
                            icon: const Icon(Icons.clear_rounded),
                          ),
                  ),
                  onChanged: (_) => setState(() => _error = null),
                  onSubmitted: (_) => _apply(),
                ),
              const SizedBox(height: 8),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(
                    color: palette.danger,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                Text(
                  _livePreview ??
                      'Type a value or pick one of the readings above.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.value != null)
                    TextButton(
                      onPressed: () => Navigator.of(
                        context,
                      ).pop(const _EditResult(remove: true)),
                      style: TextButton.styleFrom(
                        foregroundColor: palette.danger,
                        minimumSize: const Size(48, 48),
                      ),
                      child: const Text('Remove'),
                    ),
                  FilledButton(
                    key: const Key('field-editor-save'),
                    onPressed: _apply,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(120, 48),
                    ),
                    child: const Text('Use this value'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _loanTypeValue() {
    final raw = _controller.text.toLowerCase();
    for (final type in LoanType.values) {
      if (raw.contains(type.name)) return type.name;
    }
    return null;
  }

  String? _rateKindValue() {
    final raw = _controller.text.toLowerCase();
    if (raw.contains('flat')) return 'flat';
    if (raw.contains('reducing') || raw.contains('diminishing')) {
      return 'reducing';
    }
    return null;
  }
}
