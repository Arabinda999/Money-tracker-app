import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import 'card_editor_sheet.dart';
import 'cards_providers.dart';
import '../reminders/reminder_editor_sheet.dart';

/// Phase 6: one credit card's bill, utilization and statement history.
/// Statements are generated from the card account's transactions and
/// settled by bill payments (transfers into the card).
class CardDetailScreen extends ConsumerWidget {
  final int cardId;
  const CardDetailScreen({super.key, required this.cardId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(cardDetailProvider(cardId));
    final scheme = Theme.of(context).colorScheme;
    final detail = view.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.of(context).text('navCards')),
        actions: [
          if (detail != null && detail.card.annualFeeMinor > 0 &&
              detail.card.feeRenewalDate != null)
            IconButton(
              tooltip: 'Add annual fee reminder',
              icon: const Icon(Icons.alarm_add_outlined, size: 21),
              onPressed: () => ReminderEditorSheet.show(
                context,
                initialDate: AppDate.parseKey(detail.card.feeRenewalDate!),
                linkType: 'card',
                linkId: detail.card.id,
                initialTitle: '${detail.card.nickname} annual fee',
                initialAmount: detail.card.annualFeeMinor,
              ),
            ),
          if (detail != null)
            IconButton(
              tooltip: 'Add to Reminder',
              icon: const Icon(Icons.alarm_add_outlined, size: 21),
              onPressed: () => ReminderEditorSheet.show(
                context,
                initialDate: AppDate.parseKey(detail.nextStatementKey),
                linkType: 'card',
                linkId: detail.card.id,
              ),
            ),
          if (detail != null)
            IconButton(
              tooltip: 'Edit card',
              icon: const Icon(Icons.edit_outlined, size: 21),
              onPressed: () =>
                  CardEditorSheet.show(context, editing: detail.card),
            ),
        ],
      ),
      body: view.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Text(AppStrings.of(context).text('couldNotLoadCard'),
              style: TextStyle(color: scheme.error)),
        ),
        data: (d) {
          if (d == null) {
            return EmptyState(
              emoji: '🤷',
              title: AppStrings.of(context).text('cardNotFound'),
              message: AppStrings.of(context).text('cardDeleted'),
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _Header(d: d),
              const SizedBox(height: 14),
              _BillCard(d: d),
              const SizedBox(height: 10),
              _CycleCard(d: d),
              const SizedBox(height: 16),
              if (d.cycleTxns.isNotEmpty) ...[
                SectionHeader(AppStrings.of(context).text('thisCycle'),
                    trailing: Text(
                        'since ${AppDate.fmtDateShort(AppDate.parseKey(d.cycleStartKey))}',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 12))),
                for (final (tx, cat) in d.cycleTxns.take(12)) _TxnRow(tx: tx, cat: cat),
                const SizedBox(height: 8),
              ],
              if (d.statements.isNotEmpty) ...[
                SectionHeader(AppStrings.of(context).text('pastStatements'),
                    trailing: Text('${d.statements.length} cycles',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 12))),
                for (final s in d.statements.reversed) _StatementRow(row: s),
              ],
            ],
          );
        },
      ),
    );
  }
}

// ---------- header ----------

class _Header extends StatelessWidget {
  final CardDetailData d;
  const _Header({required this.d});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final card = d.card;
    final hasAnnualFee = card.annualFeeMinor > 0;
    final feeRenewalDate = card.feeRenewalDate != null
        ? AppDate.parseKey(card.feeRenewalDate!)
        : null;
    final today = AppDate.civil(DateTime.now());
    final feeDueSoon = hasAnnualFee && feeRenewalDate != null
        ? feeRenewalDate.difference(today).inDays <= 30 &&
            !feeRenewalDate.isBefore(today)
        : false;
    final feeOverdue = hasAnnualFee && feeRenewalDate != null
        ? feeRenewalDate.isBefore(today)
        : false;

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
          Row(
            children: [
              ProgressRing(
                fraction: d.utilization,
                size: 84,
                stroke: 10,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${card.nickname} ·•• ${card.last4}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      '${card.bank} · limit',
                      style: TextStyle(
                          color: scheme.onPrimaryContainer, fontSize: 12),
                    ),
                    AmountText(
                      card.limitMinor,
                      style: TextStyle(
                          color: scheme.onPrimaryContainer,
                          fontSize: 13,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text('You owe',
                        style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    AmountText(
                      d.owedMinor,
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
          if (hasAnnualFee) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: feeOverdue
                    ? AppColors.danger.withAlpha(30)
                    : feeDueSoon
                        ? AppColors.warning.withAlpha(30)
                        : scheme.surfaceContainerHigh.withAlpha(150),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: feeOverdue
                      ? AppColors.danger.withAlpha(120)
                      : feeDueSoon
                          ? AppColors.warning.withAlpha(120)
                          : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.receipt_long_outlined,
                    size: 20,
                    color: feeOverdue
                        ? AppColors.danger
                        : feeDueSoon
                            ? AppColors.warning
                            : scheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Annual fee (incl. 18% GST)',
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AmountText(
                          card.annualFeeMinor,
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (feeRenewalDate != null) ...[
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          feeOverdue
                              ? 'Was due'
                              : feeDueSoon
                                  ? 'Due soon'
                                  : 'Renewal',
                          style: TextStyle(
                            color: feeOverdue
                                ? AppColors.danger
                                : feeDueSoon
                                    ? AppColors.warning
                                    : scheme.onPrimaryContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          AppDate.fmtDate(feeRenewalDate),
                          style: TextStyle(
                            color: feeOverdue
                                ? AppColors.danger
                                : feeDueSoon
                                    ? AppColors.warning
                                    : scheme.onPrimaryContainer,
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- bill ----------

class _BillCard extends ConsumerWidget {
  final CardDetailData d;
  const _BillCard({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final bill = d.openBill;

    if (bill == null) {
      final next = AppDate.parseKey(d.nextStatementKey);
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.success.withAlpha(20),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(Icons.check_circle_outline, color: AppColors.success),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('All bills paid',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w700)),
                  Text(
                    'Next statement ${AppDate.fmtDate(next)}',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final due = AppDate.parseKey(bill.dueDate);
    final today = AppDate.civil(DateTime.now());
    final overdue = due.isBefore(today);
    final dueSoon =
        !overdue && due.difference(today).inDays <= 7;
    final dueColor = overdue
        ? AppColors.danger
        : dueSoon
            ? AppColors.warning
            : scheme.onSurfaceVariant;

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
                Text(
                    'Statement ${AppDate.fmtDateShort(AppDate.parseKey(bill.statementDate))}',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                AmountText(
                  bill.totalDueMinor - bill.paidAmountMinor,
                  style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4),
                ),
                if (bill.paidAmountMinor > 0)
                  Text(
                      '${Money.inr(bill.paidAmountMinor)} already paid',
                      style: TextStyle(
                          color: AppColors.success,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  'Min ${Money.inr(bill.minDueMinor)} · '
                  '${overdue ? 'was due' : 'due'} ${AppDate.fmtDateShort(due)}',
                  style: TextStyle(
                    color: dueColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: () => PayBillSheet.show(context, d),
            icon: const Icon(Icons.payment_outlined, size: 18),
            label: Text(AppStrings.of(context).text('payBill')),
          ),
        ],
      ),
    );
  }
}

// ---------- current cycle ----------

class _CycleCard extends StatelessWidget {
  final CardDetailData d;
  const _CycleCard({required this.d});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final start = AppDate.parseKey(d.cycleStartKey);
    final next = AppDate.parseKey(d.nextStatementKey);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text('🛍️', style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('This cycle so far',
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w700)),
                Text(
                  '${AppDate.fmtDateShort(start)} – ${AppDate.fmtDateShort(next)}'
                  ' · statement on the ${d.card.statementDay}',
                  style: TextStyle(
                      color: scheme.onSurfaceVariant, fontSize: 11.5),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AmountText(
            d.currentCycleSpendMinor,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

// ---------- cycle transactions ----------

class _TxnRow extends StatelessWidget {
  final Transaction tx;
  final Category? cat;
  const _TxnRow({required this.tx, required this.cat});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPayment =
        tx.kind == TxKind.transfer && tx.toAccountId != null;
    final isRefund = tx.kind == TxKind.income;
    final credit = isPayment || isRefund;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              credit ? '💸' : (cat?.emoji ?? '🧾'),
              style: const TextStyle(fontSize: 15),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tx.note ?? (isPayment ? 'Bill payment' : (cat?.name ?? 'Spend')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${isPayment ? 'Payment · ' : ''}${AppDate.fmtDateShort(AppDate.parseKey(tx.dateKey))}',
                  style: TextStyle(
                      color: scheme.onSurfaceVariant, fontSize: 10.5),
                ),
              ],
            ),
          ),
          AmountText(
            tx.amountMinor,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: credit ? AppColors.success : null,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- statements ----------

class _StatementRow extends StatelessWidget {
  final CardStatement row;
  const _StatementRow({required this.row});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final due = AppDate.parseKey(row.dueDate);
    final overdue = !row.isPaid && due.isBefore(AppDate.civil(DateTime.now()));
    final statusText = row.isPaid
        ? 'Paid ✓'
        : row.paidAmountMinor > 0
            ? 'Partial'
            : overdue
                ? 'Overdue'
                : 'Due ${AppDate.fmtDateShort(due)}';
    final statusColor = row.isPaid
        ? AppColors.success
        : overdue
            ? AppColors.danger
            : row.paidAmountMinor > 0
                ? AppColors.warning
                : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${AppDate.fmtDateShort(AppDate.parseKey(row.cycleStart))} – '
                  '${AppDate.fmtDateShort(AppDate.parseKey(row.cycleEnd))}',
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    Text('due ',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 10.5)),
                    Text(AppDate.fmtDateShort(due),
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 10.5)),
                    if (row.minDueMinor > 0) ...[
                      const SizedBox(width: 8),
                      Text('min ',
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 10.5)),
                      AmountText(row.minDueMinor,
                          withSymbol: false,
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, fontSize: 10.5)),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(statusText,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: statusColor)),
          const SizedBox(width: 10),
          AmountText(
            row.totalDueMinor,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: row.isPaid ? statusColor : null),
          ),
        ],
      ),
    );
  }
}

// ---------- pay bill sheet ----------

/// Full / minimum / custom amount, paid from any account. Creates a
/// transfer into the card account and settles the oldest open bill.
class PayBillSheet extends ConsumerStatefulWidget {
  final CardDetailData d;
  const PayBillSheet({super.key, required this.d});

  static Future<void> show(BuildContext context, CardDetailData d) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => PayBillSheet(d: d),
    );
  }

  @override
  ConsumerState<PayBillSheet> createState() => _PayBillSheetState();
}

class _PayBillSheetState extends ConsumerState<PayBillSheet> {
  late final TextEditingController _amountCtrl = TextEditingController(
    text: widget.d.openBill == null
        ? ''
        : ((widget.d.openBill!.totalDueMinor - widget.d.openBill!.paidAmountMinor) ~/
                100)
            .toString(),
  );
  int? _fromAccountId;
  String? _error;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  int get _remainingDue => widget.d.openBill == null
      ? 0
      : widget.d.openBill!.totalDueMinor - widget.d.openBill!.paidAmountMinor;

  Future<void> _pay() async {
    final amount = Money.parse(_amountCtrl.text);
    if (amount <= 0) {
      setState(() => _error = 'Enter an amount');
      return;
    }
    final from = _fromAccountId ?? _defaultFrom();
    if (from == null) {
      setState(() => _error = 'Pick the account to pay from');
      return;
    }
    setState(() => _error = null);
    final messenger = ScaffoldMessenger.of(context);
    final repo = ref.read(cardRepoProvider);
    Navigator.of(context).pop();
    await repo.payBill(widget.d.card, amount, from);
    showSnack(messenger, snack('Bill payment recorded'));
  }

  int? _defaultFrom() {
    final accounts = ref.read(accountsOnceProvider).value;
    if (accounts == null || accounts.isEmpty) return null;
    for (final a in accounts) {
      if (a.type == AccountType.bank || a.type == AccountType.upi) return a.id;
    }
    return accounts.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accounts = ref.watch(accountsOnceProvider).value ?? const <Account>[];
    final amount = Money.parse(_amountCtrl.text);
    final owedAfter = (widget.d.owedMinor - amount).clamp(0, 1 << 40);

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
                  child: Text('Pay bill',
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
              widget.d.openBill == null
                  ? 'No open bill — pay any amount toward the card.'
                  : 'Statement of ${Money.inr(widget.d.openBill!.totalDueMinor)} · '
                      'due ${AppDate.fmtDateShort(AppDate.parseKey(widget.d.openBill!.dueDate))}.',
              style: TextStyle(
                  color: scheme.onSurfaceVariant, fontSize: 12, height: 1.35),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.d.openBill != null) ...[
                  ActionChip(
                    label: Text('Full ${Money.inr(_remainingDue)}'),
                    onPressed: () => setState(() => _amountCtrl.text =
                        (_remainingDue ~/ 100).toString()),
                  ),
                  if (widget.d.openBill!.minDueMinor > 0 &&
                      widget.d.openBill!.minDueMinor < _remainingDue)
                    ActionChip(
                      label:
                          Text('Min ${Money.inr(widget.d.openBill!.minDueMinor)}'),
                      onPressed: () => setState(() => _amountCtrl.text =
                          (widget.d.openBill!.minDueMinor ~/ 100).toString()),
                    ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _fromAccountId ?? _defaultFrom(),
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pay from account',
                border: OutlineInputBorder(),
              ),
              items: [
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
              onChanged: (v) => setState(() => _fromAccountId = v),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.success.withAlpha(22),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Card owed after payment',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                  ),
                  AmountText(
                    owedAfter,
                    style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.success),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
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
                key: const Key('card-paybill-apply'),
                onPressed: _pay,
                child: Text(AppStrings.of(context).text('payBill')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
