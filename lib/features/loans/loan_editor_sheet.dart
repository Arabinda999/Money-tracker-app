import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';

/// Bottom sheet to create or edit an EMI loan. The EMI is auto-computed and
/// shown live as the inputs change — no manual override in this phase.
class LoanEditorSheet extends ConsumerStatefulWidget {
  final Loan? editing;

  const LoanEditorSheet({super.key, this.editing});

  static Future<void> show(BuildContext context, {Loan? editing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => LoanEditorSheet(editing: editing),
    );
  }

  @override
  ConsumerState<LoanEditorSheet> createState() => _LoanEditorSheetState();
}

class _LoanEditorSheetState extends ConsumerState<LoanEditorSheet> {
  late final TextEditingController _nameCtrl =
      TextEditingController(text: widget.editing?.name ?? '');
  late final TextEditingController _principalCtrl = TextEditingController(
    text: widget.editing == null
        ? ''
        : (widget.editing!.principalMinor ~/ 100).toString(),
  );
  late final TextEditingController _rateCtrl = TextEditingController(
    text: widget.editing == null
        ? ''
        : _fmtRate(widget.editing!.annualRatePct),
  );
  late final TextEditingController _tenureCtrl = TextEditingController(
    text: widget.editing == null ? '' : '${widget.editing!.tenureMonths}',
  );
  late LoanType _type = widget.editing?.type ?? LoanType.personal;
  late RateKind _rateKind = widget.editing?.rateKind ?? RateKind.reducing;
  late int _dueDay = widget.editing?.dueDay ?? 5;
  late int? _accountId = widget.editing?.accountId;
  late DateTime _startDate = widget.editing == null
      ? DateTime.now()
      : AppDate.parseKey(widget.editing!.startDate);
  String? _error;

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
          principalMinor: principal, annualRatePct: rate, tenureMonths: tenure);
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
    if (editing == null) {
      await repo.createLoan(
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
      );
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
      );
    }
    if (mounted) {
      Navigator.of(context).pop();
      showSnack(ScaffoldMessenger.of(context),
          snack(_editing ? 'Loan updated' : 'Loan added'));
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
        AppDate.addMonths(DateTime(_startDate.year, _startDate.month, 1), 1));

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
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
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            TextField(
              controller: _nameCtrl,
              autofocus: !_editing,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Lender / name',
                hintText: 'e.g. HDFC Personal Loan',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<LoanType>(
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'Type',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final t in LoanType.values)
                  DropdownMenuItem(
                    value: t,
                    child: Text(switch (t) {
                      LoanType.home => '🏠 Home loan',
                      LoanType.personal => '💼 Personal loan',
                      LoanType.vehicle => '🚗 Vehicle loan',
                      LoanType.education => '🎓 Education loan',
                      LoanType.gold => '🪙 Gold loan',
                      LoanType.friend => '🤝 Friend / family',
                      LoanType.other => '📄 Other',
                    }),
                  ),
              ],
              onChanged: (v) => setState(() => _type = v ?? LoanType.personal),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _principalCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Loan amount',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
                helperText: 'Original principal',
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
                        decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Interest rate',
                      suffixText: '% p.a.',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _tenureCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Tenure',
                      suffixText: 'months',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SegmentedButton<RateKind>(
              segments: const [
                ButtonSegment(
                  value: RateKind.reducing,
                  label: Text('Reducing'),
                  icon: Icon(Icons.trending_down, size: 16),
                ),
                ButtonSegment(
                  value: RateKind.flat,
                  label: Text('Flat'),
                  icon: Icon(Icons.percent, size: 16),
                ),
              ],
              selected: {_rateKind},
              onSelectionChanged: (s) =>
                  setState(() => _rateKind = s.first),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: _pickStartDate,
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Start date',
                        border: OutlineInputBorder(),
                      ),
                      child: Text(AppDate.fmtDate(_startDate)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text('EMI due day (first: $firstDueMonth)',
                style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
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
              decoration: const InputDecoration(
                labelText: 'Pay from account (optional)',
                border: OutlineInputBorder(),
                helperText: 'Marked-paid EMIs become expenses here',
              ),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('No account (track informally)'),
                ),
                for (final a in accounts)
                  DropdownMenuItem(
                    value: a.id,
                    child: Row(
                      children: [
                        Text(a.emoji),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(a.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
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
                        Text('Monthly EMI',
                            style: TextStyle(
                                color: scheme.onPrimaryContainer,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        if (emi != null)
                          Text(
                            '₹${Money.group(emi ~/ 100)}',
                            style: TextStyle(
                                color: scheme.onPrimaryContainer,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4),
                          )
                        else
                          Text(
                            '—',
                            style: TextStyle(
                                color: scheme.onPrimaryContainer
                                    .withAlpha(130),
                                fontSize: 22,
                                fontWeight: FontWeight.w800),
                          ),
                        if (totalInterest != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Total interest ${Money.inr(totalInterest)}',
                            style: TextStyle(
                                color: scheme.onPrimaryContainer
                                    .withAlpha(190),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (emi != null)
                    Text(
                      _rateKind == RateKind.flat && effectiveRate != null
                          ? '≈${effectiveRate.toStringAsFixed(1)}%\neffective'
                          : 'reducing\nbalance',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          color: scheme.onPrimaryContainer.withAlpha(180),
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!,
                    style: TextStyle(
                        color: scheme.error,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('loan-editor-save'),
                onPressed: _save,
                child: Text(_editing ? 'Save loan' : 'Add loan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
