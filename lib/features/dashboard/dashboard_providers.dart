import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/demo_data_service.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';

/// Which window the dashboard section is showing.
enum DashPeriod { today, week, month }

extension DashPeriodX on DashPeriod {
  String get label => switch (this) {
        DashPeriod.today => 'Today',
        DashPeriod.week => 'Week',
        DashPeriod.month => 'Month',
      };
}

/// Remembers the selected period across rebuilds.
class DashPeriodController extends Notifier<DashPeriod> {
  @override
  DashPeriod build() => DashPeriod.month;

  void select(DashPeriod period) => state = period;
}

final dashPeriodProvider =
    NotifierProvider<DashPeriodController, DashPeriod>(DashPeriodController.new);

/// Is demo data currently loaded? Drives the Settings switch and the Home chip.
final demoActiveProvider = StreamProvider<bool>((ref) {
  final db = ref.watch(dbProvider);
  final query = db.select(db.prefs)
    ..where((p) => p.key.equals(DemoDataService.prefKey));
  return query.watchSingleOrNull().map((row) => row?.value == '1');
});

/// Everything the dashboard section renders for one period.
class DashData {
  final DashPeriod period;
  final MonthWindow window;

  /// The matching previous window (same length, shifted back one window).
  final MonthWindow prevWindow;

  final int spentMinor;
  final int incomeMinor;
  final int prevSpentMinor;

  /// Expense totals by category, largest first (null category = uncategorised).
  final List<CategorySpend> byCategory;

  /// One slot per day of the window, zero-filled; empty when nothing spent.
  final List<String> dayKeys;
  final List<int> byDay;

  /// Largest single expense in the window (null when nothing spent).
  final TxWithRefs? biggest;

  /// Peak single-day spend (null day key when nothing spent).
  final int busiestMinor;
  final String? busiestDayKey;

  final bool demoActive;

  const DashData({
    required this.period,
    required this.window,
    required this.prevWindow,
    required this.spentMinor,
    required this.incomeMinor,
    required this.prevSpentMinor,
    required this.byCategory,
    required this.dayKeys,
    required this.byDay,
    required this.biggest,
    required this.busiestMinor,
    required this.busiestDayKey,
    required this.demoActive,
  });

  bool get hasSpend => spentMinor > 0;
}

/// Per-container memo of the last computed [DashData] for each period.
///
/// Scoped to the provider container (so tests stay isolated). Switching back
/// to a period you already viewed renders the cached numbers immediately
/// instead of flashing a skeleton while the query runs again.
final dashCacheProvider =
    Provider<Map<DashPeriod, DashData>>((ref) => <DashPeriod, DashData>{});

/// Master dashboard stream: recomputes whenever transactions or the demo flag
/// change, and when the selected period changes (provider rebuilds).
final dashProvider = StreamProvider<DashData>((ref) {
  final db = ref.watch(dbProvider);
  final period = ref.watch(dashPeriodProvider);
  final cache = ref.read(dashCacheProvider);
  return _dashStream(db, ref, period, cache);
});

Stream<DashData> _dashStream(
  AppDatabase db,
  Ref ref,
  DashPeriod period,
  Map<DashPeriod, DashData> cache,
) async* {
  // Capture the repos before the first await: `ref` goes invalid the moment
  // the provider is disposed (period switch / pull-to-refresh), which can
  // happen while a compute() is still in flight. Everything inside compute()
  // must therefore use only these captured locals.
  final profileRepo = ref.read(profileRepoProvider);
  final repo = ref.read(transactionRepoProvider);

  Future<DashData> compute() async {
    final now = DateTime.now();
    final profile = await profileRepo.current();
    final window = switch (period) {
      DashPeriod.today => MonthWindow.today(now),
      DashPeriod.week => MonthWindow.week(now),
      DashPeriod.month =>
        MonthWindow.fromCustomStart(profile?.incomeDay ?? 1, now),
    };
    // Previous window = same length, shifted back one full window.
    final prevWindow = switch (period) {
      DashPeriod.month =>
        MonthWindow(AppDate.addMonths(window.start, -1), window.start),
      _ => MonthWindow(
          window.start.subtract(Duration(days: window.lengthDays)),
          window.start,
        ),
    };

    final spent =
        await repo.sumByKind(TxKind.expense, window.startKey, window.endKey);
    final income =
        await repo.sumByKind(TxKind.income, window.startKey, window.endKey);
    final prevSpent =
        await repo.sumByKind(TxKind.expense, prevWindow.startKey, prevWindow.endKey);

    final byCategory = spent > 0
        ? await repo.spendByCategory(window.startKey, window.endKey)
        : const <CategorySpend>[];

    final dayKeys = <String>[];
    final byDay = <int>[];
    if (spent > 0) {
      final sparse = await repo.spendByDay(window.startKey, window.endKey);
      for (var d = window.start;
          d.isBefore(window.end);
          d = d.add(const Duration(days: 1))) {
        final key = AppDate.dateKey(d);
        dayKeys.add(key);
        byDay.add(sparse[key] ?? 0);
      }
    }

    var busiest = 0;
    String? busiestKey;
    for (var i = 0; i < byDay.length; i++) {
      if (byDay[i] > busiest) {
        busiest = byDay[i];
        busiestKey = dayKeys[i];
      }
    }

    final biggest =
        spent > 0 ? await repo.biggestExpense(window.startKey, window.endKey) : null;

    final pref = await (db.select(db.prefs)
          ..where((p) => p.key.equals(DemoDataService.prefKey)))
        .getSingleOrNull();

    return DashData(
      period: period,
      window: window,
      prevWindow: prevWindow,
      spentMinor: spent,
      incomeMinor: income,
      prevSpentMinor: prevSpent,
      byCategory: byCategory,
      dayKeys: dayKeys,
      byDay: byDay,
      biggest: biggest,
      busiestMinor: busiest,
      busiestDayKey: busiestKey,
      demoActive: pref?.value == '1',
    );
  }

  // Instant paint from the last visit to this period, if any.
  final cached = cache[period];
  if (cached != null) yield cached;

  final first = await compute();
  cache[period] = first;
  yield first;
  await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.transactions, db.prefs}))) {
    final next = await compute();
    cache[period] = next;
    yield next;
  }
}
