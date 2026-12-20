import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'tips_models.dart';

/// SharedPreferences keys for the persisted tip rotation. Names are stable so
/// an upgrade keeps the shuffle bag, history and favourites across restarts.
class TipPrefsKeys {
  TipPrefsKeys._();

  static const bag = 'tips.bag.v1';
  static const history = 'tips.history';
  static const current = 'tips.current';
  static const lastShownAt = 'tips.lastShownAt';
  static const contextFlags = 'tips.contextFlags';
  static const favorites = 'tips.favorites';
  static const enabled = 'tips.enabled';
  static const categories = 'tips.categories';
  static const lang = 'tips.lang';
  static const firstSeenAt = 'tips.firstSeenAt';
}

/// Maximum number of recent tips remembered. A tip is never repeated while it
/// is in this list, so no repeat can happen within 60 picks.
const int kTipHistoryLimit = 60;

/// A contextual tip may appear at most once in every 3 picks.
const int kTipContextWindow = 3;

class TipRotationState {
  /// Remaining shuffle bag (front = next). Empty means "refill on next pick".
  final List<String> bag;

  /// Most recent ids, oldest first, capped at [kTipHistoryLimit].
  final List<String> history;

  /// Whether the last picks were contextual, oldest first, capped at
  /// [kTipContextWindow] - 1 entries.
  final List<bool> contextFlags;

  final String? currentId;
  final int? lastShownAtMs;
  final int? firstSeenAtMs;

  const TipRotationState({
    this.bag = const [],
    this.history = const [],
    this.contextFlags = const [],
    this.currentId,
    this.lastShownAtMs,
    this.firstSeenAtMs,
  });

  TipRotationState copyWith({
    List<String>? bag,
    List<String>? history,
    List<bool>? contextFlags,
    String? currentId,
    int? lastShownAtMs,
    int? firstSeenAtMs,
  }) =>
      TipRotationState(
        bag: bag ?? this.bag,
        history: history ?? this.history,
        contextFlags: contextFlags ?? this.contextFlags,
        currentId: currentId ?? this.currentId,
        lastShownAtMs: lastShownAtMs ?? this.lastShownAtMs,
        firstSeenAtMs: firstSeenAtMs ?? this.firstSeenAtMs,
      );

  /// True when a contextual tip is allowed next: neither of the previous
  /// [kTipContextWindow] - 1 picks was contextual.
  bool get contextAllowed => !contextFlags.contains(true);
}

/// Reads and writes [TipRotationState] in SharedPreferences.
class TipRotationPrefs {
  final SharedPreferences prefs;
  const TipRotationPrefs(this.prefs);

  TipRotationState read() {
    final history =
        (prefs.getStringList(TipPrefsKeys.history) ?? const <String>[]).toList();
    if (history.length > kTipHistoryLimit) {
      history.removeRange(0, history.length - kTipHistoryLimit);
    }
    final flags = <bool>[
      for (final f in prefs.getStringList(TipPrefsKeys.contextFlags) ?? const [])
        f == '1',
    ];
    while (flags.length > kTipContextWindow - 1) {
      flags.removeAt(0);
    }
    return TipRotationState(
      bag: (prefs.getStringList(TipPrefsKeys.bag) ?? const <String>[]).toList(),
      history: history,
      contextFlags: flags,
      currentId: prefs.getString(TipPrefsKeys.current),
      lastShownAtMs: prefs.getInt(TipPrefsKeys.lastShownAt),
      firstSeenAtMs: prefs.getInt(TipPrefsKeys.firstSeenAt),
    );
  }

  Future<void> write(TipRotationState s) async {
    await prefs.setStringList(TipPrefsKeys.bag, s.bag);
    await prefs.setStringList(TipPrefsKeys.history, s.history);
    await prefs.setStringList(
      TipPrefsKeys.contextFlags,
      [for (final f in s.contextFlags) f ? '1' : '0'],
    );
    if (s.currentId != null) {
      await prefs.setString(TipPrefsKeys.current, s.currentId!);
    }
    if (s.lastShownAtMs != null) {
      await prefs.setInt(TipPrefsKeys.lastShownAt, s.lastShownAtMs!);
    }
    if (s.firstSeenAtMs != null) {
      await prefs.setInt(TipPrefsKeys.firstSeenAt, s.firstSeenAtMs!);
    }
  }
}

class TipPick {
  final Tip tip;
  final bool contextual;
  final String? condition;
  final TipRotationState nextState;

  const TipPick({
    required this.tip,
    required this.contextual,
    required this.condition,
    required this.nextState,
  });
}

/// Condition precedence: when several context rules are active, the most
/// time-sensitive one wins.
const List<String> kTipContextPrecedence = [
  'emi_due',
  'budget_over_80',
  'salary_day',
  'first_week',
  'festival_season',
  'no_entries_today',
  'streak_milestone',
];

/// Pure shuffle-bag rotation engine.
///
/// Guarantees:
/// - regular tips are drawn from a persisted bag, so no tip repeats until
///   every eligible regular tip has been shown once;
/// - no tip repeats within the last [kTipHistoryLimit] picks whenever the
///   eligible pool has more than [kTipHistoryLimit] tips (small filtered pools
///   cycle only after the whole eligible pool has been shown);
/// - never the same tip twice in a row;
/// - a contextual tip is picked only when its condition is active, its
///   category is enabled and no contextual tip was picked in the previous
///   [kTipContextWindow] - 1 picks (<= 1 in 3);
/// - `verify_by` tips never enter the default pool.
class TipRotationEngine {
  TipRotationEngine._();

  static TipPick? next({
    required TipCatalog catalog,
    required TipRotationState state,
    required Set<String> enabledCategories,
    required Set<String> activeConditions,
    required int nowMs,
    Random? random,
  }) {
    final rng = random ?? Random();
    final history = [...state.history];
    final flags = [...state.contextFlags];
    if (history.length > kTipHistoryLimit) {
      history.removeRange(0, history.length - kTipHistoryLimit);
    }
    while (flags.length > kTipContextWindow - 1) {
      flags.removeAt(0);
    }

    final regularPool = [
      for (final t in catalog.defaultPool)
        if (!t.isContextual && enabledCategories.contains(t.category)) t,
    ];
    if (regularPool.isEmpty && !catalog.tips.any((t) => t.isDefaultPool)) {
      return null;
    }

    bool isFresh(Tip t) => !history.contains(t.id) && t.id != state.currentId;

    Tip? picked;
    var contextual = false;
    String? condition;

    // 1. Contextual layer, at most one pick in every [kTipContextWindow].
    if (state.contextAllowed && activeConditions.isNotEmpty) {
      for (final cond in kTipContextPrecedence) {
        if (!activeConditions.contains(cond)) continue;
        final candidates = [
          for (final t in catalog.defaultPool)
            if (t.condition == cond &&
                enabledCategories.contains(t.category) &&
                isFresh(t))
              t,
        ];
        if (candidates.isEmpty) continue;
        picked = candidates[rng.nextInt(candidates.length)];
        contextual = true;
        condition = cond;
        break;
      }
    }

    // 2. Regular shuffle bag.
    var bag = <String>[];
    bool bagValid(String id) {
      final t = catalog.tip(id);
      return t != null &&
          t.isDefaultPool &&
          !t.isContextual &&
          enabledCategories.contains(t.category) &&
          !history.contains(id) &&
          id != state.currentId;
    }

    if (picked == null) {
      bag = [
        for (final id in state.bag)
          if (bagValid(id)) id,
      ];
      // Dedupe defensively in case a corrupted prefs list has duplicates.
      final seen = <String>{};
      bag = [for (final id in bag) if (seen.add(id)) id];

      if (bag.isEmpty) {
        var refill = [for (final t in regularPool) if (isFresh(t)) t.id];
        if (refill.isEmpty && regularPool.isNotEmpty) {
          // Filtered pool smaller than the history window: a new cycle may
          // reuse old tips, but still never the current one.
          refill = [
            for (final t in regularPool)
              if (t.id != state.currentId) t.id,
          ];
        }
        // The only regular tip is the current one, so there is nothing
        // different to show: never repeat the same tip consecutively.
        if (refill.isEmpty) return null;
        refill.shuffle(rng);
        if (refill.length > 1 && refill.first == state.currentId) {
          final swapWith = 1 + rng.nextInt(refill.length - 1);
          final tmp = refill[0];
          refill[0] = refill[swapWith];
          refill[swapWith] = tmp;
        }
        bag = refill;
      }

      if (bag.isEmpty) return null;
      final id = bag.removeAt(0);
      picked = catalog.tip(id);
      if (picked == null) return null;
    }

    // A contextual pick never consumes from the regular shuffle bag.
    if (contextual) {
      final seen = <String>{};
      bag = [
        for (final id in state.bag)
          if (bagValid(id) && seen.add(id)) id,
      ];
    }

    history.add(picked.id);
    while (history.length > kTipHistoryLimit) {
      history.removeAt(0);
    }
    flags.add(contextual);
    while (flags.length > kTipContextWindow - 1) {
      flags.removeAt(0);
    }

    final nextState = TipRotationState(
      bag: bag,
      history: history,
      contextFlags: flags,
      currentId: picked.id,
      lastShownAtMs: nowMs,
      firstSeenAtMs: state.firstSeenAtMs,
    );
    return TipPick(
      tip: picked,
      contextual: contextual,
      condition: condition,
      nextState: nextState,
    );
  }
}
