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

  const ReviewOutcome({
    required this.result,
    this.loan,
    this.asset,
    this.keepCopy = false,
  });
}

/// Confidence tier for grouping fields in the review screen.
enum ConfidenceTier {
  high,    // >= 0.85 - "Looks good"
  medium,  // 0.60 - 0.85 - "Please verify"
  low,     // < 0.60 - "Needs your check"
}

extension ConfidenceTierX on ConfidenceTier {
  Color get color {
    switch (this) {
      case ConfidenceTier.high:
        return AppColors.success;
      case ConfidenceTier.medium:
        return Color(0xFF8A5A00);
      case ConfidenceTier.low:
        return AppColors.danger;
    }
  }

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

/// A field entry shown on the review screen, with all its candidates.
class _ReviewField {
  final String key;
  final String label;
  final ExtractedValue value;
  final ConfidenceTier tier;
  final List<FieldCandidate> allCandidates;
  final bool isRequired;

  const _ReviewField({
    required this.key,
    required this.label,
    required this.value,
    required this.tier,
    required this.allCandidates,
    this.isRequired = false,
  });

  String get displayValue => value.display;
  double get confidence => value.confidence;
  bool get hasSource => value.hasSource;
  String get snippetText => value.snippet?.text ?? '';
  int get snippetPage => value.snippet?.pageNumber ?? 1;
}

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
      showDragHandle: true,
      backgroundColor: AppPalette.of(context).success,
      builder: (_) => DocumentReviewScreen(
        result: result,
        keepCopyAllowed: keepCopyAllowed,
      ),
    );
  }

  @override
  ConsumerState<DocumentReviewScreen> createState() => _DocumentReviewScreenState();
}

class _DocumentReviewScreenState extends ConsumerState<DocumentReviewScreen> {
  late Map<String, ExtractedValue> _fieldValues;
  late Map<String, List<FieldCandidate>> _fieldCandidates;
  late Map<String, String> _editedValues; // key -> user edited display
  bool _keepCopy = true;

  @override
  void initState() {
    super.initState();
    _fieldValues = Map<String, ExtractedValue>.from(widget.result.fields);
    _fieldCandidates = {};
    _editedValues = {};

    // Build candidates map from extractor + learned preferences
    for (final entry in _fieldValues.entries) {
      final key = entry.key;
      final value = entry.value;
      final candidates = <FieldCandidate>[];

      // Add extractor candidates
      candidates.addAll(value.candidates);

      // Add current value as a candidate if not already present
      if (!candidates.any((c) => c.display == value.display)) {
        candidates.insert(
          0,
          FieldCandidate(
            display: value.display,
            confidence: value.confidence,
            snippet: value.snippet,
            reason: value.derived ? 'Derived from other fields' : 'Extracted from document',
          ),
        );
      }

      _fieldCandidates[key] = candidates;
    }
  }

  ConfidenceTier _tierForKey(String key) {
    final value = _fieldValues[key];
    if (value == null) return ConfidenceTier.low;
    return tierForConfidence(value.confidence);
  }

  List<_ReviewField> _fieldsForTier(ConfidenceTier tier) {
    final fields = <_ReviewField>[];
    for (final entry in _fieldValues.entries) {
      final key = entry.key;
      final value = entry.value;
      if (_tierForKey(key) != tier) continue;

      final candidates = _fieldCandidates[key] ?? [];
      final learned = ref.read(docLearningStoreProvider).learnedFor(widget.result.kind, key);
      final allCandidates = <FieldCandidate>[...candidates];

      // Add learned values as candidates with high confidence
      for (final learnedValue in learned) {
        if (!allCandidates.any((c) => c.display == learnedValue)) {
          allCandidates.add(FieldCandidate(
            display: learnedValue,
            confidence: 0.95,
            reason: 'Learned from your previous corrections',
          ));
        }
      }

      fields.add(_ReviewField(
        key: key,
        label: _labelForKey(key),
        value: value,
        tier: tier,
        allCandidates: allCandidates,
        isRequired: _isRequired(key),
      ));
    }
    // Sort: required first, then by confidence descending
    fields.sort((a, b) {
      if (a.isRequired != b.isRequired) return a.isRequired ? -1 : 1;
      return b.confidence.compareTo(a.confidence);
    });
    return fields;
  }

  bool _isRequired(String key) {
    const coreLoan = {
      DocFields.lender,
      DocFields.principal,
      DocFields.annualRate,
      DocFields.tenure,
      DocFields.emi,
    };
    const coreAsset = {
      DocFields.assetName,
      DocFields.assetType,
      DocFields.invested,
    };
    return coreLoan.contains(key) || coreAsset.contains(key);
  }

  String _labelForKey(String key) {
    const labels = {
      DocFields.lender: 'Lender',
      DocFields.loanType: 'Loan type',
      DocFields.accountLast4: 'Account (last 4)',
      DocFields.principal: 'Principal',
      DocFields.outstanding: 'Outstanding',
      DocFields.annualRate: 'Annual rate',
      DocFields.rateKind: 'Rate kind',
      DocFields.tenure: 'Tenure (months)',
      DocFields.emi: 'EMI',
      DocFields.startDate: 'Start date',
      DocFields.dueDay: 'Due day',
      DocFields.processingFee: 'Processing fee',
      DocFields.gst: 'GST',
      DocFields.insurance: 'Insurance',
      DocFields.foreclosure: 'Foreclosure %',
      DocFields.minPrepay: 'Min prepayment',
      DocFields.repaymentMode: 'Repayment mode',
      DocFields.borrower: 'Borrower',
      DocFields.assetName: 'Asset name',
      DocFields.assetType: 'Asset type',
      DocFields.institution: 'Institution',
      DocFields.invested: 'Invested amount',
      DocFields.currentValue: 'Current value',
      DocFields.maturity: 'Maturity',
      DocFields.monthly: 'Monthly installment',
      DocFields.units: 'Units',
      DocFields.purity: 'Purity',
      DocFields.grams: 'Grams',
      DocFields.notes: 'Notes',
    };
    return labels[key] ?? key;
  }

  void _onFieldTap(_ReviewField field) {
    _showFieldBottomSheet(field);
  }

  void _showFieldBottomSheet(_ReviewField field) {
    final TextEditingController controller = TextEditingController(
      text: _editedValues[field.key] ?? field.displayValue,
    );

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppPalette.of(context).success,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(ctx).viewInsets.bottom,
          left: 16,
          right: 16,
          top: 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    field.label,
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: field.tier.color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: field.tier.color),
                  ),
                  child: Text(
                    field.tier.label,
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: field.tier.color,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (field.hasSource) ...[
              Text(
                'Source (page ${field.snippetPage}):',
                style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                      color: AppPalette.of(context).success,
                    ),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppPalette.of(context).success),
                ),
                child: Text(
                  field.snippetText,
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                        fontFamily: 'monospace',
                      ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            Text(
              'Candidates:',
              style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            ...field.allCandidates.map((candidate) => _CandidateTile(
                  candidate: candidate,
                  isSelected: (_editedValues[field.key] ?? field.displayValue) == candidate.display,
                  onTap: () {
                    _editedValues[field.key] = candidate.display;
                    _fieldValues[field.key] = field.value.copyWith(
                      display: candidate.display,
                      confidence: candidate.confidence,
                      snippet: candidate.snippet ?? field.value.snippet,
                    );
                    setState(() {});
                    Navigator.of(ctx).pop();
                  },
                )),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                labelText: 'Or type a custom value',
                border: const OutlineInputBorder(),
                filled: true,
                fillColor: Theme.of(ctx).colorScheme.surface,
              ),
              onSubmitted: (value) {
                if (value.trim().isNotEmpty) {
                  _editedValues[field.key] = value.trim();
                  _fieldValues[field.key] = field.value.copyWith(
                    display: value.trim(),
                    confidence: 0.9, // User-entered = high confidence
                  );
                  setState(() {});
                  Navigator.of(ctx).pop();
                }
              },
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Future<void> _onConfirm() async {
    // Build LoanDraft or AssetDraft from final field values
    LoanDraft? loan;
    AssetDraft? asset;

    if (widget.result.target == DocTarget.loan) {
      loan = _buildLoanDraft();
    } else {
      asset = _buildAssetDraft();
    }

    // Record learning for all edited fields
    final learningStore = ref.read(docLearningStoreProvider);
    for (final entry in _editedValues.entries) {
      await learningStore.record(widget.result.kind, entry.key, entry.value);
    }

    // Return outcome
    if (mounted) {
      Navigator.of(context).pop(ReviewOutcome(
        result: widget.result.copyWith(fields: _fieldValues),
        loan: loan,
        asset: asset,
        keepCopy: _keepCopy && widget.keepCopyAllowed,
      ));
    }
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
      return parseIndianDate(v);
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
      return parseIndianDate(v);
    }

    return AssetDraft(
      name: _fieldValues[DocFields.assetName]?.display,
      type: _parseAssetType(_fieldValues[DocFields.assetType]?.display),
      institution: _fieldValues[DocFields.institution]?.display,
      investedMinor: parseMinor(DocFields.invested),
      currentValueMinor: parseMinor(DocFields.currentValue),
      annualRatePct: parseRate(DocFields.annualRate),
      compounding: null, // Not extracted from docs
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
    if (lower.contains('home')) return LoanType.home;
    if (lower.contains('personal')) return LoanType.personal;
    if (lower.contains('vehicle') || lower.contains('car') || lower.contains('bike')) {
      return LoanType.vehicle;
    }
    if (lower.contains('education') || lower.contains('student')) return LoanType.education;
    if (lower.contains('gold')) return LoanType.gold;
    if (lower.contains('friend')) return LoanType.friend;
    return LoanType.other;
  }

  RateKind? _parseRateKind(String? display) {
    if (display == null) return null;
    final lower = display.toLowerCase();
    if (lower.contains('flat')) return RateKind.flat;
    if (lower.contains('reducing') || lower.contains('diminishing')) return RateKind.reducing;
    return null;
  }

  AssetType _parseAssetType(String? display) {
    if (display == null) return AssetType.other;
    final lower = display.toLowerCase();
    if (lower.contains('fd') || lower.contains('fixed deposit') || lower.contains('term deposit')) {
      return AssetType.fixedDeposit;
    }
    if (lower.contains('rd') || lower.contains('recurring deposit')) {
      return AssetType.recurringDeposit;
    }
    if (lower.contains('ppf') || lower.contains('public provident')) {
      return AssetType.ppf;
    }
    if (lower.contains('mutual fund') || lower.contains('mf') || lower.contains('sip')) {
      return AssetType.mutualFund;
    }
    if (lower.contains('stock') || lower.contains('demat') || lower.contains('share')) {
      return AssetType.stocks;
    }
    if (lower.contains('gold') || lower.contains('jewell') || lower.contains('silver')) {
      return AssetType.goldSilver;
    }
    if (lower.contains('sgb') || lower.contains('sovereign gold')) {
      return AssetType.sgb;
    }
    if (lower.contains('insurance') || lower.contains('policy') || lower.contains('lic')) {
      return AssetType.insurance;
    }
    return AssetType.other;
  }

  @override
  Widget build(BuildContext context) {
    final highFields = _fieldsForTier(ConfidenceTier.high);
    final mediumFields = _fieldsForTier(ConfidenceTier.medium);
    final lowFields = _fieldsForTier(ConfidenceTier.low);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Expanded(
                child: Text(
                  'Review extracted fields',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
              if (widget.keepCopyAllowed)
                Row(
                  children: [
                    Text('Keep encrypted copy', style: Theme.of(context).textTheme.bodyMedium),
                    Switch(
                      value: _keepCopy,
                      onChanged: (v) => setState(() => _keepCopy = v),
                      activeThumbColor: AppPalette.of(context).success,
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          // Warnings
          if (widget.result.warnings.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Color(0xFFF5C451),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Color(0xFF8A5A00)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Color(0xFF8A5A00), size: 20),
                      const SizedBox(width: 8),
                      Text('Warnings', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Color(0xFF8A5A00))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...widget.result.warnings.map((w) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(w, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Color(0xFF6B4B00))),
                      )),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          // Fields grouped by confidence
          if (highFields.isNotEmpty) _ConfidenceSection(tier: ConfidenceTier.high, fields: highFields, onTap: _onFieldTap),
          if (mediumFields.isNotEmpty) _ConfidenceSection(tier: ConfidenceTier.medium, fields: mediumFields, onTap: _onFieldTap),
          if (lowFields.isNotEmpty) _ConfidenceSection(tier: ConfidenceTier.low, fields: lowFields, onTap: _onFieldTap),
          const SizedBox(height: 16),
          // Action buttons
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _onConfirm,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppPalette.of(context).success,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('Confirm & Save'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// Section for a confidence tier.
class _ConfidenceSection extends StatelessWidget {
  final ConfidenceTier tier;
  final List<_ReviewField> fields;
  final void Function(_ReviewField) onTap;

  const _ConfidenceSection({
    required this.tier,
    required this.fields,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section header
        Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: tier.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              tier.label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: tier.color,
                  ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: tier.color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${fields.length}',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: tier.color,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Fields
        ...fields.map((field) => _FieldTile(field: field, isEdited: false, onTap: () => onTap(field))),
        const SizedBox(height: 16),
      ],
    );
  }
}

/// Individual field tile.
class _FieldTile extends StatelessWidget {
  final _ReviewField field;
  final bool isEdited;
  final VoidCallback onTap;

  const _FieldTile({required this.field, required this.isEdited, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: field.tier.color.withValues(alpha: 0.5),
            width: field.isRequired ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            // Confidence indicator bar
            Container(
              width: 4,
              height: 40,
              decoration: BoxDecoration(
                color: field.tier.color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            // Field info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          field.label,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (field.isRequired)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppPalette.of(context).success.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'Required',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppPalette.of(context).success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    field.displayValue,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _EditedBadge(isEdited: isEdited),
                  if (field.hasSource) ...[
                    Row(
                      children: [
                        Icon(Icons.remove_red_eye, size: 12, color: AppPalette.of(context).success),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            'Source: "${field.snippetText.length > 50 ? field.snippetText.substring(0, 50) : field.snippetText}..." (p${field.snippetPage})',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: AppPalette.of(context).success,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            // Chevron + confidence %
            Column(
              children: [
                Text(
                  '${(field.confidence * 100).round()}%',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: field.tier.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Icon(
                  Icons.chevron_right,
                  color: AppPalette.of(context).success,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Edited value indicator badge.
class _EditedBadge extends StatelessWidget {
  final bool isEdited;

  const _EditedBadge({required this.isEdited});

  @override
  Widget build(BuildContext context) {
    final color = isEdited ? AppPalette.of(context).success : Theme.of(context).dividerColor;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        isEdited ? 'edited' : '',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: color,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

/// Candidate tile in bottom sheet.
class _CandidateTile extends StatelessWidget {
  final FieldCandidate candidate;
  final bool isSelected;
  final VoidCallback onTap;

  const _CandidateTile({
    required this.candidate,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppPalette.of(context).success : Theme.of(context).dividerColor,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            if (isSelected)
              Icon(Icons.check_circle, color: AppPalette.of(context).success, size: 20)
            else
              const SizedBox(width: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    candidate.display,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (candidate.reason.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      candidate.reason,
                      style: theme.textTheme.labelSmall?.copyWith(color: AppPalette.of(context).success),
                    ),
                  ],
                  if (candidate.snippet != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Page ${candidate.snippet!.pageNumber}: "${candidate.snippet!.text.length > 40 ? candidate.snippet!.text.substring(0, 40) : candidate.snippet!.text}..."',
                      style: theme.textTheme.labelSmall?.copyWith(color: AppPalette.of(context).success),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            Text(
              '${(candidate.confidence * 100).round()}%',
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppPalette.of(context).success,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}