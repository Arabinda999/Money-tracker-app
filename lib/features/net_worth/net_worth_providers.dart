import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/services/net_worth_service.dart';
import '../gold/gold_providers.dart';

/// Live, newest-first net-worth snapshots.
final netWorthSnapshotsProvider = StreamProvider<List<NetWorthSnapshot>>(
  (ref) => ref.watch(netWorthRepoProvider).watchAll(),
);

/// Which categories the user includes in the automatic net worth.
class NetWorthSelectionController extends Notifier<NetWorthSelection> {
  static const _kPreset = 'nw_preset';
  static const _kGroups = 'nw_groups';

  @override
  NetWorthSelection build() {
    final prefs = ref.watch(prefsProvider);
    final preset = prefs.getString(_kPreset) ?? 'total';
    if (preset == 'liquid') {
      return const NetWorthSelection(
        preset: 'liquid',
        includedGroups: NetWorthSelection.liquid,
      );
    }
    if (preset != 'custom') {
      return const NetWorthSelection();
    }
    final raw = prefs.getStringList(_kGroups);
    final groups = raw == null
        ? NetWorthSelection.all
        : raw
            .map((e) => AssetGroup.values.where((g) => g.name == e))
            .expand((x) => x)
            .toSet();
    return NetWorthSelection(
      preset: 'custom',
      includedGroups: groups.isEmpty ? NetWorthSelection.all : groups,
    );
  }

  Future<void> setPreset(String preset) async {
    final prefs = ref.read(prefsProvider);
    await prefs.setString(_kPreset, preset);
    if (preset == 'liquid') {
      state = const NetWorthSelection(
        preset: 'liquid',
        includedGroups: NetWorthSelection.liquid,
      );
    } else if (preset == 'total') {
      state = const NetWorthSelection();
    } else {
      state = NetWorthSelection(
        preset: 'custom',
        includedGroups: state.includedGroups,
      );
    }
  }

  Future<void> toggleGroup(AssetGroup group) async {
    final next = {...state.includedGroups};
    if (!next.remove(group)) next.add(group);
    final prefs = ref.read(prefsProvider);
    await prefs.setString(_kPreset, 'custom');
    await prefs.setStringList(_kGroups, next.map((g) => g.name).toList());
    state = NetWorthSelection(preset: 'custom', includedGroups: next);
  }
}

final netWorthSelectionProvider =
    NotifierProvider<NetWorthSelectionController, NetWorthSelection>(
  NetWorthSelectionController.new,
);

/// Automatic breakdown. Recomputes when any contributing table changes and
/// writes one snapshot per day for the trend chart.
final netWorthBreakdownProvider = StreamProvider<NetWorthBreakdown>((ref) async* {
  final db = ref.watch(dbProvider);
  final service = ref.watch(netWorthServiceProvider);
  final rate = ref.watch(goldRateProvider);
  final selection = ref.watch(netWorthSelectionProvider);
  final snapshotRepo = ref.watch(netWorthRepoProvider);

  String? lastWrittenKey;

  Future<NetWorthBreakdown> compute() async {
    final b = await service.compute(
      goldRatePerGramMinor: rate,
      selection: selection,
    );
    // One snapshot per day keeps the 1M trend useful while still giving the
    // monthly view a month-end point (the latest row wins).
    final today = AppDate.dateKey(DateTime.now());
    if (lastWrittenKey != today) {
      lastWrittenKey = today;
      try {
        final latest = await snapshotRepo.latest();
        if (latest == null ||
            latest.dateKey != today ||
            latest.assetsMinor != b.assetsMinor ||
            latest.liabilitiesMinor != b.liabilitiesMinor) {
          await snapshotRepo.upsert(
            dateKey: today,
            assetsMinor: b.assetsMinor,
            liabilitiesMinor: b.liabilitiesMinor,
          );
        }
      } catch (_) {
        // A snapshot write must never break the live figure.
      }
    }
    return b;
  }

  yield await compute();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables({
    db.assets,
    db.goals,
    db.accounts,
    db.transactions,
    db.loans,
    db.loanInstallments,
    db.cardStatements,
    db.creditCards,
    db.personLedger,
    db.personLedgerEntries,
    db.goldHoldings,
  }))) {
    yield await compute();
  }
});

/// All assets, for the Holdings tab.
final assetsStreamProvider = StreamProvider<List<Asset>>(
  (ref) => ref.watch(assetRepoProvider).watchAll(),
);

/// All goals with their saved totals.
class GoalWithSaved {
  final Goal goal;
  final int savedMinor;

  /// Date keys (YYYY-MM-DD) with a positive net contribution — for streaks.
  final Set<String> positiveDayKeys;
  const GoalWithSaved(this.goal, this.savedMinor, [this.positiveDayKeys = const {}]);
}

final goalsWithSavedProvider = StreamProvider<List<GoalWithSaved>>((ref) async* {
  final db = ref.watch(dbProvider);
  final repo = ref.watch(goalRepoProvider);

  Future<List<GoalWithSaved>> load() async {
    final goals = await repo.getAll();
    final saved = await repo.savedByGoal();
    final days = await repo.positiveDayKeysByGoal();
    return [
      for (final g in goals)
        GoalWithSaved(g, saved[g.id] ?? 0, days[g.id] ?? const {}),
    ];
  }

  yield await load();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables({
    db.goals,
    db.goalContributions,
    db.assets,
  }))) {
    yield await load();
  }
});

/// One-shot monthly snapshots used by the trend chart (newest first).
final netWorthTrendProvider =
    FutureProvider<List<NetWorthSnapshot>>((ref) async {
  ref.watch(netWorthBreakdownProvider);
  return ref.watch(netWorthRepoProvider).getAll();
});
