import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../doc_import/doc_models.dart';
import '../doc_import/doc_scan_sheet.dart';

import '../../core/formatting/app_date.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/entity_badge.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../domain/models/card_math.dart';
import '../../domain/models/enums.dart';
import '../cards/card_detail_screen.dart';
import '../cards/card_editor_sheet.dart';
import '../cards/cards_providers.dart';
import 'loan_delete_flow.dart';
import 'loan_detail_screen.dart';
import 'loan_editor_sheet.dart';
import 'loan_scan_create_flow.dart';
import 'loans_providers.dart';
import 'person_ledger_sheet.dart';

/// The Loans & Cards tab: EMI loans (Phase 5) + credit cards (Phase 6).
///
/// Split into two top-level tabs under a single destination:
/// - **Loans**: outstanding summary, EMI loan cards and the money lent/borrowed
///   ledger.
/// - **Cards**: owed/limit strip and credit card rows.
///
/// Loan cards open the full schedule; card rows open bills + statements. Both
/// tabs share one chooser FAB so the primary add action is unambiguous even
/// when both sections are empty.
class LoansCardsScreen extends ConsumerWidget {
  const LoansCardsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(loansViewProvider);
    final cards = ref.watch(cardsViewProvider);
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);

    return DefaultTabController(
      length: 2,
      animationDuration: AppMotion.maybe(context, AppMotion.standard),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Loans & Cards'),
          bottom: TabBar(
            tabs: [
              Tab(text: s.navLoans),
              Tab(text: s.navCards),
            ],
          ),
        ),
        body: view.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load loans: $e',
                  style: TextStyle(color: scheme.error)),
            ),
          ),
          data: (d) => TabBarView(
            children: [
              _LoansTab(d: d),
              _CardsTab(cards: cards.asData?.value),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'Add loan, card or money lent/borrowed',
          onPressed: () => _showAddChooser(context),
          child: const Icon(Icons.add),
        ),
      ),
    );
  }
}

enum _AddChoice { scanLoan, loan, card, lent, borrowed }

/// One FAB, five destinations. Keeps the tab's primary action unambiguous
/// even when both the loans and cards sections are empty.
Future<void> _showAddChooser(BuildContext context) async {
  final choice = await showModalBottomSheet<_AddChoice>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          ListTile(
            key: const Key('scan-loan-document'),
            leading: const Icon(Icons.document_scanner_outlined),
            title: const Text('Scan loan document'),
            subtitle: const Text('Extract loan details from a PDF or photo'),
            onTap: () => Navigator.pop(sheetContext, _AddChoice.scanLoan),
          ),
          ListTile(
            leading: const Icon(Icons.account_balance_outlined),
            title: const Text('Loan'),
            subtitle: const Text('EMI loan with amortization schedule'),
            onTap: () => Navigator.pop(sheetContext, _AddChoice.loan),
          ),
          ListTile(
            leading: const Icon(Icons.credit_card_outlined),
            title: const Text('Credit card'),
            subtitle: const Text('Bills, due dates and utilization'),
            onTap: () => Navigator.pop(sheetContext, _AddChoice.card),
          ),
          ListTile(
            leading: const Icon(Icons.call_made_rounded),
            title: const Text('Money lent'),
            subtitle: const Text('Someone owes you'),
            onTap: () => Navigator.pop(sheetContext, _AddChoice.lent),
          ),
          ListTile(
            leading: const Icon(Icons.call_received_rounded),
            title: const Text('Money borrowed'),
            subtitle: const Text('You owe someone'),
            onTap: () => Navigator.pop(sheetContext, _AddChoice.borrowed),
          ),
          const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  switch (choice) {
    case _AddChoice.scanLoan:
      await DocumentScanSheet.show(
        context,
        target: DocTarget.loan,
        onConfirmed: (outcome) => handleLoanScanOutcome(context, outcome),
      );
    case _AddChoice.loan:
      await LoanEditorSheet.show(context);
    case _AddChoice.card:
      await CardEditorSheet.show(context);
    case _AddChoice.lent:
      await PersonLedgerSheet.show(context, direction: LedgerDirection.lent);
    case _AddChoice.borrowed:
      await PersonLedgerSheet.show(context,
          direction: LedgerDirection.borrowed);
  }
}

class _LoansTab extends ConsumerWidget {
  final LoansViewData d;
  const _LoansTab({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(personLedgerProvider).asData?.value ?? const [];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        _SummaryHeader(d: d),
        const SizedBox(height: 18),
        // The FAB's chooser is the single primary add action on this screen:
        // section headers and empty states carry guidance, not extra buttons.
        const SectionHeader('Your loans'),
        if (d.isEmpty)
          const _SectionEmpty(
            emoji: '🏦',
            title: 'No loans tracked',
            message:
                'Add an EMI loan to see its full amortization schedule, track '
                'payments and find out how much a prepayment saves.',
          )
        else
          for (final card in d.loans) _LoanCard(card: card),
        if (ledger.isNotEmpty) ...[
          const SizedBox(height: 14),
          const SectionHeader('Money lent & borrowed'),
          for (final entry in ledger) _LedgerRow(entry: entry),
        ],
      ],
    );
  }
}

class _CardsTab extends StatelessWidget {
  final CardsViewData? cards;
  const _CardsTab({this.cards});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = cards;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        const SectionHeader('Your cards'),
        if (c == null || c.isEmpty)
          const _SectionEmpty(
            emoji: '💳',
            title: 'No cards yet',
            message: 'Add a credit card to track bills, due dates and '
                'utilization.',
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

/// Compact empty state used inside a section, so both "Your loans" and
/// "Your cards" can explain themselves. Adding happens through the screen's
/// single FAB, never through a second button here.
class _SectionEmpty extends StatelessWidget {
  final String emoji;
  final String title;
  final String message;

  const _SectionEmpty({
    required this.emoji,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              EmojiIcon(emoji, size: 20, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
        ],
      ),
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
    final strings = AppStrings.of(context);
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
              // Label + amount scale down rather than overflow when the phone
              // is narrow or the EMI is large.
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Monthly EMI outflow ',
                          style: TextStyle(
                              color: scheme.onPrimaryContainer,
                              fontSize: 12.5)),
                      AmountText(
                        d.monthlyEmiMinor,
                        style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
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
          if (d.incompleteCount > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.warning_amber_rounded,
                    size: 15, color: scheme.onPrimaryContainer),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    strings
                        .text('loanIncompleteEmiWarning')
                        .replaceAll('{count}', '${d.incompleteCount}'),
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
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
    final strings = AppStrings.of(context);
    final sum = card.summary;
    final next = sum.nextInstallment;

    // Next-due label; broken loans never claim "All EMIs paid".
    String dueLabel;
    Color? dueColor;
    if (sum.incomplete) {
      dueLabel = strings.text('loanScheduleIncomplete');
      dueColor = AppColors.warning;
    } else if (next != null) {
      final due = AppDate.parseKey(next.dueDate);
      final today = AppDate.civil(DateTime.now());
      if (due.isBefore(today)) {
        dueLabel = '${strings.text('loanOverdue')} · ${AppDate.fmtDateShort(due)}';
        dueColor = AppColors.danger;
      } else if (due == today) {
        dueLabel = '${strings.text('loanDueToday')} · ${AppDate.fmtDateShort(due)}';
        dueColor = AppColors.warning;
      } else {
        dueLabel = '${strings.text('loanNextEmi')} ${AppDate.fmtDateShort(due)}';
      }
    } else {
      dueLabel = strings.text('loanAllEmisPaid');
    }

    void requestDelete() {
      HapticFeedback.selectionClick();
      confirmAndDeleteLoan(
        context,
        ref,
        loanId: card.loan.id,
        loanName: card.loan.name,
      );
    }

    return Dismissible(
      key: ValueKey('loan-dismiss-${card.loan.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(Icons.delete_outline_rounded, color: scheme.onErrorContainer),
      ),
      confirmDismiss: (_) async {
        await confirmAndDeleteLoan(
          context,
          ref,
          loanId: card.loan.id,
          loanName: card.loan.name,
        );
        // The stream removes the card after deletion; never let Dismissible
        // also animate a stale row out.
        return false;
      },
      child: Container(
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
        onLongPress: requestDelete,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  EntityBadge(
                    emoji: _emoji,
                    label: card.loan.name,
                    colorValue: 0,
                    seed: card.loan.type.index + 1,
                    size: 40,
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
                          ' · ${sum.paidCount}/${sum.totalCount} paid',
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Semantics(
                    button: true,
                    label: strings
                        .text('loanDeleteTooltip')
                        .replaceAll('{name}', card.loan.name),
                    child: IconButton(
                      tooltip: strings.text('loanDeleteTooltip'),
                      constraints:
                          const BoxConstraints.tightFor(width: 48, height: 48),
                      icon: Icon(Icons.delete_outline,
                          size: 20, color: scheme.onSurfaceVariant),
                      onPressed: requestDelete,
                    ),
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
                        widthFactor: card.progress <= 0
                            ? 0
                            : card.progress.clamp(0.02, 1.0),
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
                    sum.outstandingMinor,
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
      ),
    );
  }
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
                  EntityBadge(
                    emoji: '💳',
                    label: card.nickname,
                    colorValue: card.colorValue,
                    seed: card.id,
                    size: 40,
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

// ---------- money lent / borrowed ----------

class _LedgerRow extends ConsumerWidget {
  final PersonLedgerData entry;
  const _LedgerRow({required this.entry});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final lent = entry.direction == LedgerDirection.lent;
    final color = lent ? palette.success : AppColors.danger;
    final label = lent ? 'Lent' : 'Borrowed';
    final note = entry.note;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      // Custom row instead of ListTile: a trailing Row with amount + button
      // overflowed on 360 dp phones and squeezed the name to a few letters.
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                lent ? Icons.call_made_rounded : Icons.call_received_rounded,
                color: color,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.personName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$label · ${AppDate.fmtDate(AppDate.parseKey(entry.dateKey))}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (note != null && note.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      note,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.3,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 6),
                  child: AmountText(
                    entry.amountMinor,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Delete entry',
                  visualDensity: VisualDensity.compact,
                  iconSize: 20,
                  icon: Icon(Icons.delete_outline,
                      color: scheme.onSurfaceVariant),
                  onPressed: () => _delete(context, ref),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final db = ref.read(dbProvider);
    await (db.delete(db.personLedger)
          ..where((t) => t.id.equals(entry.id)))
        .go();
    showSnack(
      messenger,
      snack(
        '${entry.personName} entry removed',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await db.into(db.personLedger).insert(entry.toCompanion(false));
          },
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
