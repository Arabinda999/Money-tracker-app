import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../domain/models/enums.dart';
import 'doc_models.dart';
import 'doc_text.dart';

/// What the review screen returns. The caller persists it only after the user
/// taps the confirm button — nothing is auto-created.
class ReviewOutcome {
  final ExtractionResult result;
  final LoanDraft? loan;
  final AssetDraft? asset;
  final bool keepCopy;

  const ReviewOutcome({
    required this.result,
    required this.keepCopy,
    this.loan,
    this.asset,
  });
}

enum _FieldKind {
  text,
  money,
  percent,
  integer,
  date,
  loanType,
  rateKind,
  assetType,
  masked,
}

class _FieldSpec {
  final String key;
  final String label;
  final _FieldKind kind;
  final String? initialText;
  final DateTime? initialDate;
  final bool required;

  const _FieldSpec({
    required this.key,
    required this.label,
    required this.kind,
    this.initialText,
    this.initialDate,
    this.required = false,
  });
}

/// Shows the extracted values with their evidence, lets the user correct
/// anything, and only then returns a confirmed draft.
class DocumentReviewScreen extends StatefulWidget {
  final ExtractionResult result;
  final bool initialKeepCopy;
  final bool keepCopyAllowed;

  const DocumentReviewScreen({
    super.key,
    required this.result,
    this.initialKeepCopy = false,
    this.keepCopyAllowed = true,
  });

  static Future<ReviewOutcome?> show(
    BuildContext context, {
    required ExtractionResult result,
    bool initialKeepCopy = false,
    bool keepCopyAllowed = true,
  }) {
    return Navigator.of(context).push<ReviewOutcome>(
      MaterialPageRoute(
        builder: (_) => DocumentReviewScreen(
          result: result,
          initialKeepCopy: initialKeepCopy,
          keepCopyAllowed: keepCopyAllowed,
        ),
      ),
    );
  }

  @override
  State<DocumentReviewScreen> createState() => _DocumentReviewScreenState();
}

class _DocumentReviewScreenState extends State<DocumentReviewScreen> {
  late final List<_FieldSpec> _specs;
  final Map<String, TextEditingController> _ctrl = {};
  final Map<String, DateTime?> _dates = {};
  final Map<String, String?> _enums = {};
  late bool _keepCopy;
  String? _error;

  bool get _isLoan => widget.result.target == DocTarget.loan;

  @override
  void initState() {
    super.initState();
    _keepCopy = widget.initialKeepCopy && widget.keepCopyAllowed;
    _specs = _isLoan ? _loanSpecs() : _assetSpecs();
    for (final spec in _specs) {
      if (spec.kind == _FieldKind.date) {
        _dates[spec.key] = spec.initialDate;
      } else if (spec.kind == _FieldKind.loanType ||
          spec.kind == _FieldKind.rateKind ||
          spec.kind == _FieldKind.assetType) {
        _enums[spec.key] = spec.initialText;
      } else {
        _ctrl[spec.key] = TextEditingController(text: spec.initialText ?? '');
      }
    }
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // specs
  // -------------------------------------------------------------------------

  List<_FieldSpec> _loanSpecs() {
    final d = widget.result.loan ?? const LoanDraft();
    return [
      _FieldSpec(
        key: DocFields.lender,
        label: 'Lender',
        kind: _FieldKind.text,
        initialText: d.lender,
        required: true,
      ),
      _FieldSpec(
        key: DocFields.loanType,
        label: 'Loan type',
        kind: _FieldKind.loanType,
        initialText: (d.type ?? LoanType.other).name,
      ),
      _FieldSpec(
        key: DocFields.principal,
        label: 'Loan amount',
        kind: _FieldKind.money,
        initialText: d.principalMinor == null
            ? null
            : formatRupees(d.principalMinor!),
        required: true,
      ),
      _FieldSpec(
        key: DocFields.annualRate,
        label: 'Interest rate (p.a.)',
        kind: _FieldKind.percent,
        initialText: d.annualRatePct?.toStringAsFixed(2),
      ),
      _FieldSpec(
        key: DocFields.rateKind,
        label: 'Rate type',
        kind: _FieldKind.rateKind,
        initialText: (d.rateKind ?? RateKind.reducing).name,
      ),
      _FieldSpec(
        key: DocFields.tenure,
        label: 'Tenure (months)',
        kind: _FieldKind.integer,
        initialText: d.tenureMonths?.toString(),
        required: true,
      ),
      _FieldSpec(
        key: DocFields.emi,
        label: 'EMI',
        kind: _FieldKind.money,
        initialText: d.emiMinor == null ? null : formatRupees(d.emiMinor!),
      ),
      _FieldSpec(
        key: DocFields.startDate,
        label: 'Sanction / start date',
        kind: _FieldKind.date,
        initialDate: d.startDate ?? DateTime.now(),
      ),
      _FieldSpec(
        key: DocFields.dueDay,
        label: 'EMI due day',
        kind: _FieldKind.integer,
        initialText: (d.dueDay ?? d.startDate?.day ?? DateTime.now().day)
            .toString(),
      ),
      _FieldSpec(
        key: DocFields.processingFee,
        label: 'Processing fee',
        kind: _FieldKind.money,
        initialText: d.processingFeeMinor == null
            ? null
            : formatRupees(d.processingFeeMinor!),
      ),
      _FieldSpec(
        key: DocFields.gst,
        label: 'GST on charges',
        kind: _FieldKind.money,
        initialText: d.gstMinor == null ? null : formatRupees(d.gstMinor!),
      ),
      _FieldSpec(
        key: DocFields.insurance,
        label: 'Insurance / credit shield',
        kind: _FieldKind.money,
        initialText: d.insuranceMinor == null
            ? null
            : formatRupees(d.insuranceMinor!),
      ),
      _FieldSpec(
        key: DocFields.foreclosure,
        label: 'Foreclosure / prepayment %',
        kind: _FieldKind.percent,
        initialText: d.foreclosurePct?.toStringAsFixed(2),
      ),
      _FieldSpec(
        key: DocFields.minPrepay,
        label: 'Minimum prepayment',
        kind: _FieldKind.money,
        initialText: d.minPrepayMinor == null
            ? null
            : formatRupees(d.minPrepayMinor!),
      ),
      _FieldSpec(
        key: DocFields.repaymentMode,
        label: 'Repayment mode',
        kind: _FieldKind.text,
        initialText: d.repaymentMode,
      ),
      _FieldSpec(
        key: DocFields.borrower,
        label: 'Borrower name',
        kind: _FieldKind.text,
        initialText: d.borrowerName,
      ),
      _FieldSpec(
        key: DocFields.accountLast4,
        label: 'Loan account (last 4 only)',
        kind: _FieldKind.masked,
        initialText: d.accountLast4,
      ),
    ];
  }

  List<_FieldSpec> _assetSpecs() {
    final d = widget.result.asset ?? const AssetDraft();
    return [
      _FieldSpec(
        key: DocFields.assetName,
        label: 'Asset name',
        kind: _FieldKind.text,
        initialText: d.name,
        required: true,
      ),
      _FieldSpec(
        key: DocFields.assetType,
        label: 'Asset type',
        kind: _FieldKind.assetType,
        initialText: (d.type ?? AssetType.fixedDeposit).name,
      ),
      _FieldSpec(
        key: DocFields.institution,
        label: 'Bank / institution',
        kind: _FieldKind.text,
        initialText: d.institution,
      ),
      _FieldSpec(
        key: DocFields.invested,
        label: 'Amount invested / deposited',
        kind: _FieldKind.money,
        initialText: d.investedMinor == null
            ? null
            : formatRupees(d.investedMinor!),
      ),
      _FieldSpec(
        key: DocFields.currentValue,
        label: 'Maturity / current value',
        kind: _FieldKind.money,
        initialText: d.currentValueMinor == null
            ? null
            : formatRupees(d.currentValueMinor!),
      ),
      _FieldSpec(
        key: DocFields.annualRate,
        label: 'Interest / return rate (p.a.)',
        kind: _FieldKind.percent,
        initialText: d.annualRatePct?.toStringAsFixed(2),
      ),
      _FieldSpec(
        key: DocFields.tenure,
        label: 'Tenure (months)',
        kind: _FieldKind.integer,
        initialText: d.tenureMonths?.toString(),
      ),
      _FieldSpec(
        key: DocFields.monthly,
        label: 'Monthly instalment / premium',
        kind: _FieldKind.money,
        initialText: d.monthlyInstallmentMinor == null
            ? null
            : formatRupees(d.monthlyInstallmentMinor!),
      ),
      _FieldSpec(
        key: DocFields.units,
        label: 'Units / quantity',
        kind: _FieldKind.percent,
        initialText: d.units?.toString(),
      ),
      _FieldSpec(
        key: DocFields.startDate,
        label: 'Start / purchase date',
        kind: _FieldKind.date,
        initialDate: d.startDate ?? DateTime.now(),
      ),
      _FieldSpec(
        key: DocFields.maturity,
        label: 'Maturity date',
        kind: _FieldKind.date,
        initialDate: d.maturityDate,
      ),
      _FieldSpec(
        key: DocFields.purity,
        label: 'Purity / hallmark',
        kind: _FieldKind.text,
        initialText: d.purity,
      ),
      _FieldSpec(
        key: DocFields.grams,
        label: 'Weight (grams)',
        kind: _FieldKind.percent,
        initialText: d.grams?.toStringAsFixed(2),
      ),
    ];
  }

  // -------------------------------------------------------------------------
  // confirm
  // -------------------------------------------------------------------------

  String _text(String key) => _ctrl[key]?.text.trim() ?? '';

  int? _money(String key) => parseIndianMoneyMinor(_text(key));

  double? _double(String key) {
    final raw = _text(key).replaceAll('%', '').trim();
    return raw.isEmpty ? null : double.tryParse(raw);
  }

  int? _int(String key) {
    final raw = _text(key).trim();
    return raw.isEmpty ? null : int.tryParse(raw);
  }

  void _confirm() {
    if (_isLoan) {
      final lender = _text(DocFields.lender);
      final principal = _money(DocFields.principal);
      final tenure = _int(DocFields.tenure);
      if (lender.isEmpty) {
        setState(() => _error = 'Enter the lender name.');
        return;
      }
      if ((principal ?? 0) <= 0) {
        setState(() => _error = 'Enter the loan amount.');
        return;
      }
      if ((tenure ?? 0) <= 0) {
        setState(() => _error = 'Enter the tenure in months.');
        return;
      }
      final original = widget.result.loan ?? const LoanDraft();
      final draft = original.copyWith(
        lender: lender,
        type: LoanType.values.firstWhere(
          (t) => t.name == _enums[DocFields.loanType],
          orElse: () => LoanType.other,
        ),
        principalMinor: principal,
        annualRatePct: _double(DocFields.annualRate) ?? 0,
        rateKind: RateKind.values.firstWhere(
          (t) => t.name == _enums[DocFields.rateKind],
          orElse: () => RateKind.reducing,
        ),
        tenureMonths: tenure,
        emiMinor: _money(DocFields.emi),
        startDate: _dates[DocFields.startDate] ?? DateTime.now(),
        dueDay: (_int(DocFields.dueDay) ?? 1).clamp(1, 31),
        processingFeeMinor: _money(DocFields.processingFee),
        gstMinor: _money(DocFields.gst),
        insuranceMinor: _money(DocFields.insurance),
        foreclosurePct: _double(DocFields.foreclosure),
        minPrepayMinor: _money(DocFields.minPrepay),
        repaymentMode: _text(DocFields.repaymentMode).isEmpty
            ? null
            : _text(DocFields.repaymentMode),
        borrowerName: _text(DocFields.borrower).isEmpty
            ? null
            : _text(DocFields.borrower),
      );
      Navigator.of(context).pop(
        ReviewOutcome(result: widget.result, loan: draft, keepCopy: _keepCopy),
      );
      return;
    }

    final name = _text(DocFields.assetName);
    final invested = _money(DocFields.invested);
    final current = _money(DocFields.currentValue);
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name for this asset.');
      return;
    }
    if ((invested ?? 0) <= 0 && (current ?? 0) <= 0) {
      setState(
        () => _error = 'Enter the amount invested or its current value.',
      );
      return;
    }
    final original = widget.result.asset ?? const AssetDraft();
    final draft = original.copyWith(
      name: name,
      type: AssetType.values.firstWhere(
        (t) => t.name == _enums[DocFields.assetType],
        orElse: () => AssetType.fixedDeposit,
      ),
      institution: _text(DocFields.institution).isEmpty
          ? null
          : _text(DocFields.institution),
      investedMinor: invested ?? 0,
      currentValueMinor: current,
      annualRatePct: _double(DocFields.annualRate) ?? 0,
      tenureMonths: _int(DocFields.tenure),
      monthlyInstallmentMinor: _money(DocFields.monthly) ?? 0,
      units: _double(DocFields.units),
      startDate: _dates[DocFields.startDate] ?? DateTime.now(),
      maturityDate: _dates[DocFields.maturity],
      purity: _text(DocFields.purity).isEmpty ? null : _text(DocFields.purity),
      grams: _double(DocFields.grams),
    );
    Navigator.of(context).pop(
      ReviewOutcome(result: widget.result, asset: draft, keepCopy: _keepCopy),
    );
  }

  // -------------------------------------------------------------------------
  // build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final result = widget.result;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review & confirm'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Cancel',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  _HeaderCard(result: result),
                  if (result.scriptUnsupported) ...[
                    const SizedBox(height: 12),
                    _Notice(
                      icon: Icons.translate_rounded,
                      title: 'Odia text is not supported on-device',
                      message:
                          'ML Kit can read English and Hindi (Devanagari) only. '
                          'Please type Odia values manually — nothing is uploaded.',
                      color: palette.warning,
                    ),
                  ],
                  if (result.warnings.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Notice(
                      icon: Icons.info_outline_rounded,
                      title: 'Please check these',
                      message: result.warnings.join('\n'),
                      color: scheme.primary,
                    ),
                  ],
                  if (result.redactions.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _Notice(
                      icon: Icons.shield_outlined,
                      title: 'Sensitive numbers were masked',
                      message:
                          '${result.redactions.toSet().join(', ')}. Only the '
                          'last four digits are kept.',
                      color: palette.success,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Text(
                    'Extracted details',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap any value to correct it. The confidence is how sure '
                    'the scanner is, not a guarantee.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final spec in _specs) _field(spec),
                  if (widget.keepCopyAllowed) ...[
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                      value: _keepCopy,
                      onChanged: (v) => setState(() => _keepCopy = v),
                      title: const Text('Keep an encrypted copy'),
                      subtitle: const Text(
                        'Off by default. When on, the original is encrypted '
                        'on this phone and included in your backup. It is '
                        'never uploaded unencrypted.',
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(
                        color: palette.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton.icon(
                  onPressed: _confirm,
                  icon: Icon(
                    _isLoan
                        ? Icons.account_balance_rounded
                        : Icons.savings_rounded,
                  ),
                  label: Text(_isLoan ? 'Create loan' : 'Add asset'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(_FieldSpec spec) {
    final scheme = Theme.of(context).colorScheme;
    final extracted = widget.result.fields[spec.key];
    final confidence = extracted?.confidence;
    final snippet = extracted?.snippet;

    Widget input;
    switch (spec.kind) {
      case _FieldKind.date:
        final date = _dates[spec.key];
        input = OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: date ?? DateTime.now(),
              firstDate: DateTime(1990),
              lastDate: DateTime(2100),
              helpText: spec.label,
            );
            if (picked != null) setState(() => _dates[spec.key] = picked);
          },
          icon: const Icon(Icons.calendar_today_rounded, size: 18),
          label: Text(
            date == null
                ? 'Choose date'
                : '${date.day.toString().padLeft(2, '0')}/'
                      '${date.month.toString().padLeft(2, '0')}/${date.year}',
          ),
        );
      case _FieldKind.loanType:
        input = DropdownButtonFormField<String>(
          initialValue: _enums[spec.key],
          decoration: const InputDecoration(isDense: true),
          items: [
            for (final t in LoanType.values)
              DropdownMenuItem(value: t.name, child: Text(_loanTypeLabel(t))),
          ],
          onChanged: (v) => setState(() => _enums[spec.key] = v),
        );
      case _FieldKind.rateKind:
        input = DropdownButtonFormField<String>(
          initialValue: _enums[spec.key],
          decoration: const InputDecoration(isDense: true),
          items: const [
            DropdownMenuItem(
              value: 'reducing',
              child: Text('Reducing balance'),
            ),
            DropdownMenuItem(value: 'flat', child: Text('Flat rate')),
          ],
          onChanged: (v) => setState(() => _enums[spec.key] = v),
        );
      case _FieldKind.assetType:
        input = DropdownButtonFormField<String>(
          initialValue: _enums[spec.key],
          decoration: const InputDecoration(isDense: true),
          items: [
            for (final t in AssetType.values)
              DropdownMenuItem(value: t.name, child: Text(_assetTypeLabel(t))),
          ],
          onChanged: (v) => setState(() => _enums[spec.key] = v),
        );
      case _FieldKind.masked:
        input = TextFormField(
          initialValue: spec.initialText == null
              ? ''
              : 'XXXX${spec.initialText}',
          readOnly: true,
          decoration: const InputDecoration(
            isDense: true,
            helperText: 'Full account numbers are never stored or uploaded.',
          ),
        );
      case _FieldKind.money:
        input = TextFormField(
          controller: _ctrl[spec.key],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(isDense: true, prefixText: '₹ '),
        );
      case _FieldKind.percent:
        input = TextFormField(
          controller: _ctrl[spec.key],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(isDense: true),
        );
      case _FieldKind.integer:
        input = TextFormField(
          controller: _ctrl[spec.key],
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(isDense: true),
        );
      case _FieldKind.text:
        input = TextFormField(
          controller: _ctrl[spec.key],
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(isDense: true),
        );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  spec.label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (confidence != null) _ConfidenceChip(confidence: confidence),
              if (snippet != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Show source text',
                  icon: const Icon(Icons.text_snippet_outlined, size: 18),
                  onPressed: () => _showSnippet(spec.label, snippet),
                ),
            ],
          ),
          const SizedBox(height: 2),
          input,
        ],
      ),
    );
  }

  void _showSnippet(String label, SourceSnippet snippet) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              'Line ${snippet.line}',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SelectableText(
                snippet.text,
                style: const TextStyle(fontFamily: 'monospace', height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _loanTypeLabel(LoanType t) => switch (t) {
    LoanType.home => 'Home loan',
    LoanType.personal => 'Personal loan',
    LoanType.vehicle => 'Vehicle loan',
    LoanType.education => 'Education loan',
    LoanType.gold => 'Gold loan',
    LoanType.friend => 'Friends & family',
    LoanType.other => 'Other',
  };

  String _assetTypeLabel(AssetType t) => switch (t) {
    AssetType.goldSilver => 'Gold / silver',
    AssetType.fixedDeposit => 'Fixed deposit',
    AssetType.recurringDeposit => 'Recurring deposit',
    AssetType.stocks => 'Stocks',
    AssetType.mutualFund => 'Mutual fund',
    AssetType.ppf => 'PPF',
    AssetType.epf => 'EPF',
    AssetType.nps => 'NPS',
    AssetType.ssy => 'Sukanya Samriddhi',
    AssetType.nsc => 'NSC',
    AssetType.kvp => 'Kisan Vikas Patra',
    AssetType.postOffice => 'Post office',
    AssetType.bonds => 'Bonds',
    AssetType.sgb => 'Sovereign Gold Bond',
    AssetType.realEstate => 'Real estate',
    AssetType.vehicle => 'Vehicle',
    AssetType.crypto => 'Crypto',
    AssetType.insurance => 'Insurance',
    AssetType.moneyLent => 'Money lent',
    AssetType.cashBank => 'Cash / bank',
    AssetType.other => 'Other',
  };
}

class _HeaderCard extends StatelessWidget {
  final ExtractionResult result;
  const _HeaderCard({required this.result});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = (result.confidence * 100).round();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.document_scanner_outlined, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.kind.label,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${result.fields.length} fields read · $percent% overall '
                  'confidence',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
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

class _Notice extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Color color;

  const _Notice({
    required this.icon,
    required this.title,
    required this.message,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.w700, color: color),
                ),
                const SizedBox(height: 3),
                Text(message, style: const TextStyle(height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfidenceChip extends StatelessWidget {
  final double confidence;
  const _ConfidenceChip({required this.confidence});

  @override
  Widget build(BuildContext context) {
    final pct = (confidence * 100).round();
    final scheme = Theme.of(context).colorScheme;
    final color = confidence >= 0.85
        ? Colors.green
        : confidence >= 0.6
        ? Colors.orange
        : scheme.error;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '$pct%',
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
