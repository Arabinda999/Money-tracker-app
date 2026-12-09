import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import 'tx_period.dart';

export 'tx_period.dart';

/// Structured filters applied in SQL.
class TxFilters {
  final TxKind? kind;
  final TxPeriod period;
  final Set<int> accountIds;
  final DateTime? customStart;
  final DateTime? customEnd;
  const TxFilters({
    this.kind,
    this.period = TxPeriod.thisMonth,
    this.accountIds = const {},
    this.customStart,
    this.customEnd,
  });

  bool get isActive =>
      kind != null ||
      accountIds.isNotEmpty ||
      period != TxPeriod.thisMonth ||
      customStart != null;

  TxFilters copyWith({
    Object? kind = _unset,
    TxPeriod? period,
    Set<int>? accountIds,
    Object? customStart = _unset,
    Object? customEnd = _unset,
  }) {
    return TxFilters(
      kind: kind == _unset ? this.kind : kind as TxKind?,
      period: period ?? this.period,
      accountIds: accountIds ?? this.accountIds,
      customStart: customStart == _unset
          ? this.customStart
          : customStart as DateTime?,
      customEnd: customEnd == _unset ? this.customEnd : customEnd as DateTime?,
    );
  }

  static const _unset = Object();
}

class TxFiltersController extends Notifier<TxFilters> {
  @override
  TxFilters build() => const TxFilters();

  void _resetPage() => ref.read(txPageProvider.notifier).reset();

  void setKind(TxKind? kind) {
    state = state.copyWith(kind: kind);
    _resetPage();
  }

  void setPeriod(TxPeriod period, {DateTime? start, DateTime? end}) {
    if (period == TxPeriod.custom) {
      state = state.copyWith(
        period: period,
        customStart: start,
        customEnd: end,
      );
    } else {
      state = state.copyWith(
        period: period,
        customStart: null,
        customEnd: null,
      );
    }
    _resetPage();
  }

  void toggleAccount(int id) {
    final next = {...state.accountIds};
    next.contains(id) ? next.remove(id) : next.add(id);
    state = state.copyWith(accountIds: next);
    _resetPage();
  }

  void clear() {
    state = const TxFilters();
    _resetPage();
  }
}

final txFiltersProvider = NotifierProvider<TxFiltersController, TxFilters>(
  TxFiltersController.new,
);

/// Free-text search, applied in SQL so results are honest across the whole
/// filtered set — not just the rows that happen to be loaded.
class TxQueryController extends Notifier<String> {
  @override
  String build() => '';
  void set(String q) {
    state = q;
    ref.read(txPageProvider.notifier).reset();
  }
}

final txQueryProvider = NotifierProvider<TxQueryController, String>(
  TxQueryController.new,
);

/// How many pages (of [txPageSize]) are currently requested. Starts at 1.
///
/// "Load more" grows this, and the query re-reads the first `page * size`
/// rows so earlier pages stay on screen (append, never replace).
final txPageProvider = NotifierProvider<TxPageController, int>(
  TxPageController.new,
);

class TxPageController extends Notifier<int> {
  static const pageSize = 50;

  @override
  int build() => 1;

  void loadMore() => state = state + 1;

  void reset() => state = 1;
}

/// The resolved civil-date window for the current period.
///
/// Resolved in one place so the list, the totals and the header can never
/// disagree about what "This month" means.
final txDateRangeProvider = Provider<TxDateRange>((ref) {
  final f = ref.watch(txFiltersProvider);
  return resolveTxPeriod(
    f.period,
    DateTime.now(),
    customStart: f.customStart,
    customEnd: f.customEnd,
  );
});

/// True when the database itself is empty (ignores every filter).
final txDatabaseAuditProvider = FutureProvider<TxAudit>((ref) {
  // Depend on the live list so the empty/!empty state flips after the first
  // save. A one-shot future would keep saying "Nothing here yet".
  ref.watch(txListProvider);
  return ref.watch(transactionRepoProvider).audit();
});

/// Reactive, filtered transaction list (paginated, cumulative).
final txListProvider = StreamProvider<List<TxWithRefs>>((ref) {
  final f = ref.watch(txFiltersProvider);
  final query = ref.watch(txQueryProvider);
  final page = ref.watch(txPageProvider);
  final range = ref.watch(txDateRangeProvider);
  return ref
      .watch(transactionRepoProvider)
      .watchFilteredPaged(
        kind: f.kind,
        startKey: range.startKey,
        endKey: range.endKey,
        accountIds: f.accountIds,
        query: query,
        limit: page * TxPageController.pageSize,
        offset: 0,
      );
});

/// Total count of transactions matching the current filters + search (no
/// pagination) — drives the honest "Showing X of Y" paging summary.
final txTotalCountProvider = FutureProvider<int>((ref) async {
  // Recompute whenever the list stream emits; otherwise the count is cached
  // from first build and never reflects a later save or delete.
  ref.watch(txListProvider);
  final f = ref.watch(txFiltersProvider);
  final query = ref.watch(txQueryProvider);
  final range = ref.watch(txDateRangeProvider);
  return ref
      .watch(transactionRepoProvider)
      .countFiltered(
        kind: f.kind,
        startKey: range.startKey,
        endKey: range.endKey,
        accountIds: f.accountIds,
        query: query,
      );
});

/// Count + income + expense for the whole active window (not just the loaded
/// page). This is what the filter summary under the period control shows.
final txSummaryProvider = FutureProvider<TxTotals>((ref) async {
  // The period header and its totals must follow mutations. Watching the
  // paginated stream is the cheapest reliable change signal (it already
  // listens to transactions, categories and accounts).
  ref.watch(txListProvider);
  final f = ref.watch(txFiltersProvider);
  final query = ref.watch(txQueryProvider);
  final range = ref.watch(txDateRangeProvider);
  return ref
      .watch(transactionRepoProvider)
      .totalsFiltered(
        kind: f.kind,
        startKey: range.startKey,
        endKey: range.endKey,
        accountIds: f.accountIds,
        query: query,
      );
});
