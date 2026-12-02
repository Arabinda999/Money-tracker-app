import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';

/// Time-window filter for the transactions list.
enum TxPeriod { thisMonth, lastMonth, week, all }

/// Structured filters applied in SQL; free-text search is client-side.
class TxFilters {
  final TxKind? kind;
  final TxPeriod period;
  final Set<int> accountIds;
  const TxFilters({
    this.kind,
    this.period = TxPeriod.thisMonth,
    this.accountIds = const {},
  });

  TxFilters copyWith({
    Object? kind = _unset,
    TxPeriod? period,
    Set<int>? accountIds,
  }) {
    return TxFilters(
      kind: kind == _unset ? this.kind : kind as TxKind?,
      period: period ?? this.period,
      accountIds: accountIds ?? this.accountIds,
    );
  }

  static const _unset = Object();
}

class TxFiltersController extends Notifier<TxFilters> {
  @override
  TxFilters build() => const TxFilters();

  void setKind(TxKind? kind) => state = state.copyWith(kind: kind);
  void setPeriod(TxPeriod period) => state = state.copyWith(period: period);
  void toggleAccount(int id) {
    final next = {...state.accountIds};
    next.contains(id) ? next.remove(id) : next.add(id);
    state = state.copyWith(accountIds: next);
  }

  void clear() => state = const TxFilters();
}

final txFiltersProvider =
    NotifierProvider<TxFiltersController, TxFilters>(TxFiltersController.new);

/// Free-text search, kept out of [TxFilters] so keystrokes don't
/// re-subscribe the SQL stream.
class TxQueryController extends Notifier<String> {
  @override
  String build() => '';
  void set(String q) => state = q;
}

final txQueryProvider =
    NotifierProvider<TxQueryController, String>(TxQueryController.new);

/// Reactive, filtered transaction list (paginated).
/// Default page size is 50; load more via [txListPaginationProvider].
final txListProvider = StreamProvider<List<TxWithRefs>>((ref) {
  final f = ref.watch(txFiltersProvider);
  final offset = ref.watch(txListPaginationProvider);
  final now = DateTime.now();
  MonthWindow? window;
  switch (f.period) {
    case TxPeriod.thisMonth:
    case TxPeriod.lastMonth:
      final startDay = ref.watch(profileProvider).value?.incomeDay ?? 1;
      final current = MonthWindow.fromCustomStart(startDay, now);
      window = f.period == TxPeriod.thisMonth
          ? current
          : MonthWindow(AppDate.addMonths(current.start, -1), current.start);
    case TxPeriod.week:
      window = MonthWindow.week(now);
    case TxPeriod.all:
      window = null;
  }
  return ref.watch(transactionRepoProvider).watchFilteredPaged(
        kind: f.kind,
        startKey: window?.startKey,
        endKey: window?.endKey,
        accountIds: f.accountIds,
        limit: 50,
        offset: offset,
      );
});

/// Total count of transactions matching the current filters (no pagination).
final txTotalCountProvider = FutureProvider<int>((ref) async {
  final f = ref.watch(txFiltersProvider);
  final now = DateTime.now();
  MonthWindow? window;
  switch (f.period) {
    case TxPeriod.thisMonth:
    case TxPeriod.lastMonth:
      final startDay = ref.watch(profileProvider).value?.incomeDay ?? 1;
      final current = MonthWindow.fromCustomStart(startDay, now);
      window = f.period == TxPeriod.thisMonth
          ? current
          : MonthWindow(AppDate.addMonths(current.start, -1), current.start);
    case TxPeriod.week:
      window = MonthWindow.week(now);
    case TxPeriod.all:
      window = null;
  }
  return ref.watch(transactionRepoProvider).countFiltered(
        kind: f.kind,
        startKey: window?.startKey,
        endKey: window?.endKey,
        accountIds: f.accountIds,
      );
});

/// Pagination state: offset into the full result set.
final txListPaginationProvider =
    NotifierProvider<TxListPaginationController, int>(TxListPaginationController.new);

/// Controller for paginating the transaction list.
class TxListPaginationController extends Notifier<int> {
  @override
  int build() => 0;

  void setOffset(int offset) => state = offset;

  void loadMore() => state = state + 50;

  void reset() => state = 0;
}

/// Client-side matcher over the joined rows (note, merchant, category,
/// account names).
bool txMatches(TxWithRefs row, String rawQuery) {
  final q = rawQuery.trim().toLowerCase();
  if (q.isEmpty) return true;
  final hay = [
    row.tx.note ?? '',
    row.tx.merchant ?? '',
    row.category?.name ?? '',
    row.account?.name ?? '',
  ].join(' ').toLowerCase();
  return hay.contains(q);
}
