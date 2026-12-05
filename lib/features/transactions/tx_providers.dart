import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';

/// Time-window filter for the transactions list.
enum TxPeriod { thisMonth, lastMonth, week, all, custom }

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
      customStart: customStart == _unset ? this.customStart : customStart as DateTime?,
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
      state = state.copyWith(period: period, customStart: start, customEnd: end);
    } else {
      state = state.copyWith(period: period, customStart: null, customEnd: null);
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

final txFiltersProvider =
    NotifierProvider<TxFiltersController, TxFilters>(TxFiltersController.new);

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

final txQueryProvider =
    NotifierProvider<TxQueryController, String>(TxQueryController.new);

/// How many pages (of [txPageSize]) are currently requested. Starts at 1.
///
/// "Load more" grows this, and the query re-reads the first `page * size`
/// rows so earlier pages stay on screen (append, never replace).
final txPageProvider =
    NotifierProvider<TxPageController, int>(TxPageController.new);

class TxPageController extends Notifier<int> {
  static const pageSize = 50;

  @override
  int build() => 1;

  void loadMore() => state = state + 1;

  void reset() => state = 1;
}

/// Reactive, filtered transaction list (paginated, cumulative).
final txListProvider = StreamProvider<List<TxWithRefs>>((ref) {
  final f = ref.watch(txFiltersProvider);
  final query = ref.watch(txQueryProvider);
  final page = ref.watch(txPageProvider);
  final now = DateTime.now();
  String? startKey;
  String? endKey;
  switch (f.period) {
    case TxPeriod.thisMonth:
    case TxPeriod.lastMonth:
      final startDay = ref.watch(profileProvider).value?.incomeDay ?? 1;
      final current = MonthWindow.fromCustomStart(startDay, now);
      if (f.period == TxPeriod.thisMonth) {
        startKey = current.startKey;
        endKey = current.endKey;
      } else {
        final last = MonthWindow(AppDate.addMonths(current.start, -1), current.start);
        startKey = last.startKey;
        endKey = last.endKey;
      }
    case TxPeriod.week:
      final week = MonthWindow.week(now);
      startKey = week.startKey;
      endKey = week.endKey;
    case TxPeriod.all:
      break;
    case TxPeriod.custom:
      if (f.customStart != null) startKey = AppDate.dateKey(f.customStart!);
      if (f.customEnd != null) endKey = AppDate.dateKey(f.customEnd!);
  }
  return ref.watch(transactionRepoProvider).watchFilteredPaged(
        kind: f.kind,
        startKey: startKey,
        endKey: endKey,
        accountIds: f.accountIds,
        query: query,
        limit: page * TxPageController.pageSize,
        offset: 0,
      );
});

/// Total count of transactions matching the current filters + search (no
/// pagination) — drives the honest "Showing X of Y" paging summary.
final txTotalCountProvider = FutureProvider<int>((ref) async {
  final f = ref.watch(txFiltersProvider);
  final query = ref.watch(txQueryProvider);
  final now = DateTime.now();
  String? startKey;
  String? endKey;
  switch (f.period) {
    case TxPeriod.thisMonth:
    case TxPeriod.lastMonth:
      final startDay = ref.watch(profileProvider).value?.incomeDay ?? 1;
      final current = MonthWindow.fromCustomStart(startDay, now);
      if (f.period == TxPeriod.thisMonth) {
        startKey = current.startKey;
        endKey = current.endKey;
      } else {
        final last = MonthWindow(AppDate.addMonths(current.start, -1), current.start);
        startKey = last.startKey;
        endKey = last.endKey;
      }
    case TxPeriod.week:
      final week = MonthWindow.week(now);
      startKey = week.startKey;
      endKey = week.endKey;
    case TxPeriod.all:
      break;
    case TxPeriod.custom:
      if (f.customStart != null) startKey = AppDate.dateKey(f.customStart!);
      if (f.customEnd != null) endKey = AppDate.dateKey(f.customEnd!);
  }
  return ref.watch(transactionRepoProvider).countFiltered(
        kind: f.kind,
        startKey: startKey,
        endKey: endKey,
        accountIds: f.accountIds,
        query: query,
      );
});
