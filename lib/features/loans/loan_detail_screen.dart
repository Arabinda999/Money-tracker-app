import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';
import 'loan_delete_flow.dart';
import 'loan_editor_sheet.dart';
import 'loans_providers.dart';
import '../reminders/reminder_editor_sheet.dart';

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
        title: Text(AppStrings.of(context).text('navLoans')),
        actions: [
          if (detail != null)
            IconButton(
              tooltip: AppStrings.of(context).text('howCalculated'),
              icon: const Icon(Icons.info_outline, size: 21),
              onPressed: () => _showHowCalculated(context, detail),
            ),
          if (detail != null)
            IconButton(
              tooltip: AppStrings.of(context).text('addToReminder'),
              icon: const Icon(Icons.alarm_add_outlined, size: 21),
              onPressed: () => ReminderEditorSheet.show(
                context,
                initialDate: AppDate.parseKey(detail.loan.startDate),
                linkType: 'loan',
                linkId: detail.loan.id,
              ),
            ),
          if (detail != null)
            IconButton(
              tooltip: AppStrings.of(context).text('editLoan'),
              icon: const Icon(Icons.edit_outlined, size: 21),
              onPressed: () =>
                  LoanEditorSheet.show(context, editing: detail.loan),
            ),
          if (detail != null)
            PopupMenuButton<String>(
              tooltip: AppStrings.of(context).text('loanMoreOptions'),
              icon: const Icon(Icons.more_vert, size: 22),
              onSelected: (value) async {
                if (value == 'edit') {
                  await LoanEditorSheet.show(context, editing: detail.loan);
                } else if (value == 'delete') {
                  HapticFeedback.selectionClick();
                  await confirmAndDeleteLoan(
                    context,
                    ref,
                    loanId: detail.loan.id,
                    loanName: detail.loan.name,
                    onDeleted: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                  );
                }
              },
              itemBuilder: (menuContext) => [
                PopupMenuItem<String>(
                  value: 'edit',
                  child: Row(
                    children: [
                      const Icon(Icons.edit_outlined, size: 19),
                      const SizedBox(width: 10),
                      Text(AppStrings.of(context).text('editLoan')),
                    ],
                  ),
                ),
                PopupMenuItem<String>(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline,
                          size: 19, color: scheme.error),
                      const SizedBox(width: 10),
                      Text(
                        AppStrings.of(context).text('loanDeleteConfirm'),
                        style: TextStyle(color: scheme.error),
                      ),
                    ],
                  ),
                ),
              ],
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
            final t = AppStrings.of(context);
            return EmptyState(
              emoji: '🤷',
              title: t.text('loanAlreadyDeleted'),
              message: t.text('loanRestoreFailed'),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _Header(d: d),
              const SizedBox(height: 12),
              if (d.incomplete) ...[
                _IncompleteLoanBanner(loan: d.loan),
                const SizedBox(height: 12),
              ],
              _StatsCard(d: d),
              _CostSummaryCard(d: d),
              const SizedBox(height: 14),
              if (d.nextInstallment != null) ...[
                _NextEmiCard(d: d),
                const SizedBox(height: 10),
                _PrepayCard(d: d),
                const SizedBox(height: 16),
              ],
              if (d.prepayments.isNotEmpty) ...[
                SectionHeader(AppStrings.of(context).text('prepaymentHistory')),
                for (final p in d.prepayments) _PrepaymentRow(p: p),
                const SizedBox(height: 12),
              ],
              SectionHeader(AppStrings.of(context).text('amortizationSchedule'),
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

// ---------- incomplete banner ----------

/// Shown when a loan has no usable schedule (or missing core terms). The
/// action opens the normal editor prefilled; saving regenerates the schedule.
class _IncompleteLoanBanner extends ConsumerWidget {
  final Loan loan;
  const _IncompleteLoanBanner({required this.loan});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withAlpha(140),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.error.withAlpha(120)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.warning_amber_rounded, size: 20, color: scheme.error),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.text('loanIncompleteHint'),
                  style: TextStyle(
                    color: scheme.onErrorContainer,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('loan-incomplete-fix'),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
                minimumSize: const Size(48, 48),
              ),
              onPressed: () =>
                  LoanEditorSheet.show(context, editing: loan),
              icon: const Icon(Icons.build_outlined, size: 18),
              label: Text(strings.text('loanIncompleteFix')),
            ),
          ),
        ],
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
                  d.incomplete
                      ? '${loan.annualRatePct.toStringAsFixed(loan.annualRatePct == loan.annualRatePct.roundToDouble() ? 0 : 1)}% '
                          '${loan.rateKind == RateKind.reducing ? 'reducing' : 'flat'} · '
                          '${AppStrings.of(context).text('loanScheduleIncomplete')}'
                      : '${loan.annualRatePct.toStringAsFixed(loan.annualRatePct == loan.annualRatePct.roundToDouble() ? 0 : 1)}% '
                          '${loan.rateKind == RateKind.reducing ? 'reducing' : 'flat'}'
                          '${loan.rateKind == RateKind.flat ? ' (≈${d.effectiveRatePct.toStringAsFixed(1)}% effective)' : ''} · '
                          '${d.paidCount}/${d.totalCount} EMIs paid',
                  style: TextStyle(
                      color: scheme.onPrimaryContainer, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text(AppStrings.of(context).text('outstanding'),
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

// ---------- stats ----------

/// Principal / interest split and the payoff quote, all derived from the
/// stored schedule so the numbers can never drift from the rows below.
class _StatsCard extends StatelessWidget {
  final LoanDetailData d;
  const _StatsCard({required this.d});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);
    final rows = [
      ('Principal paid', d.principalPaidMinor, false),
      ('Interest paid', d.interestPaidMinor, false),
      ('Interest remaining', d.interestRemainingMinor, false),
      (strings.text('loanPayoffToday'), d.payoffMinor, true),
    ];
    final payoff = d.payoffBreakdown;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    rows[i].$1,
                    style: TextStyle(
                      color: rows[i].$3
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight:
                          rows[i].$3 ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
                AmountText(
                  rows[i].$2,
                  style: TextStyle(
                    color: rows[i].$3 ? scheme.primary : null,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
          if (d.outstandingMinor > 0) ...[
            const Divider(height: 18),
            _PayoffPart(
              label: strings.text('outstanding'),
              minor: payoff.outstandingMinor,
            ),
            _PayoffPart(
              label: strings.text('loanAccruedInterest'),
              minor: payoff.accruedInterestMinor,
            ),
            _PayoffPart(
              label: strings.text('loanForeclosureCharges'),
              minor: payoff.chargesMinor + payoff.gstMinor,
            ),
          ],
        ],
      ),
    );
  }
}

class _PayoffPart extends StatelessWidget {
  final String label;
  final int minor;
  const _PayoffPart({required this.label, required this.minor});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
              ),
            ),
          ),
          AmountText(
            minor,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Cost Summary card showing total cost of credit, APR, IRR.
class _CostSummaryCard extends ConsumerWidget {
  final LoanDetailData d;
  const _CostSummaryCard({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final loan = d.loan;
    
    // Only show for loans with upfront charges or for comparison
    final hasCharges = loan.upfrontChargesMinor > 0 || loan.upfrontGstMinor > 0;
    if (!hasCharges) return const SizedBox.shrink();

    final summary = LoanMath.costSummary(
      principalMinor: loan.principalMinor,
      annualRatePct: loan.annualRatePct,
      kind: loan.rateKind,
      tenureMonths: loan.tenureMonths,
      emiMinor: loan.emiMinor,
      upfrontChargesMinor: loan.upfrontChargesMinor,
      upfrontGstMinor: loan.upfrontGstMinor,
    );

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline.withAlpha(60)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.analytics_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Text('Cost Summary',
                  style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 12),
          _SummaryRow(
            label: AppStrings.of(context).text('principal'),
            value: Money.inr(summary.principalMinor),
          ),
          _SummaryRow(
            label: AppStrings.of(context).text('upfrontCharges'),
            value: Money.inr(summary.upfrontChargesMinor),
            valueColor: scheme.error,
          ),
          _SummaryRow(
            label: AppStrings.of(context).text('netDisbursed'),
            value: Money.inr(summary.netDisbursedMinor),
            valueWeight: FontWeight.w700,
          ),
          const Divider(height: 20),
          _SummaryRow(
            label: AppStrings.of(context).text('totalEmiPayments'),
            value: Money.inr(summary.totalEmiMinor),
          ),
          _SummaryRow(
            label: AppStrings.of(context).text('totalInterest'),
            value: Money.inr(summary.totalInterestMinor),
          ),
          _SummaryRow(
            label: AppStrings.of(context).text('totalCostOfCredit'),
            value: Money.inr(summary.totalCostOfCreditMinor),
            valueWeight: FontWeight.w700,
            valueColor: scheme.error,
          ),
          const Divider(height: 20),
          _SummaryRow(
            label: AppStrings.of(context).text('aprInclCharges'),
            value: '${summary.aprPct.toStringAsFixed(2)}%',
            valueWeight: FontWeight.w700,
            valueColor: scheme.primary,
          ),
          _SummaryRow(
            label: AppStrings.of(context).text('irrAnnualised'),
            value: '${summary.irrPct.toStringAsFixed(2)}%',
          ),
          if (summary.nominalAprPct > 0)
            _SummaryRow(
              label: AppStrings.of(context).text('nominalAprX12'),
              value: '${summary.nominalAprPct.toStringAsFixed(2)}%',
            ),
          if (loan.rateKind == RateKind.flat) ...[
            const Divider(height: 20),
            _SummaryRow(
              label: AppStrings.of(context).text('equivalentReducingRate'),
              value: '${d.effectiveRatePct.toStringAsFixed(1)}%',
              valueWeight: FontWeight.w700,
              valueColor: scheme.primary,
            ),
          ],
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final FontWeight? valueWeight;
  final Color? valueColor;

  const _SummaryRow({
    required this.label,
    required this.value,
    this.valueWeight,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500)),
          Text(value,
              style: TextStyle(
                  color: valueColor ?? scheme.onSurface,
                  fontSize: 12.5,
                  fontWeight: valueWeight ?? FontWeight.w600)),
        ],
      ),
    );
  }
}

// ---------- prepayment history ----------

class _PrepaymentRow extends StatelessWidget {
  final LoanPrepayment p;
  const _PrepaymentRow({required this.p});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = p.amountMinor + p.chargesMinor + p.gstMinor;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(Icons.flash_on, size: 16, color: AppColors.success),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${AppDate.fmtDate(AppDate.parseKey(p.dateKey))} · '
                  '${p.mode == PrepayMode.reduceEmi ? 'lower EMI' : 'shorter tenure'}',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                if (p.chargesMinor + p.gstMinor > 0)
                  Text(
                    'incl. ${Money.inr(p.chargesMinor + p.gstMinor)} charges',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 10.5),
                  ),
              ],
            ),
          ),
          AmountText(
            total,
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: AppColors.success),
          ),
        ],
      ),
    );
  }
}

// ---------- how it is calculated ----------

/// Plain-language explanation of the engine, opened from the AppBar.
Future<void> _showHowCalculated(BuildContext context, LoanDetailData d) {
  final scheme = Theme.of(context).colorScheme;
  final loan = d.loan;
  final effective = d.effectiveRatePct;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          Text('How this is calculated',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          _InfoBlock(
            title: 'EMI',
            body: loan.rateKind == RateKind.flat
                ? 'Flat rate: interest is charged once on the full principal '
                    '(${Money.inr(loan.principalMinor)}) for the whole tenure, '
                    'then split evenly. Your ${loan.annualRatePct.toStringAsFixed(1)}% '
                    'flat loan is roughly ${effective.toStringAsFixed(1)}% '
                    'reducing — that is the honest comparison to other offers.'
                : 'Reducing balance: each month interest is charged only on '
                    'what you still owe. EMI = P × r × (1+r)ⁿ / ((1+r)ⁿ − 1), '
                    'where r is the monthly rate. The result is rounded '
                    'half-up to a whole rupee, bank style.',
          ),
          const SizedBox(height: 14),
          _InfoBlock(
            title: 'The final instalment',
            body: 'Every EMI has a principal part and an interest part. The '
                'last instalment is trimmed (or nudged up by at most ₹10) so '
                'the closing balance is exactly zero — no stray rupee left.',
          ),
          const SizedBox(height: 14),
          _InfoBlock(
            title: 'Prepayment',
            body: 'An extra principal payment is applied with the next EMI. '
                'Default: keep the EMI and finish earlier (less interest). '
                'Optional: keep the tenure and lower the EMI. Charges and GST '
                '(if any) are added to the cash paid today.',
          ),
          const SizedBox(height: 14),
          _InfoBlock(
            title: 'Payoff today',
            body: 'Outstanding principal + one month’s interest. A bank may '
                'also add a foreclosure charge; enter it in the prepay sheet '
                'to see the exact figure.',
          ),
          const SizedBox(height: 18),
          Text(
            'All amounts are shown in ₹ and rounded for display. The stored '
            'schedule keeps paise internally.',
            style: TextStyle(
                color: scheme.onSurfaceVariant, fontSize: 11.5, height: 1.4),
          ),
        ],
      ),
    ),
  );
}

class _InfoBlock extends StatelessWidget {
  final String title;
  final String body;
  const _InfoBlock({required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(body,
            style: TextStyle(
                color: scheme.onSurfaceVariant, fontSize: 12.5, height: 1.4)),
      ],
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
            label: Text(AppStrings.of(context).text('markPaid')),
          ),
        ],
      ),
    );
  }

  Future<void> _markPaid(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(loanRepoProvider);
    final seq = d.nextInstallment!.seq;
    final dueDate = AppDate.parseKey(d.nextInstallment!.dueDate);
    final today = DateTime.now();
    final isFuture = dueDate.isAfter(DateTime(today.year, today.month, today.day));

    if (isFuture) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Pay in advance?'),
          content: const Text(
              'This EMI is for a future date. Are you sure you want to mark it as paid now?'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirm')),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    await repo.markPaid(d.loan.id, seq, isDemo: d.loan.isDemo);
    showSnack(
      messenger,
      snack(
        'EMI #$seq paid',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await repo.undoMarkPaid(d.loan.id, seq);
            showSnack(messenger, snack('EMI #$seq unmarked'));
          },
        ),
      ),
    );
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
            child: Text(AppStrings.of(context).text('calculate'),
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
                if (paid &&
                    row.paidOn != null &&
                    row.paidOn!.compareTo(row.dueDate) < 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.success.withAlpha(24),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          'Paid in advance',
                          style: TextStyle(
                              color: AppColors.success,
                              fontSize: 10,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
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
  PrepayMode _mode = PrepayMode.reduceTenure;
  double _chargesPct = 0;

  /// Banks usually won't process a token prepayment; ₹1,000 is a safe floor.
  static const int _minPrepayMinor = 100000;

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
      dueDay: widget.d.loan.dueDay,
      mode: _mode,
      chargesPct: _chargesPct,
      gstPct: 18,
      minPrepayMinor: _minPrepayMinor,
    );
  }

  Future<void> _apply() async {
    final extra = Money.parse(_amountCtrl.text);
    final p = _preview();
    if (p == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(loanRepoProvider);
    final next = widget.d.nextInstallment;
    if (next == null) return;
    Navigator.of(context).pop();
    await repo.applyPrepay(
      widget.d.loan.id,
      extra,
      mode: _mode,
      chargesPct: _chargesPct,
      gstPct: 18,
      minPrepayMinor: _minPrepayMinor,
    );
    showSnack(
      messenger,
      snack(p.newOutstandingMinor == 0
          ? 'Loan foreclosed 🎉'
          : 'Prepayment applied to EMI #${next.seq}'),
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
              'Minimum ${Money.inr(_minPrepayMinor)}.',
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
              decoration: InputDecoration(
                labelText: 'Extra principal',
                prefixText: '₹ ',
                border: const OutlineInputBorder(),
                helperText:
                    'On top of the EMI · payoff today ${Money.inr(widget.d.payoffMinor)}',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Text('After the prepayment',
                style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            SegmentedButton<PrepayMode>(
              segments: const [
                ButtonSegment(
                  value: PrepayMode.reduceTenure,
                  label: Text('Shorter tenure'),
                  icon: Icon(Icons.timer_outlined, size: 16),
                ),
                ButtonSegment(
                  value: PrepayMode.reduceEmi,
                  label: Text('Lower EMI'),
                  icon: Icon(Icons.trending_down, size: 16),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final pct in const [0.0, 1.0, 2.0, 3.0])
                  ChoiceChip(
                    label: Text(pct == 0 ? 'No charges' : '${pct.toInt()}% + GST'),
                    selected: _chargesPct == pct,
                    onSelected: (_) => setState(() => _chargesPct = pct),
                  ),
              ],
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
                    if (_mode == PrepayMode.reduceEmi)
                      _Stat(label: 'New EMI', minor: p.newEmiMinor)
                    else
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
                    if (p.chargesMinor + p.gstMinor > 0) ...[
                      const SizedBox(height: 8),
                      _Stat(
                          label: 'Charges + GST',
                          minor: p.chargesMinor + p.gstMinor),
                    ],
                    const SizedBox(height: 8),
                    _Stat(label: 'Paid today', minor: p.totalOutflowMinor),
                    const SizedBox(height: 8),
                    _Stat(
                        label: 'Full payoff today',
                        minor: p.foreclosurePayoffMinor),
                  ],
                ),
              ),
            if (p == null && _amountCtrl.text.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Enter at least ${Money.inr(_minPrepayMinor)} to see the savings.',
                  style: TextStyle(color: scheme.error, fontSize: 12),
                ),
              ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: p == null ? null : _apply,
                child: Text(p != null && p.newOutstandingMinor == 0
                    ? 'Foreclose loan'
                    : 'Apply prepayment'),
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
