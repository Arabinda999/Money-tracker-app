import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';
import 'loan_editor_sheet.dart';
import 'loans_providers.dart';

/// Phase 5: one loan's full amortization schedule with mark-paid and a
/// prepayment what-if. The tail regenerates as payments land, so the
/// schedule always shows the exact remaining plan.
class LoanDetailScreen extends ConsumerWidget {
  final int loanId;
  const LoanDetailScreen({super.key, required this.loanId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(loanDetailProvider(loanId));
    final scheme = Theme.of(context).colorScheme;
    final detail = view.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan'),
        actions: [
          if (detail != null)
            IconButton(
              tooltip: 'Edit loan',
              icon: const Icon(Icons.edit_outlined, size: 21),
              onPressed: () =>
                  LoanEditorSheet.show(context, editing: detail.loan),
            ),
        ],
      ),
      body: view.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text('Could not load loan: $e',
              style: TextStyle(color: scheme.error)),
        ),
        data: (d) {
          if (d == null) {
            return const EmptyState(
              emoji: '🤷',
              title: 'Loan not found',
              message: 'It may have been deleted.',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _Header(d: d),
              const SizedBox(height: 14),
              if (d.nextInstallment != null) ...[
                _NextEmiCard(d: d),
                const SizedBox(height: 10),
                _PrepayCard(d: d),
                const SizedBox(height: 16),
              ],
              SectionHeader('Amortization schedule',
                  trailing: Text(
                    '${d.paidCount}/${d.totalCount} paid',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 12),
                  )),
              for (final r in d.rows) _ScheduleRow(loan: d.loan, row: r),
            ],
          );
        },
      ),
    );
  }
}

// ---------- header ----------

class _Header extends ConsumerWidget {
  final LoanDetailData d;
  const _Header({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final loan = d.loan;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primaryContainer, scheme.secondaryContainer],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          ProgressRing(
            fraction: d.progress,
            size: 84,
            stroke: 10,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(loan.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                  '${loan.annualRatePct.toStringAsFixed(loan.annualRatePct == loan.annualRatePct.roundToDouble() ? 0 : 1)}% '
                  '${loan.rateKind == RateKind.reducing ? 'reducing' : 'flat'} · '
                  '${d.paidCount}/${d.totalCount} EMIs paid',
                  style: TextStyle(
                      color: scheme.onPrimaryContainer, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text('Outstanding',
                    style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontSize: 11,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                AmountText(
                  d.outstandingMinor,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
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

// ---------- next EMI ----------

class _NextEmiCard extends ConsumerWidget {
  final LoanDetailData d;
  const _NextEmiCard({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final next = d.nextInstallment!;
    final due = AppDate.parseKey(next.dueDate);
    final overdue = due.isBefore(AppDate.civil(DateTime.now()));

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: overdue ? AppColors.danger.withAlpha(90) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('EMI #${next.seq}',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                AmountText(
                  next.emiMinor + next.extraPaidMinor,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4),
                ),
                if (next.extraPaidMinor > 0)
                  Text('includes ${Money.inr(next.extraPaidMinor)} prepayment',
                      style: TextStyle(
                          color: AppColors.success,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  overdue
                      ? 'Was due ${AppDate.fmtDateShort(due)}'
                      : 'Due ${AppDate.fmtDateShort(due)}',
                  style: TextStyle(
                    color: overdue ? AppColors.danger : scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: () => _markPaid(context, ref),
            icon: const Icon(Icons.check, size: 18),
            label: const Text('Mark paid'),
          ),
        ],
      ),
    );
  }

  Future<void> _markPaid(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(loanRepoProvider);
    await repo.markPaid(
      d.loan.id,
      d.nextInstallment!.seq,
      isDemo: d.loan.isDemo,
    );
    showSnack(messenger, snack('EMI #${d.nextInstallment!.seq} paid'));
  }
}

// ---------- prepay ----------

class _PrepayCard extends ConsumerWidget {
  final LoanDetailData d;
  const _PrepayCard({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text('⚡', style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Prepay part of the loan',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700)),
                Text('Pay extra with the next EMI — see savings instantly',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 11.5)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => PrepaySheet.show(context, d),
            child: const Text('Calculate',
                style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ---------- schedule ----------

class _ScheduleRow extends ConsumerWidget {
  final Loan loan;
  final LoanInstallment row;
  const _ScheduleRow({required this.loan, required this.row});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final paid = row.status == InstallmentStatus.paid;
    final color = paid ? AppColors.success : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: paid
                  ? AppColors.success.withAlpha(30)
                  : scheme.surfaceContainerHigh,
            ),
            alignment: Alignment.center,
            child: paid
                ? Icon(Icons.check, size: 15, color: AppColors.success)
                : Text('${row.seq}',
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurfaceVariant)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppDate.fmtDate(AppDate.parseKey(row.dueDate)),
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: paid ? color : null)),
                const SizedBox(height: 1),
                Row(
                  children: [
                    Text('P ',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 10.5)),
                    AmountText(
                      row.principalPartMinor + row.extraPaidMinor,
                      withSymbol: false,
                      style: TextStyle(
                          color: scheme.onSurfaceVariant, fontSize: 10.5),
                    ),
                    const SizedBox(width: 8),
                    Text('I ',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 10.5)),
                    AmountText(
                      row.interestPartMinor,
                      withSymbol: false,
                      style: TextStyle(
                          color: scheme.onSurfaceVariant, fontSize: 10.5),
                    ),
                    if (row.extraPaidMinor > 0) ...[
                      const SizedBox(width: 8),
                      Text('+ prepay',
                          style: TextStyle(
                              color: AppColors.success,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AmountText(
            row.emiMinor + row.extraPaidMinor,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: paid ? color : null),
          ),
        ],
      ),
    );
  }
}

// ---------- prepay sheet ----------

/// What-if calculator: type an extra payment, preview the savings, apply.
class PrepaySheet extends ConsumerStatefulWidget {
  final LoanDetailData d;
  const PrepaySheet({super.key, required this.d});

  static Future<void> show(BuildContext context, LoanDetailData d) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => PrepaySheet(d: d),
    );
  }

  @override
  ConsumerState<PrepaySheet> createState() => _PrepaySheetState();
}

class _PrepaySheetState extends ConsumerState<PrepaySheet> {
  final _amountCtrl = TextEditingController();

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  PrepayPreview? _preview() {
    final extra = Money.parse(_amountCtrl.text);
    if (extra <= 0) return null;
    final next = widget.d.nextInstallment;
    if (next == null) return null;
    return LoanMath.prepay(
      balanceMinor: widget.d.outstandingMinor,
      annualRatePct: widget.d.loan.annualRatePct,
      kind: widget.d.loan.rateKind,
      emiMinor: widget.d.loan.emiMinor,
      firstDue: AppDate.parseKey(next.dueDate),
      extraMinor: extra,
      flatPrincipalMinor: widget.d.loan.principalMinor,
      tenureMonths: widget.d.loan.tenureMonths,
    );
  }

  Future<void> _apply() async {
    final extra = Money.parse(_amountCtrl.text);
    if (extra <= 0) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(loanRepoProvider);
    final next = widget.d.nextInstallment;
    if (next == null) return;
    Navigator.of(context).pop();
    await repo.applyPrepay(widget.d.loan.id, extra);
    showSnack(
      messenger,
      snack('Prepayment applied to EMI #${next.seq}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = _preview();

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
                  child: Text('Prepay with next EMI',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              'Extra principal paid along with EMI #${widget.d.nextInstallment!.seq}. '
              'Your EMI stays the same — the loan ends sooner.',
              style:
                  TextStyle(color: scheme.onSurfaceVariant, fontSize: 12, height: 1.35),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Extra payment',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
                helperText: 'On top of the EMI',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            if (p != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.success.withAlpha(22),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    _Stat(
                        label: 'Interest saved',
                        minor: p.interestSavedMinor,
                        highlight: true),
                    const SizedBox(height: 8),
                    _Stat(
                        label: 'Loan ends earlier by',
                        text:
                            '${p.monthsSaved} month${p.monthsSaved == 1 ? '' : 's'}'),
                    const SizedBox(height: 8),
                    _Stat(
                        label: 'Remaining after this',
                        text:
                            '${p.remainingMonths} EMI${p.remainingMonths == 1 ? '' : 's'}'),
                    const SizedBox(height: 8),
                    _Stat(
                        label: 'Outstanding after prepay',
                        minor: p.newOutstandingMinor),
                  ],
                ),
              ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: p == null ? null : _apply,
                child: const Text('Apply prepayment'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int? minor;
  final String? text;
  final bool highlight;
  const _Stat({
    required this.label,
    this.minor,
    this.text,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(label,
              style: TextStyle(
                  color: highlight ? AppColors.success : scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: highlight ? FontWeight.w800 : FontWeight.w600)),
        ),
        if (minor != null)
          AmountText(
            minor!,
            style: TextStyle(
              color: highlight ? AppColors.success : null,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          )
        else
          Text(text ?? '',
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: highlight ? AppColors.success : null)),
      ],
    );
  }
}
