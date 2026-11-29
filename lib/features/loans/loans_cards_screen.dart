import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../../domain/models/card_math.dart';
import '../../domain/models/enums.dart';
import '../cards/card_detail_screen.dart';
import '../cards/card_editor_sheet.dart';
import '../cards/cards_providers.dart';
import 'loan_detail_screen.dart';
import 'loan_editor_sheet.dart';
import 'loans_providers.dart';

/// The Loans & Cards tab: EMI loans (Phase 5) + credit cards (Phase 6).
///
/// The header shows the total loan outstanding and the monthly EMI outflow;
/// loan cards open the full schedule, card rows open bills + statements.
class LoansCardsScreen extends ConsumerWidget {
  const LoansCardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(loansViewProvider);
    final cards = ref.watch(cardsViewProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Loans & Cards')),
      body: view.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load loans: $e',
                style: TextStyle(color: scheme.error)),
          ),
        ),
        data: (d) => _Body(d: d, cards: cards.asData?.value),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'Add loan',
        onPressed: () => LoanEditorSheet.show(context),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  final LoansViewData d;
  final CardsViewData? cards;
  const _Body({required this.d, this.cards});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final c = cards;
    if (d.isEmpty && (c == null || c.isEmpty)) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          const SizedBox(height: 24),
          EmptyState(
            emoji: '🏦',
            title: 'No loans tracked',
            message:
                'Add an EMI loan to see its full amortization schedule, '
                'track payments and find out how much a prepayment saves.',
            action: FilledButton.icon(
              onPressed: () => LoanEditorSheet.show(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add loan'),
            ),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _SummaryHeader(d: d),
        const SizedBox(height: 18),
        SectionHeader('Your loans',
            trailing: TextButton.icon(
              onPressed: () => LoanEditorSheet.show(context),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Add',
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            )),
        if (d.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('No loans yet — add one to track EMIs.',
                style:
                    TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5)),
          )
        else
          for (final card in d.loans) _LoanCard(card: card),
        const SizedBox(height: 14),
        SectionHeader('Your cards',
            trailing: TextButton.icon(
              onPressed: () => CardEditorSheet.show(context),
              icon: const Icon(Icons.add, size: 17),
              label: const Text('Add',
                  style: TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700)),
            )),
        if (c == null || c.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('No cards yet — track bills and utilization.',
                style:
                    TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5)),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Row(
              children: [
                Text('Owed ',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 12)),
                AmountText(c.totalOwedMinor,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800)),
                Text('  of  ',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 12)),
                AmountText(c.totalLimitMinor,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800)),
                Text('  limit',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 12)),
              ],
            ),
          ),
          for (final row in c.cards) _CardRow(row: row),
        ],
      ],
    );
  }
}

// ---------- header ----------

class _SummaryHeader extends StatelessWidget {
  final LoansViewData d;
  const _SummaryHeader({required this.d});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Total outstanding',
              style: TextStyle(
                  color: scheme.onPrimaryContainer,
                  fontSize: 12,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          AmountText(
            d.totalOutstandingMinor,
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.event_repeat_outlined,
                  size: 15, color: scheme.onPrimaryContainer),
              const SizedBox(width: 6),
              Text('Monthly EMI outflow ',
                  style: TextStyle(
                      color: scheme.onPrimaryContainer, fontSize: 12.5)),
              AmountText(
                d.monthlyEmiMinor,
                style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.surface.withAlpha(120),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${d.loans.length} active loan${d.loans.length == 1 ? '' : 's'}',
                  style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------- loan card ----------

class _LoanCard extends ConsumerWidget {
  final LoanCardData card;
  const _LoanCard({required this.card});

  String get _emoji => switch (card.loan.type) {
        LoanType.home => '🏠',
        LoanType.personal => '💼',
        LoanType.vehicle => '🚗',
        LoanType.education => '🎓',
        LoanType.gold => '🪙',
        LoanType.friend => '🤝',
        LoanType.other => '📄',
      };

  String get _typeLabel => switch (card.loan.type) {
        LoanType.home => 'Home loan',
        LoanType.personal => 'Personal loan',
        LoanType.vehicle => 'Vehicle loan',
        LoanType.education => 'Education loan',
        LoanType.gold => 'Gold loan',
        LoanType.friend => 'Friend / family',
        LoanType.other => 'Other loan',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final s = card.summary;
    final next = s.nextInstallment;

    // Next-due label; overdue rows are flagged red.
    String dueLabel = 'All EMIs paid';
    Color? dueColor;
    if (next != null) {
      final due = AppDate.parseKey(next.dueDate);
      final today = AppDate.civil(DateTime.now());
      if (due.isBefore(today)) {
        dueLabel = 'Overdue · ${AppDate.fmtDateShort(due)}';
        dueColor = AppColors.danger;
      } else if (due == today) {
        dueLabel = 'Due today · ${AppDate.fmtDateShort(due)}';
        dueColor = AppColors.warning;
      } else {
        dueLabel = 'Next EMI ${AppDate.fmtDateShort(due)}';
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => LoanDetailScreen(loanId: card.loan.id),
        )),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(_emoji, style: const TextStyle(fontSize: 17)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(card.loan.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          '$_typeLabel · ${card.loan.annualRatePct.toStringAsFixed(card.loan.annualRatePct == card.loan.annualRatePct.roundToDouble() ? 0 : 1)}% '
                          '${card.loan.rateKind == RateKind.reducing ? 'reducing' : 'flat'}'
                          ' · ${s.paidCount}/${s.totalCount} paid',
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Delete loan',
                    icon: Icon(Icons.delete_outline,
                        size: 20, color: scheme.onSurfaceVariant),
                    onPressed: () => _deleteWithUndo(context, ref, card),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 5,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      Container(color: scheme.surfaceContainerHighest),
                      FractionallySizedBox(
                        widthFactor: card.progress.clamp(0.02, 1.0),
                        child: Container(color: scheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('Outstanding ',
                      style: TextStyle(
                          color: scheme.onSurfaceVariant, fontSize: 12)),
                  AmountText(
                    s.outstandingMinor,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                  Icon(Icons.schedule, size: 13, color: dueColor ?? scheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(dueLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: dueColor ?? scheme.onSurfaceVariant,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        )),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _deleteWithUndo(
  BuildContext context,
  WidgetRef ref,
  LoanCardData card,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(loanRepoProvider);
  final loan = await repo.loanById(card.loan.id);
  if (loan == null) return; // already gone
  final rows = await repo.installmentsOnce(card.loan.id);

  await repo.deleteLoan(card.loan.id);
  showSnack(
    messenger,
    snack(
      '${card.loan.name} deleted',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          await repo.restoreLoan(loan, rows);
          showSnack(messenger, snack('Loan restored'));
        },
      ),
    ),
  );
}

// ---------- card row (Phase 6) ----------

class _CardRow extends ConsumerWidget {
  final CardRowData row;
  const _CardRow({required this.row});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final card = row.card;

    final util = CardMath.utilization(row.utilization);
    final utilColor = switch (util) {
      CardUtilization.healthy => AppColors.success,
      CardUtilization.watch => AppColors.warning,
      CardUtilization.high => AppColors.danger,
    };

    // Bill pill: overdue / due-today / due-soon / up to date.
    final bill = row.openBill;
    String pillLabel;
    Color? pillColor;
    int? pillAmount;
    if (bill == null) {
      pillLabel = 'Paid ✓';
      pillColor = AppColors.success;
    } else {
      final due = AppDate.parseKey(bill.dueDate);
      final today = AppDate.civil(DateTime.now());
      final remaining = bill.totalDueMinor - bill.paidAmountMinor;
      pillAmount = remaining;
      if (bill.paidAmountMinor > 0) {
        pillLabel = 'Partial · ${AppDate.fmtDateShort(due)}';
        pillColor = AppColors.warning;
      } else if (due.isBefore(today)) {
        pillLabel = 'Bill · overdue ${AppDate.fmtDateShort(due)}';
        pillColor = AppColors.danger;
      } else if (due.isAtSameMomentAs(today)) {
        pillLabel = 'Bill · due today';
        pillColor = AppColors.warning;
      } else if (due.difference(today).inDays <= 7) {
        pillLabel = 'Bill · ${AppDate.fmtDateShort(due)}';
        pillColor = AppColors.warning;
      } else {
        pillLabel = 'Bill · ${AppDate.fmtDateShort(due)}';
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => CardDetailScreen(cardId: card.id),
        )),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Color(card.colorValue).withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Text('💳', style: TextStyle(fontSize: 17)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(card.nickname,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 14, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          '${card.bank} ·•• ${card.last4} · limit',
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Delete card',
                    icon: Icon(Icons.delete_outline,
                        size: 20, color: scheme.onSurfaceVariant),
                    onPressed: () => _deleteCardWithUndo(context, ref, row),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 5,
                  width: double.infinity,
                  child: Stack(
                    children: [
                      Container(color: scheme.surfaceContainerHighest),
                      FractionallySizedBox(
                        widthFactor: row.utilization.clamp(0.02, 1.0),
                        child: Container(color: utilColor),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('Owed ',
                      style: TextStyle(
                          color: scheme.onSurfaceVariant, fontSize: 12)),
                  AmountText(
                    row.owedMinor,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  Text(' (${(row.utilization * 100).round()}% used)',
                      style: TextStyle(
                          color: scheme.onSurfaceVariant, fontSize: 11)),
                  const Spacer(),
                  Icon(Icons.event_outlined,
                      size: 13, color: pillColor ?? scheme.onSurfaceVariant),
                  const SizedBox(width: 4),
                  if (pillAmount != null) ...[
                    AmountText(
                      pillAmount,
                      withSymbol: false,
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: pillColor),
                    ),
                    const SizedBox(width: 3),
                  ],
                  Flexible(
                    child: Text(pillLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: pillColor ?? scheme.onSurfaceVariant,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        )),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _deleteCardWithUndo(
  BuildContext context,
  WidgetRef ref,
  CardRowData row,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(cardRepoProvider);
  final card = await repo.cardById(row.card.id);
  if (card == null) return; // already gone
  final statements = await repo.statementsOnce(card.id);

  await repo.deleteCard(card.id);
  showSnack(
    messenger,
    snack(
      '${card.nickname} deleted',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          await repo.restoreCard(card, statements);
          showSnack(messenger, snack('Card restored'));
        },
      ),
    ),
  );
}
