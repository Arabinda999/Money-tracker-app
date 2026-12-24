import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
              Icon(
                Icons.format_list_numbered_rounded,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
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
          label: Text(AppStrings.of(context).text('loadMore')),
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

  /// Clears the search text, the query and every structured filter. The
  /// period returns to the session default ("This month").
  void _clearAll() {
    _searchCtrl.clear();
    ref.read(txQueryProvider.notifier).set('');
    ref.read(txFiltersProvider.notifier).clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Watching the query keeps the clear button in sync with the field.
    ref.watch(txQueryProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.of(context).text('transactionsTitle'))),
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
          const _TypeFilterRow(),
          _PeriodSummary(onClear: _clearAll),
          const _PagingSummary(),
          Expanded(
            child: ref
                .watch(txListProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Error: $e')),
                  data: (rows) {
                    if (rows.isEmpty) {
                      return _FilteredEmptyState(onClear: _clearAll);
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

/// Row 2: type chips (All / Spend / Income / Move) in a horizontally
/// scrollable strip with a soft right-edge fade.
class _TypeFilterRow extends ConsumerWidget {
  const _TypeFilterRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final f = ref.watch(txFiltersProvider);

    Widget chip(String label, TxKind? kind) => _FilterChip(
      label: label,
      selected: f.kind == kind,
      onTap: () {
        HapticFeedback.selectionClick();
        ref.read(txFiltersProvider.notifier).setKind(kind);
      },
    );

    return SizedBox(
      height: 48,
      child: _EdgeFade(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              chip(strings.text('all'), null),
              const SizedBox(width: 8),
              chip(strings.spend, TxKind.expense),
              const SizedBox(width: 8),
              chip(strings.income, TxKind.income),
              const SizedBox(width: 8),
              chip(strings.move, TxKind.transfer),
              const SizedBox(width: 16),
            ],
          ),
        ),
      ),
    );
  }
}

/// 40 dp visual pill, 48 dp tap target, label vertically centred with a
/// single-line height so large text can never float at the top of the pill.
class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              height: 40,
              constraints: const BoxConstraints(minWidth: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? scheme.secondaryContainer
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(20),
                border: selected
                    ? Border.all(color: scheme.secondary.withValues(alpha: 0.5))
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: scheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                      color: selected
                          ? scheme.onSecondaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Row 3: the whole period selector, full width, plus the active range and
/// the honest whole-window totals. Nothing can clip here at 360 dp.
class _PeriodSummary extends ConsumerWidget {
  final VoidCallback onClear;
  const _PeriodSummary({required this.onClear});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final f = ref.watch(txFiltersProvider);
    final range = ref.watch(txDateRangeProvider);
    final query = ref.watch(txQueryProvider);
    final summary = ref.watch(txSummaryProvider).value;
    final hasFilter = f.isActive || query.trim().isNotEmpty;

    final periodName = strings.text(txPeriodNameKey(f.period));
    final accountSuffix = f.accountIds.isEmpty
        ? ''
        : ' · ${f.accountIds.length} ${strings.text('accounts')}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _showPeriodSheet(context, ref),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$periodName$accountSuffix',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.3,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              range.rangeText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                height: 1.25,
                                color: scheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (summary != null)
                        Text(
                          '${summary.count} '
                          '${summary.count == 1 ? strings.text('entry') : strings.text('entries')}',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 0,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _MiniTotal(
                icon: Icons.south_west_rounded,
                color: palette.success,
                label: strings.income,
                amountMinor: summary?.incomeMinor,
              ),
              _MiniTotal(
                icon: Icons.north_east_rounded,
                color: palette.danger,
                label: strings.spend,
                amountMinor: summary?.expenseMinor,
              ),
              if (hasFilter)
                TextButton.icon(
                  onPressed: onClear,
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 15),
                  label: Text(strings.text('clearFilters')),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.padded,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniTotal extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final int? amountMinor;
  const _MiniTotal({
    required this.icon,
    required this.color,
    required this.label,
    required this.amountMinor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 3),
        Text(
          '$label ',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (amountMinor != null)
          AmountText(
            amountMinor!,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
      ],
    );
  }
}

/// Fades the right edge of a horizontal strip so it reads as scrollable.
class _EdgeFade extends StatelessWidget {
  final Widget child;
  const _EdgeFade({required this.child});

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0, 0.9, 1],
      ).createShader(rect),
      child: child,
    );
  }
}

Future<void> _showPeriodSheet(BuildContext context, WidgetRef ref) async {
  final strings = AppStrings.of(context);
  final scheme = Theme.of(context).colorScheme;
  final accounts = (ref.read(accountsProvider).value ?? const <Account>[])
      .where((a) => !a.isArchived)
      .toList();
  final initial = ref.read(txFiltersProvider);

  final picked = await showModalBottomSheet<TxPeriod>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheet) {
          final current = ref.read(txFiltersProvider);
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.82,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Text(
                    strings.text('txFilters'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                for (final p in TxPeriod.values)
                  ListTile(
                    dense: true,
                    minVerticalPadding: 0,
                    visualDensity: VisualDensity.compact,
                    leading: Icon(
                      p == initial.period
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 20,
                      color: p == initial.period
                          ? scheme.primary
                          : scheme.outline,
                    ),
                    title: Text(
                      strings.text(txPeriodNameKey(p)),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: p == initial.period
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                    subtitle: p == TxPeriod.custom
                        ? Text(
                            strings.text('customRangeHint'),
                            style: const TextStyle(fontSize: 11.5),
                          )
                        : null,
                    onTap: () => Navigator.pop(ctx, p),
                  ),
                if (accounts.isNotEmpty) ...[
                  const Divider(height: 20),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                    child: Text(
                      strings.text('accounts'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final a in accounts)
                          FilterChip(
                            label: Text('${a.emoji} ${a.name}'),
                            selected: current.accountIds.contains(a.id),
                            onSelected: (_) {
                              HapticFeedback.selectionClick();
                              ref
                                  .read(txFiltersProvider.notifier)
                                  .toggleAccount(a.id);
                              setSheet(() {});
                            },
                          ),
                      ],
                    ),
                  ),
                  if (current.accountIds.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: TextButton(
                          onPressed: () {
                            for (final id in current.accountIds.toList()) {
                              ref
                                  .read(txFiltersProvider.notifier)
                                  .toggleAccount(id);
                            }
                            setSheet(() {});
                          },
                          child: Text(strings.text('allAccounts')),
                        ),
                      ),
                    ),
                ],
                const Divider(height: 20),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: OutlinedButton.icon(
                    onPressed: () {
                      ref.read(txFiltersProvider.notifier).clear();
                      Navigator.pop(ctx);
                    },
                    icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
                    label: Text(strings.text('clearFilters')),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );

  if (picked == null) return;
  if (!context.mounted) return;
  if (picked == TxPeriod.custom) {
    await _pickCustomRange(context, ref);
  } else {
    HapticFeedback.selectionClick();
    ref.read(txFiltersProvider.notifier).setPeriod(picked);
  }
}

Future<void> _pickCustomRange(BuildContext context, WidgetRef ref) async {
  final f = ref.read(txFiltersProvider);
  final initialStart =
      f.customStart ?? DateTime.now().subtract(const Duration(days: 30));
  final initialEnd = f.customEnd ?? DateTime.now();
  final scheme = Theme.of(context).colorScheme;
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
    ref
        .read(txFiltersProvider.notifier)
        .setPeriod(TxPeriod.custom, start: picked.start, end: picked.end);
  }
}

/// Honest empty state: only "Nothing here yet" when the whole database is
/// empty; otherwise says exactly which window has no entries and offers a
/// one-tap way out.
class _FilteredEmptyState extends ConsumerWidget {
  final VoidCallback onClear;
  const _FilteredEmptyState({required this.onClear});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = AppStrings.of(context);
    final audit = ref.watch(txDatabaseAuditProvider);
    final f = ref.watch(txFiltersProvider);
    final query = ref.watch(txQueryProvider);

    return audit.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => EmptyState(
        icon: Icons.receipt_long_outlined,
        title: strings.text('nothingHereYet'),
        message: '$e',
      ),
      data: (a) {
        if (a.databaseIsEmpty) {
          return EmptyState(
            icon: Icons.receipt_long_outlined,
            title: strings.text('nothingHereYet'),
            message: strings.text('nothingHereYetMessage'),
            action: FilledButton.icon(
              onPressed: () => QuickEntrySheet.show(context),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(strings.quickAdd),
            ),
          );
        }

        final periodName = strings.text(txPeriodNameKey(f.period));
        final title = query.trim().isEmpty
            ? '${strings.text('noEntriesFor')} $periodName'
            : '${strings.text('noEntriesFor')} "$query"';
        final latest = a.latestKey == null
            ? ''
            : ' ${strings.text('latestEntry')} '
                  '${AppDate.fmtDate(AppDate.parseKey(a.latestKey!))}';
        final message =
            '${a.activeRows} ${strings.text('entriesInAllTime')}$latest.';

        return EmptyState(
          icon: Icons.filter_alt_off_outlined,
          title: title,
          message: message,
          action: Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              FilledButton.icon(
                onPressed: () => ref
                    .read(txFiltersProvider.notifier)
                    .setPeriod(TxPeriod.all),
                icon: const Icon(Icons.history_rounded, size: 18),
                label: Text(strings.text('showAllTime')),
              ),
              TextButton(
                onPressed: onClear,
                child: Text(strings.text('clearFilters')),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================= list =============================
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
    final rows = widget.rows.where((r) => !_hidden.contains(r.tx.id)).toList();

    // Day groups in newest-first order.
    final groups = <String, List<TxWithRefs>>{};
    for (final r in rows) {
      groups.putIfAbsent(r.tx.dateKey, () => []).add(r);
    }

    final today = AppDate.dateKey(DateTime.now());
    final yesterday = AppDate.dateKey(
      DateTime.now().subtract(const Duration(days: 1)),
    );
    final todayIn = AppDate.dateKey(
      DateTime.now().add(const Duration(days: 1)),
    );

    // Flatten into (header?, row?) pairs.
    final items = <_ListItem>[];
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
            Text(
              'Duplicate',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.success,
              ),
            ),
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
            Text(
              'Delete',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: palette.danger,
              ),
            ),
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
              (isTransfer
                  ? 'Transfer'
                  : isIncome
                  ? 'Income'
                  : 'Expense');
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
                color: Color(
                  cat?.colorValue ?? acc?.colorValue ?? 0xFF90A4AE,
                ).withValues(alpha: 0.16),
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
                      fontWeight: FontWeight.w600,
                      fontSize: 14.5,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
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
