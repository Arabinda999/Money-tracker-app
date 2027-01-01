import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/create_undo.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';
import '../doc_import/attachment_store.dart';
import '../doc_import/doc_models.dart';
import '../doc_import/doc_scan_sheet.dart';
import '../doc_import/doc_use_cases.dart';
import 'loans_providers.dart';

/// Bottom sheet to create or edit an EMI loan. The EMI is auto-computed and
/// shown live as the inputs change — no manual override in this phase.
class LoanEditorSheet extends ConsumerStatefulWidget {
  final Loan? editing;

  /// Optional scanned draft used by the "Edit in form" path. When set (and
  /// [editing] is null) the form opens prefilled and still has to be saved.
  final LoanDraft? draft;

  /// Encrypted scanned document to attach when a scanned draft is saved.
  final StoredAttachment? pendingAttachment;

  const LoanEditorSheet({
    super.key,
    this.editing,
    this.draft,
    this.pendingAttachment,
  });

  static Future<void> show(
    BuildContext context, {
    Loan? editing,
    LoanDraft? draft,
    StoredAttachment? pendingAttachment,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => LoanEditorSheet(
        editing: editing,
        draft: draft,
        pendingAttachment: pendingAttachment,
      ),
    );
  }

  @override
  ConsumerState<LoanEditorSheet> createState() => _LoanEditorSheetState();
}

class _LoanEditorSheetState extends ConsumerState<LoanEditorSheet> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.editing?.name ?? '',
  );
  late final TextEditingController _principalCtrl = TextEditingController(
    text: widget.editing == null
        ? ''
        : (widget.editing!.principalMinor ~/ 100).toString(),
  );
  late final TextEditingController _rateCtrl = TextEditingController(
    text: widget.editing == null ? '' : _fmtRate(widget.editing!.annualRatePct),
  );
  late final TextEditingController _tenureCtrl = TextEditingController(
    text: widget.editing == null ? '' : '${widget.editing!.tenureMonths}',
  );
  late final TextEditingController _upfrontChargesCtrl = TextEditingController(
    text: widget.editing == null || widget.editing!.upfrontChargesMinor == 0
        ? ''
        : (widget.editing!.upfrontChargesMinor ~/ 100).toString(),
  );
  late final TextEditingController _upfrontGstCtrl = TextEditingController(
    text: widget.editing == null || widget.editing!.upfrontGstMinor == 0
        ? ''
        : (widget.editing!.upfrontGstMinor ~/ 100).toString(),
  );
  late final TextEditingController _foreclosurePctCtrl = TextEditingController(
    text: widget.editing == null || widget.editing!.foreclosureChargesPct == 0
        ? ''
        : widget.editing!.foreclosureChargesPct.toStringAsFixed(1),
  );
  late final TextEditingController _minPrepayCtrl = TextEditingController(
    text: widget.editing == null || widget.editing!.minPrepayMinor == 0
        ? ''
        : (widget.editing!.minPrepayMinor ~/ 100).toString(),
  );
  late LoanType _type = widget.editing?.type ?? LoanType.personal;
  late RateKind _rateKind = widget.editing?.rateKind ?? RateKind.reducing;
  late int _dueDay = widget.editing?.dueDay ?? 5;
  late int? _accountId = widget.editing?.accountId;
  late DateTime _startDate = _safeStartDate(widget.editing?.startDate);
  bool _chargesExpanded = false;
  String? _error;
  StoredAttachment? _pendingAttachment;

  @override
  void initState() {
    super.initState();
    _pendingAttachment = widget.pendingAttachment;
    final draft = widget.draft;
    if (draft != null && widget.editing == null) {
      if ((draft.lender ?? '').isNotEmpty) _nameCtrl.text = draft.lender!;
      if (draft.type != null) _type = draft.type!;
      if ((draft.principalMinor ?? 0) > 0) {
        _principalCtrl.text = (draft.principalMinor! ~/ 100).toString();
      }
      if (draft.annualRatePct != null) {
        _rateCtrl.text = _fmtRate(draft.annualRatePct!);
      }
      if (draft.rateKind != null) _rateKind = draft.rateKind!;
      if ((draft.tenureMonths ?? 0) > 0) {
        _tenureCtrl.text = '${draft.tenureMonths}';
      }
      if (draft.startDate != null) _startDate = draft.startDate!;
      if (draft.dueDay != null) _dueDay = draft.dueDay!.clamp(1, 31);
      if ((draft.processingFeeMinor ?? 0) > 0) {
        _upfrontChargesCtrl.text = (draft.processingFeeMinor! ~/ 100).toString();
      }
      if ((draft.gstMinor ?? 0) > 0) {
        _upfrontGstCtrl.text = (draft.gstMinor! ~/ 100).toString();
      }
      if ((draft.foreclosurePct ?? 0) > 0) {
        _foreclosurePctCtrl.text = _fmtRate(draft.foreclosurePct!);
      }
      if ((draft.minPrepayMinor ?? 0) > 0) {
        _minPrepayCtrl.text = (draft.minPrepayMinor! ~/ 100).toString();
      }
    }
  }

  /// Broken loans can carry a blank/unparseable start date; fall back to
  /// today so the Fix form always opens instead of throwing.
  static DateTime _safeStartDate(String? key) {
    if (key == null || key.trim().isEmpty) return DateTime.now();
    try {
      return AppDate.parseKey(key);
    } catch (_) {
      return DateTime.now();
    }
  }

  /// Fills the form from a confirmed OCR review. Nothing is written to the
  /// database until the user taps Save.
  Future<void> _scanDocument() async {
    await DocumentScanSheet.show(
      context,
      target: DocTarget.loan,
      onConfirmed: (outcome) async {
        final d = outcome.loan;
        if (d == null || !mounted) return;
        setState(() {
          if (d.lender != null) {
            _nameCtrl.text = d.lender!;
          }
          if (d.type != null) _type = d.type!;
          if (d.principalMinor != null) {
            _principalCtrl.text = (d.principalMinor! ~/ 100).toString();
          }
          if (d.annualRatePct != null) {
            _rateCtrl.text = _fmtRate(d.annualRatePct!);
          }
          if (d.rateKind != null) _rateKind = d.rateKind!;
          if (d.tenureMonths != null) {
            _tenureCtrl.text = '${d.tenureMonths}';
          }
          if (d.startDate != null) _startDate = d.startDate!;
          if (d.dueDay != null) _dueDay = d.dueDay!;
          if (d.processingFeeMinor != null) {
            _upfrontChargesCtrl.text = (d.processingFeeMinor! ~/ 100)
                .toString();
          }
          if (d.gstMinor != null) {
            _upfrontGstCtrl.text = (d.gstMinor! ~/ 100).toString();
          }
          if (d.foreclosurePct != null) {
            _foreclosurePctCtrl.text = _fmtRate(d.foreclosurePct!);
          }
          if (d.minPrepayMinor != null) {
            _minPrepayCtrl.text = (d.minPrepayMinor! ~/ 100).toString();
          }
          _pendingAttachment = outcome.attachment;
          _error = null;
        });
        if (mounted) {
          showSnack(
            ScaffoldMessenger.of(context),
            snack('Details filled from the document — check and save'),
          );
        }
      },
    );
  }

  Future<void> _saveAttachment(int loanId) async {
    final attachment = _pendingAttachment;
    if (attachment == null) return;
    final db = ref.read(dbProvider);
    await db
        .into(db.attachments)
        .insert(
          AttachmentsCompanion.insert(
            loanId: Value(loanId),
            filePath: attachment.path,
            kind: const Value(3),
            label: const Value('Scanned loan document'),
            mimeType: Value(attachment.mimeType),
            byteSize: Value(attachment.byteSize),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    _pendingAttachment = null;
  }

  static String _fmtRate(double pct) => pct == pct.roundToDouble()
      ? pct.round().toString()
      : pct.toStringAsFixed(1);

  @override
  void dispose() {
    _nameCtrl.dispose();
    _principalCtrl.dispose();
    _rateCtrl.dispose();
    _tenureCtrl.dispose();
    super.dispose();
  }

  bool get _editing => widget.editing != null;

  /// Live EMI preview from the current inputs (null until they are valid).
  int? _emiPreview() {
    final principal = Money.parse(_principalCtrl.text);
    final rate = double.tryParse(_rateCtrl.text.replaceAll(',', '.'));
    final tenure = int.tryParse(_tenureCtrl.text);
    if (principal <= 0 || rate == null || tenure == null || tenure <= 0) {
      return null;
    }
    return LoanMath.emiMinor(
      principalMinor: principal,
      annualRatePct: rate,
      kind: _rateKind,
      tenureMonths: tenure,
    );
  }

  /// Total interest over the life of the loan for the current inputs.
  int? _totalInterestPreview(int? emi) {
    final principal = Money.parse(_principalCtrl.text);
    final rate = double.tryParse(_rateCtrl.text.replaceAll(',', '.'));
    final tenure = int.tryParse(_tenureCtrl.text);
    if (emi == null || principal <= 0 || rate == null || tenure == null) {
      return null;
    }
    if (_rateKind == RateKind.flat) {
      return LoanMath.flatInterestMinor(
        principalMinor: principal,
        annualRatePct: rate,
        tenureMonths: tenure,
      );
    }
    return emi * tenure - principal;
  }

  /// Honest reducing-equivalent rate for a flat loan.
  double? _effectiveRatePreview() {
    final principal = Money.parse(_principalCtrl.text);
    final rate = double.tryParse(_rateCtrl.text.replaceAll(',', '.'));
    final tenure = int.tryParse(_tenureCtrl.text);
    if (principal <= 0 || rate == null || tenure == null || tenure <= 0) {
      return null;
    }
    return LoanMath.effectiveAnnualRatePct(
      principalMinor: principal,
      annualRatePct: rate,
      kind: _rateKind,
      tenureMonths: tenure,
    );
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final principal = Money.parse(_principalCtrl.text);
    final rate = double.tryParse(_rateCtrl.text.replaceAll(',', '.'));
    final tenure = int.tryParse(_tenureCtrl.text);
    final upfrontCharges = Money.parse(_upfrontChargesCtrl.text);
    final upfrontGst = Money.parse(_upfrontGstCtrl.text);
    final foreclosurePct =
        double.tryParse(_foreclosurePctCtrl.text.replaceAll(',', '.')) ?? 0;
    final minPrepay = Money.parse(_minPrepayCtrl.text);

    if (name.isEmpty) {
      setState(() => _error = 'Give the loan a name');
      return;
    }
    if (principal <= 0) {
      setState(() => _error = 'Enter the loan amount');
      return;
    }
    if (rate == null || rate < 0) {
      setState(() => _error = 'Enter the annual rate');
      return;
    }
    if (tenure == null || tenure <= 0 || tenure > 360) {
      setState(() => _error = 'Tenure must be 1–360 months');
      return;
    }
    final emi = LoanMath.emiMinor(
      principalMinor: principal,
      annualRatePct: rate,
      kind: _rateKind,
      tenureMonths: tenure,
    );
    if (emi <= 0) {
      setState(() => _error = 'These terms do not produce a payable EMI');
      return;
    }
    setState(() => _error = null);

    final repo = ref.read(loanRepoProvider);
    final editing = widget.editing;
    int? createdLoanId;
    if (editing == null) {
      createdLoanId = await repo.createLoan(
        name: name,
        type: _type,
        principalMinor: principal,
        annualRatePct: rate,
        rateKind: _rateKind,
        tenureMonths: tenure,
        startDate: _startDate,
        dueDay: _dueDay,
        accountId: _accountId,
        isDemo: false,
        upfrontChargesMinor: upfrontCharges,
        upfrontGstMinor: upfrontGst,
        foreclosureChargesPct: foreclosurePct,
        minPrepayMinor: minPrepay,
      );
      await _saveAttachment(createdLoanId);
    } else {
      await repo.updateLoan(
        editing,
        name: name,
        type: _type,
        principalMinor: principal,
        annualRatePct: rate,
        rateKind: _rateKind,
        tenureMonths: tenure,
        startDate: _startDate,
        dueDay: _dueDay,
        accountId: _accountId,
        upfrontChargesMinor: upfrontCharges,
        upfrontGstMinor: upfrontGst,
        foreclosureChargesPct: foreclosurePct,
        minPrepayMinor: minPrepay,
      );
      await _saveAttachment(editing.id);
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (createdLoanId != null) {
      // Shared create + Undo: removes the new loan, its schedule and any
      // pending attachment scanned with it, then refreshes loan views.
      final container = ProviderScope.containerOf(context, listen: false);
      final undoUseCase = ref.read(createLoanFromScanUseCaseProvider);
      final loanId = createdLoanId;
      Navigator.of(context).pop();
      showCreatedWithUndo(
        messenger: messenger,
        createdMessage: 'Loan added',
        undoneMessage: 'Loan removed',
        undo: () => undoUseCase.undo(loanId),
        onUndone: () {
          container.invalidate(loansViewProvider);
          container.invalidate(loanDetailProvider(loanId));
        },
      );
    } else {
      Navigator.of(context).pop();
      showSnack(messenger, snack('Loan updated'));
    }
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(DateTime.now().year - 15),
      lastDate: DateTime(DateTime.now().year + 1),
    );
    if (picked != null) setState(() => _startDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accounts = ref.watch(accountsOnceProvider).value ?? const <Account>[];
    final emi = _emiPreview();
    final totalInterest = _totalInterestPreview(emi);
    final effectiveRate = _effectiveRatePreview();
    // The first EMI lands next month: a loan taken mid-month bills next month.
    final firstDueMonth = AppDate.fmtMonthYear(
      AppDate.addMonths(DateTime(_startDate.year, _startDate.month, 1), 1),
    );

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _editing ? 'Edit loan' : 'Add loan',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (!_editing)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: ListTile(
                  leading: const Icon(Icons.document_scanner_outlined),
                  title: Text(AppStrings.of(context).text('scanSanctionLetter')),
                  subtitle: Text(AppStrings.of(context).text('scanSanctionLetterHint')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _scanDocument,
                ),
              ),
            TextField(
              controller: _nameCtrl,
              autofocus: !_editing,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: AppStrings.of(context).text('lenderName'),
                hintText: AppStrings.of(context).text('lenderNameHint'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<LoanType>(
              initialValue: _type,
              decoration: InputDecoration(
                labelText: AppStrings.of(context).text('loanType'),
                border: const OutlineInputBorder(),
              ),
              items: [
                for (final t in LoanType.values)
                  DropdownMenuItem(
                    value: t,
                    child: Text(switch (t) {
                      LoanType.home => AppStrings.of(context).text('loanTypeHome'),
                      LoanType.personal => AppStrings.of(context).text('loanTypePersonal'),
                      LoanType.vehicle => AppStrings.of(context).text('loanTypeVehicle'),
                      LoanType.education => AppStrings.of(context).text('loanTypeEducation'),
                      LoanType.gold => AppStrings.of(context).text('loanTypeGold'),
                      LoanType.friend => AppStrings.of(context).text('loanTypeFriend'),
                      LoanType.other => AppStrings.of(context).text('loanTypeOther'),
                    }),
                  ),
              ],
              onChanged: (v) => setState(() => _type = v ?? LoanType.personal),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _principalCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: AppStrings.of(context).text('loanAmount'),
                prefixText: '₹ ',
                border: const OutlineInputBorder(),
                helperText: AppStrings.of(context).text('originalPrincipal'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _rateCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: AppStrings.of(context).text('interestRate'),
                      suffixText: AppStrings.of(context).text('interestRateSuffix'),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _tenureCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: AppStrings.of(context).text('tenure'),
                      suffixText: AppStrings.of(context).text('tenureSuffix'),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<RateKind>(
              segments: [
                ButtonSegment(
                  value: RateKind.reducing,
                  label: Text(AppStrings.of(context).text('rateKindReducing')),
                  icon: const Icon(Icons.trending_down, size: 16),
                ),
                ButtonSegment(
                  value: RateKind.flat,
                  label: Text(AppStrings.of(context).text('rateKindFlat')),
                  icon: const Icon(Icons.percent, size: 16),
                ),
              ],
              selected: {_rateKind},
              onSelectionChanged: (s) => setState(() => _rateKind = s.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _pickStartDate,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        labelText: AppStrings.of(context).format('emiDueDay', {'month': firstDueMonth}),
                        border: const OutlineInputBorder(),
                      ),
                      child: Text(AppDate.fmtDate(_startDate)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              AppStrings.of(context).format('emiDueDay', {'month': firstDueMonth}),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final day in const [1, 5, 10, 15, 25])
                  ChoiceChip(
                    label: Text('$day'),
                    selected: _dueDay == day,
                    onSelected: (_) => setState(() => _dueDay = day),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Where the EMI expense is recorded from. Friend/family loans can
            // skip this — payments then never touch any account.
            DropdownButtonFormField<int?>(
              initialValue: _accountId,
              // Let the field (not the widest item) decide the width, so the
              // dropdown can never push a wide account row off-screen.
              isExpanded: true,
              decoration: InputDecoration(
                labelText: AppStrings.of(context).text('payFromAccount'),
                border: const OutlineInputBorder(),
                helperText: AppStrings.of(context).text('payFromAccountHelper'),
              ),
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(AppStrings.of(context).text('noAccount')),
                ),
                for (final a in accounts)
                  DropdownMenuItem(
                    value: a.id,
                    child: Row(
                      children: [
                        EmojiIcon(a.emoji, label: a.name, size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            a.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _accountId = v),
            ),
            const SizedBox(height: 12),
            // Live EMI preview — the core of the editor.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withAlpha(110),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          AppStrings.of(context).text('monthlyEmi'),
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        if (emi != null)
                          Text(
                            Money.inr(emi),
                            style: TextStyle(
                              color: scheme.onPrimaryContainer,
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          )
                        else
                          Text(
                            '—',
                            style: TextStyle(
                              color: scheme.onPrimaryContainer.withAlpha(130),
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        if (totalInterest != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            AppStrings.of(context).format('totalInterestLabel', {'amount': Money.inr(totalInterest)}),
                            style: TextStyle(
                              color: scheme.onPrimaryContainer.withAlpha(190),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (emi != null)
                    Text(
                      _rateKind == RateKind.flat && effectiveRate != null
                          ? AppStrings.of(context).format('effectiveRateLabel', {'rate': effectiveRate.toStringAsFixed(1)})
                          : AppStrings.of(context).text('reducingBalance'),
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: scheme.onPrimaryContainer.withAlpha(180),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            /// Live Cost Summary with APR/IRR
            if (emi != null)
              _CostSummaryPreview(
                principalMinor: Money.parse(_principalCtrl.text),
                annualRatePct:
                    double.tryParse(_rateCtrl.text.replaceAll(',', '.')) ?? 0,
                rateKind: _rateKind,
                tenureMonths: int.tryParse(_tenureCtrl.text) ?? 0,
                emiMinor: emi,
                upfrontChargesMinor: Money.parse(_upfrontChargesCtrl.text),
                upfrontGstMinor: Money.parse(_upfrontGstCtrl.text),
              ),
            const SizedBox(height: 10),

            /// Collapsible Charges & Fees section
            ExpansionTile(
              initiallyExpanded: _chargesExpanded,
              onExpansionChanged: (v) => setState(() => _chargesExpanded = v),
              title: Text(
                AppStrings.of(context).text('chargesAndFees'),
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
              children: [
                TextField(
                  controller: _upfrontChargesCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    labelText: AppStrings.of(context).text('processingFee'),
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                    helperText: AppStrings.of(context).text('processingFeeHelper'),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _upfrontGstCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    labelText: AppStrings.of(context).text('gstOnCharges'),
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                    helperText: AppStrings.of(context).text('gstOnChargesHelper'),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _foreclosurePctCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    labelText: AppStrings.of(context).text('foreclosureCharge'),
                    suffixText: '%',
                    border: const OutlineInputBorder(),
                    helperText: AppStrings.of(context).text('foreclosureChargeHelper'),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _minPrepayCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  ],
                  decoration: InputDecoration(
                    labelText: AppStrings.of(context).text('minPrepayment'),
                    prefixText: '₹ ',
                    border: const OutlineInputBorder(),
                    helperText: AppStrings.of(context).text('minPrepaymentHelper'),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  _error!,
                  style: TextStyle(
                    color: scheme.error,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('loan-editor-save'),
                onPressed: _save,
                child: Text(
                  _editing
                      ? AppStrings.of(context).text('saveLoan')
                      : AppStrings.of(context).text('addLoan'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Live cost summary preview with APR/IRR.
class _CostSummaryPreview extends ConsumerWidget {
  final int principalMinor;
  final double annualRatePct;
  final RateKind rateKind;
  final int tenureMonths;
  final int emiMinor;
  final int upfrontChargesMinor;
  final int upfrontGstMinor;

  const _CostSummaryPreview({
    required this.principalMinor,
    required this.annualRatePct,
    required this.rateKind,
    required this.tenureMonths,
    required this.emiMinor,
    required this.upfrontChargesMinor,
    required this.upfrontGstMinor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final summary = LoanMath.costSummary(
      principalMinor: principalMinor,
      annualRatePct: annualRatePct,
      kind: rateKind,
      tenureMonths: tenureMonths,
      emiMinor: emiMinor,
      upfrontChargesMinor: upfrontChargesMinor,
      upfrontGstMinor: upfrontGstMinor,
    );

    final S = AppStrings.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withAlpha(80),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outline.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            S.text('costSummary'),
            style: TextStyle(
              color: scheme.onSecondaryContainer,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          _PreviewRow(
            label: S.text('principal'),
            value: Money.inr(summary.principalMinor),
          ),
          _PreviewRow(
            label: S.text('upfrontCharges'),
            value: Money.inr(summary.upfrontChargesMinor),
            valueColor: scheme.error,
          ),
          _PreviewRow(
            label: S.text('netDisbursed'),
            value: Money.inr(summary.netDisbursedMinor),
            valueWeight: FontWeight.w700,
          ),
          const Divider(height: 16),
          _PreviewRow(
            label: S.text('totalEmiPayments'),
            value: Money.inr(summary.totalEmiMinor),
          ),
          _PreviewRow(
            label: S.text('totalInterest'),
            value: Money.inr(summary.totalInterestMinor),
          ),
          _PreviewRow(
            label: S.text('totalCostOfCredit'),
            value: Money.inr(summary.totalCostOfCreditMinor),
            valueWeight: FontWeight.w700,
            valueColor: scheme.error,
          ),
          const Divider(height: 16),
          _PreviewRow(
            label: S.text('aprInclCharges'),
            value: '${summary.aprPct.toStringAsFixed(2)}%',
            valueWeight: FontWeight.w700,
            valueColor: scheme.primary,
          ),
          _PreviewRow(
            label: S.text('irrAnnualised'),
            value: '${summary.irrPct.toStringAsFixed(2)}%',
          ),
          if (summary.nominalAprPct > 0)
            _PreviewRow(
              label: S.text('nominalAprX12'),
              value: '${summary.nominalAprPct.toStringAsFixed(2)}%',
            ),
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  final String label;
  final String value;
  final FontWeight? valueWeight;
  final Color? valueColor;

  const _PreviewRow({
    required this.label,
    required this.value,
    this.valueWeight,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: scheme.onSecondaryContainer.withAlpha(180),
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: valueColor ?? scheme.onSecondaryContainer,
                fontSize: 11.5,
                fontWeight: valueWeight ?? FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
