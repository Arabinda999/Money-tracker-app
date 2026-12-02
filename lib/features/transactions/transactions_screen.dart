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
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../quick_entry/quick_entry_providers.dart';
import '../quick_entry/quick_entry_sheet.dart';
import 'tx_providers.dart';

/// Small badge showing total matching entries (honest — no silent cap).
class _TotalCountBadge extends ConsumerWidget {
  const _TotalCountBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final total = ref.watch(txTotalCountProvider);
    final filters = ref.watch(txFiltersProvider);
    final query = ref.watch(txQueryProvider);
    final hasFilters = filters.kind != null ||
        filters.period != TxPeriod.thisMonth ||
        filters.accountIds.isNotEmpty ||
        query.isNotEmpty;

    if (!hasFilters) return const SizedBox.shrink();

    return total.when(
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
      data: (count) {
        if (count <= 50) return const SizedBox.shrink(); // all shown on first page
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Row(
            children: [
              Icon(Icons.filter_list_rounded, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                'Showing 50 of $count entries',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Load more button for paginated list.
class _LoadMoreButton extends ConsumerWidget {
  const _LoadMoreButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totalAsync = ref.watch(txTotalCountProvider);
    final offset = ref.watch(txListPaginationProvider);
    final hasMore = totalAsync.when(
      loading: () => true,
      error: (_, _) => false,
      data: (total) => offset + 50 < total,
    );

    if (!hasMore) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: () {
            ref.read(txListPaginationProvider.notifier).loadMore();
          },
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          label: const Text('Load more'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
  }
}

/// All entries, one list: day-grouped, searchable, filterable, with
/// swipe actions (right = duplicate, left = delete) and undo.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  bool _searching = false;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(txQueryProvider);

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _searchCtrl,
                autofocus: true,
                onChanged: (q) => ref.read(txQueryProvider.notifier).set(q),
                decoration: const InputDecoration(
                  hintText: 'Search note, category, account…',
                  filled: false,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
              )
            : const Text('Transactions'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              _searching = !_searching;
              _searchCtrl.clear();
              ref.read(txQueryProvider.notifier).set('');
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          const _FilterBar(),
          // Total count (honest — no silent cap)
          _TotalCountBadge(),
          Expanded(
            child: ref.watch(txListProvider).when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (rows) {
                final filtered = [
                  for (final r in rows)
                    if (txMatches(r, query)) r,
                ];
                if (filtered.isEmpty) {
                  return const EmptyState(
                    emoji: '🧾',
                    title: 'Nothing here yet',
                    message:
                        'Every entry you make shows up in this list — newest first.',
                  );
                }
                return Column(
                  children: [
                    Expanded(child: _TxList(rows: filtered)),
                    _LoadMoreButton(),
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
      return GestureDetector(
        onTap: onTap,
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
    }

    Widget kindChip(String text, TxKind? kind) => label(
          text,
          active: f.kind == kind,
          onTap: () => ref.read(txFiltersProvider.notifier).setKind(kind),
        );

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
            onTap: () =>
                ref.read(txFiltersProvider.notifier).setPeriod(TxPeriod.thisMonth),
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
          for (final a in accounts) ...[
            const SizedBox(width: 12),
            Container(width: 1, color: scheme.outlineVariant),
            const SizedBox(width: 12),
            GestureDetector(
              onTap: () => ref.read(txFiltersProvider.notifier).toggleAccount(a.id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: f.accountIds.contains(a.id)
                      ? scheme.secondaryContainer
                      : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(18),
                  border: f.accountIds.contains(a.id)
                      ? Border.all(color: scheme.secondary.withValues(alpha: 0.5))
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
            children: [
              Text(
                '${rows.length} ${rows.length == 1 ? 'entry' : 'entries'}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Icon(Icons.south_west_rounded, size: 13, color: AppColors.success),
              const SizedBox(width: 3),
              AmountText(income,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(width: 10),
              Icon(Icons.north_east_rounded, size: 13, color: AppColors.danger),
              const SizedBox(width: 3),
              AmountText(expense,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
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
                  child: Text(
                    item.headerLabel!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.primary,
                      letterSpacing: 0.2,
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
    return Dismissible(
      key: ValueKey(item.tx.id),
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 20),
        decoration: BoxDecoration(
          color: AppColors.success.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.copy_all_rounded, size: 18, color: AppColors.success),
            const SizedBox(width: 6),
            Text('Duplicate',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.success)),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Delete',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger)),
            const SizedBox(width: 6),
            Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.danger),
          ],
        ),
      ),
      onDismissed: (direction) =>
          direction == DismissDirection.startToEnd ? onDuplicate() : onDelete(),
      child: _TxRow(
        item: item,
        onTap: () => QuickEntrySheet.show(context, editing: item),
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  final TxWithRefs item;
  final VoidCallback onTap;
  const _TxRow({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                    style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AmountText(
              tx.amountMinor,
              withSign: isIncome,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: isIncome ? AppColors.success : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
