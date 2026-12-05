import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../quick_entry/quick_entry_providers.dart';
import '../quick_entry/quick_entry_sheet.dart';
import 'tx_providers.dart';

/// Honest paging summary: "Showing X of Y entries" whenever more exist.
class _PagingSummary extends ConsumerWidget {
  const _PagingSummary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(txTotalCountProvider);
    final page = ref.watch(txPageProvider);
    final scheme = Theme.of(context).colorScheme;

    return total.maybeWhen(
      data: (count) {
        final shown = (page * TxPageController.pageSize).clamp(0, count);
        if (count <= TxPageController.pageSize) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
          child: Row(
            children: [
              Icon(Icons.format_list_numbered_rounded,
                  size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                'Showing $shown of $count entries',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

/// Load-more control for the cumulative, paginated list.
class _LoadMoreButton extends ConsumerWidget {
  const _LoadMoreButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(txTotalCountProvider);
    final page = ref.watch(txPageProvider);
    final hasMore = total.maybeWhen(
      data: (count) => page * TxPageController.pageSize < count,
      orElse: () => false,
    );

    if (!hasMore) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () => ref.read(txPageProvider.notifier).loadMore(),
          icon: const Icon(Icons.expand_more_rounded, size: 18),
          label: const Text('Load more'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
  }
}

/// All entries, one list: searchable, filterable, day-grouped, with swipe
/// actions (right = duplicate, left = delete) + a per-row overflow menu for
/// accessibility, and undo on every mutation.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watching the query keeps the clear button in sync with the field.
    ref.watch(txQueryProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Transactions')),
      body: Column(
        children: [
          // Sticky search: pinned above the scrolling list, not in an AppBar
          // toggle, so it stays available while you browse.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              textInputAction: TextInputAction.search,
              onChanged: (q) => ref.read(txQueryProvider.notifier).set(q),
              decoration: InputDecoration(
                hintText: 'Search note, category, account…',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: _searchCtrl.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          ref.read(txQueryProvider.notifier).set('');
                          setState(() {});
                        },
                      ),
                isDense: true,
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const _FilterBar(),
          const _PagingSummary(),
          Expanded(
            child: ref.watch(txListProvider).when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error: $e')),
                  data: (rows) {
                    if (rows.isEmpty) {
                      return const EmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: 'Nothing here yet',
                        message:
                            'Every entry you make shows up in this list — newest first.',
                      );
                    }
                    return Column(
                      children: [
                        Expanded(child: _TxList(rows: rows)),
                        const _LoadMoreButton(),
                      ],
                    );
                  },
                ),
          ),
        ],
      ),
    );
  }
}

// ============================= filter bar =============================

class _FilterBar extends ConsumerWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(txFiltersProvider);
    final accounts = (ref.watch(accountsProvider).value ?? const <Account>[])
        .where((a) => !a.isArchived)
        .toList();
    final scheme = Theme.of(context).colorScheme;

    Widget label(String text, {VoidCallback? onTap, required bool active}) {
      final chip = GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? scheme.secondaryContainer
                : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            border: active
                ? Border.all(color: scheme.secondary.withValues(alpha: 0.5))
                : null,
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: active
                  ? scheme.onSecondaryContainer
                  : scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
      return Semantics(
        button: true,
        selected: active,
        label: text,
        child: chip,
      );
    }

    Widget kindChip(String text, TxKind? kind) => label(
          text,
          active: f.kind == kind,
          onTap: () => ref.read(txFiltersProvider.notifier).setKind(kind),
        );

    Future<void> pickCustomRange() async {
      final initialStart = f.customStart ?? DateTime.now().subtract(const Duration(days: 30));
      final initialEnd = f.customEnd ?? DateTime.now();
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(DateTime.now().year + 1, 12, 31),
        initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
        builder: (context, child) => Theme(
          data: Theme.of(context).copyWith(
            colorScheme: scheme.copyWith(
              primary: scheme.secondary,
              onPrimary: scheme.onSecondary,
            ),
          ),
          child: child!,
        ),
      );
      if (picked != null) {
        ref.read(txFiltersProvider.notifier).setPeriod(
          TxPeriod.custom,
          start: picked.start,
          end: picked.end,
        );
      }
    }

    String customLabel() {
      if (f.customStart != null && f.customEnd != null) {
        return '${AppDate.fmtDate(f.customStart!)} – ${AppDate.fmtDate(f.customEnd!)}';
      }
      return 'Custom';
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          kindChip('All', null),
          const SizedBox(width: 8),
          kindChip('Spend', TxKind.expense),
          const SizedBox(width: 8),
          kindChip('Income', TxKind.income),
          const SizedBox(width: 8),
          kindChip('Move', TxKind.transfer),
          const SizedBox(width: 12),
          Container(width: 1, color: scheme.outlineVariant),
          const SizedBox(width: 12),
          label(
            'This month',
            active: f.period == TxPeriod.thisMonth,
            onTap: () => ref
                .read(txFiltersProvider.notifier)
                .setPeriod(TxPeriod.thisMonth),
          ),
          const SizedBox(width: 8),
          label(
            'Last month',
            active: f.period == TxPeriod.lastMonth,
            onTap: () => ref
                .read(txFiltersProvider.notifier)
                .setPeriod(TxPeriod.lastMonth),
          ),
          const SizedBox(width: 8),
          label(
            'This week',
            active: f.period == TxPeriod.week,
            onTap: () =>
                ref.read(txFiltersProvider.notifier).setPeriod(TxPeriod.week),
          ),
          const SizedBox(width: 8),
          label(
            'All time',
            active: f.period == TxPeriod.all,
            onTap: () =>
                ref.read(txFiltersProvider.notifier).setPeriod(TxPeriod.all),
          ),
          const SizedBox(width: 8),
          label(
            customLabel(),
            active: f.period == TxPeriod.custom,
            onTap: pickCustomRange,
          ),
          for (final a in accounts) ...[
            const SizedBox(width: 12),
            Container(width: 1, color: scheme.outlineVariant),
            const SizedBox(width: 12),
            Semantics(
              button: true,
              selected: f.accountIds.contains(a.id),
              label: 'Account ${a.name}',
              child: GestureDetector(
                onTap: () =>
                    ref.read(txFiltersProvider.notifier).toggleAccount(a.id),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: f.accountIds.contains(a.id)
                        ? scheme.secondaryContainer
                        : scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(18),
                    border: f.accountIds.contains(a.id)
                        ? Border.all(
                            color: scheme.secondary.withValues(alpha: 0.5))
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(a.emoji, style: const TextStyle(fontSize: 13)),
                      const SizedBox(width: 5),
                      Text(
                        a.name,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: f.accountIds.contains(a.id)
                              ? scheme.onSecondaryContainer
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ============================= list =============================

class _TxList extends ConsumerStatefulWidget {
  final List<TxWithRefs> rows;
  const _TxList({required this.rows});

  @override
  ConsumerState<_TxList> createState() => _TxListState();
}

class _TxListState extends ConsumerState<_TxList> {
  final Set<int> _hidden = {};

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final rows =
        widget.rows.where((r) => !_hidden.contains(r.tx.id)).toList();

    // Day groups in newest-first order.
    final groups = <String, List<TxWithRefs>>{};
    for (final r in rows) {
      groups.putIfAbsent(r.tx.dateKey, () => []).add(r);
    }

    final today = AppDate.dateKey(DateTime.now());
    final yesterday =
        AppDate.dateKey(DateTime.now().subtract(const Duration(days: 1)));
    final todayIn = AppDate.dateKey(DateTime.now().add(const Duration(days: 1)));

    // Flatten into (header?, row?) pairs.
    final items = <_ListItem>[];
    var income = 0, expense = 0;
    for (final r in rows) {
      if (r.tx.kind == TxKind.income) income += r.tx.amountMinor;
      if (r.tx.kind == TxKind.expense) expense += r.tx.amountMinor;
    }
    for (final e in groups.entries) {
      final key = e.key;
      final label = key == today
          ? 'Today'
          : key == yesterday
              ? 'Yesterday'
              : key == todayIn
                  ? 'Tomorrow'
                  : AppDate.fmtDate(AppDate.parseKey(key));
      items.add(_ListItem.header(label));
      for (final r in e.value) {
        items.add(_ListItem.row(r));
      }
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${rows.length} ${rows.length == 1 ? 'entry' : 'entries'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              // Income/expense totals scale down instead of overflowing when
              // the user has a large font or a very large amount.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.south_west_rounded,
                          size: 13, color: palette.success),
                      const SizedBox(width: 3),
                      AmountText(income,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(width: 10),
                      Icon(Icons.north_east_rounded,
                          size: 13, color: palette.danger),
                      const SizedBox(width: 3),
                      AmountText(expense,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              if (item.headerLabel != null) {
                return Padding(
                  padding: EdgeInsets.fromLTRB(4, i == 0 ? 4 : 14, 4, 4),
                  child: Semantics(
                    header: true,
                    child: Text(
                      item.headerLabel!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: Theme.of(context).colorScheme.primary,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                );
              }
              final row = item.row!;
              return _SwipeRow(
                key: ValueKey('tx_${row.tx.id}'),
                item: row,
                onDelete: () => _delete(row),
                onDuplicate: () => _duplicate(row),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _delete(TxWithRefs row) async {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _hidden.add(row.tx.id));
    await ref.read(transactionRepoProvider).softDelete(row.tx.id);
    showSnack(
      messenger,
      snack(
        'Deleted ${Money.inr(row.tx.amountMinor)}',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await ref.read(transactionRepoProvider).restore(row.tx.id);
            if (mounted) setState(() => _hidden.remove(row.tx.id));
            showSnack(messenger, snack('Restored'));
          },
        ),
      ),
    );
  }

  Future<void> _duplicate(TxWithRefs row) async {
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    final id = await ref.read(transactionRepoProvider).duplicate(row.tx.id);
    showSnack(
      messenger,
      snack(
        'Duplicated ${Money.inr(row.tx.amountMinor)} — dated today',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await ref.read(transactionRepoProvider).softDelete(id);
            if (mounted) setState(() {});
            showSnack(messenger, snack('Entry removed'));
          },
        ),
      ),
    );
  }
}

class _ListItem {
  final String? headerLabel;
  final TxWithRefs? row;
  const _ListItem._(this.headerLabel, this.row);
  factory _ListItem.header(String label) => _ListItem._(label, null);
  factory _ListItem.row(TxWithRefs r) => _ListItem._(null, r);
}

// ============================= swipe row =============================

class _SwipeRow extends ConsumerWidget {
  final TxWithRefs item;
  final VoidCallback onDelete;
  final VoidCallback onDuplicate;
  const _SwipeRow({
    super.key,
    required this.item,
    required this.onDelete,
    required this.onDuplicate,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    return Dismissible(
      key: ValueKey(item.tx.id),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        decoration: BoxDecoration(
          color: palette.success.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.copy_all_rounded, size: 18, color: palette.success),
            const SizedBox(width: 6),
            Text('Duplicate',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.success)),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: palette.danger.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Delete',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: palette.danger)),
            const SizedBox(width: 6),
            Icon(Icons.delete_outline_rounded, size: 18, color: palette.danger),
          ],
        ),
      ),
      onDismissed: (direction) =>
          direction == DismissDirection.startToEnd ? onDuplicate() : onDelete(),
      child: Semantics(
        customSemanticsActions: {
          CustomSemanticsAction(label: 'Delete entry'): onDelete,
          CustomSemanticsAction(label: 'Duplicate entry'): onDuplicate,
        },
        child: _TxRow(
          item: item,
          onTap: () => QuickEntrySheet.show(context, editing: item),
          onDuplicate: onDuplicate,
          onDelete: onDelete,
        ),
      ),
    );
  }
}

enum _RowAction { edit, duplicate, delete }

class _TxRow extends StatelessWidget {
  final TxWithRefs item;
  final VoidCallback onTap;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  const _TxRow({
    required this.item,
    required this.onTap,
    required this.onDuplicate,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final tx = item.tx;
    final cat = item.category;
    final acc = item.account;
    final isIncome = tx.kind == TxKind.income;
    final isTransfer = tx.kind == TxKind.transfer;
    final emoji = isTransfer ? '⇄' : cat?.emoji ?? acc?.emoji ?? '💸';
    final title = tx.merchant?.isNotEmpty == true
        ? tx.merchant!
        : cat?.name ??
            tx.note ??
            (isTransfer ? 'Transfer' : isIncome ? 'Income' : 'Expense');
    final time = DateTime.fromMillisecondsSinceEpoch(tx.occurredAt);
    final hh = time.hour.toString().padLeft(2, '0');
    final mm = time.minute.toString().padLeft(2, '0');
    final subtitle =
        '${acc?.name ?? ''}  •  $hh:$mm${tx.note?.isNotEmpty == true ? '  •  ${tx.note}' : ''}';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Color(cat?.colorValue ?? acc?.colorValue ?? 0xFF90A4AE)
                    .withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(emoji, style: const TextStyle(fontSize: 17)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14.5),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // The amount keeps its intrinsic width and hugs the right edge;
            // only the title column flexes. Previously both were flexed
            // (Expanded + Flexible), so the amount was pushed to mid-row.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 132),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: AmountText(
                  tx.amountMinor,
                  withSign: isIncome,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    color: isIncome ? palette.success : scheme.onSurface,
                  ),
                ),
              ),
            ),
            PopupMenuButton<_RowAction>(
              tooltip: 'Entry actions',
              iconSize: 18,
              padding: EdgeInsets.zero,
              onSelected: (action) {
                switch (action) {
                  case _RowAction.edit:
                    onTap();
                  case _RowAction.duplicate:
                    onDuplicate();
                  case _RowAction.delete:
                    onDelete();
                }
              },
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: _RowAction.edit,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Edit'),
                  ),
                ),
                PopupMenuItem(
                  value: _RowAction.duplicate,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.copy_all_rounded),
                    title: Text('Duplicate'),
                  ),
                ),
                PopupMenuItem(
                  value: _RowAction.delete,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_outline_rounded),
                    title: Text('Delete'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
