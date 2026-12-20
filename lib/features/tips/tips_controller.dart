import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/providers.dart';
import '../settings/language_controller.dart';
import 'tip_context.dart';
import 'tips_catalog.dart';
import 'tips_models.dart';
import 'tips_rotation.dart';

/// Random source for contextual picks and bag shuffles. Tests override it
/// with a seeded [Random] for deterministic rotations.
final tipRandomProvider = Provider<Random>((_) => Random());

/// Immutable UI state for the tip card and tip settings sheet.
class TipsViewState {
  final bool ready;
  final bool enabled;
  final String languageSetting;
  final String lang;
  final Set<String> categories;
  final Set<String> favorites;
  final Tip? tip;
  final bool contextual;
  final int? lastShownAtMs;

  const TipsViewState({
    required this.ready,
    required this.enabled,
    required this.languageSetting,
    required this.lang,
    required this.categories,
    required this.favorites,
    required this.tip,
    required this.contextual,
    required this.lastShownAtMs,
  });

  const TipsViewState.loading()
      : ready = false,
        enabled = false,
        languageSetting = kTipLangAuto,
        lang = 'en',
        categories = const {},
        favorites = const {},
        tip = null,
        contextual = false,
        lastShownAtMs = null;

  bool get isFavorite => tip != null && favorites.contains(tip!.id);

  TipsViewState copyWith({
    bool? enabled,
    String? languageSetting,
    String? lang,
    Set<String>? categories,
    Set<String>? favorites,
    Tip? tip,
    bool? contextual,
    int? lastShownAtMs,
  }) =>
      TipsViewState(
        ready: ready,
        enabled: enabled ?? this.enabled,
        languageSetting: languageSetting ?? this.languageSetting,
        lang: lang ?? this.lang,
        categories: categories ?? this.categories,
        favorites: favorites ?? this.favorites,
        tip: tip ?? this.tip,
        contextual: contextual ?? this.contextual,
        lastShownAtMs: lastShownAtMs ?? this.lastShownAtMs,
      );
}

/// How often an open app rotates the tip even without interaction.
const Duration kTipRotationInterval = Duration(hours: 4);

final tipsControllerProvider =
    NotifierProvider<TipsController, TipsViewState>(TipsController.new);

class TipsController extends Notifier<TipsViewState> {
  bool _openedThisSession = false;
  bool _busy = false;
  bool _disposed = false;

  SharedPreferences get _prefs => ref.read(prefsProvider);

  int _nowIstMs(DateTime Function() clock) =>
      istWallClock(clock()).millisecondsSinceEpoch;

  bool get openedThisSession => _openedThisSession;

  String _validLangSetting(SharedPreferences prefs) {
    final raw = prefs.getString(TipPrefsKeys.lang) ?? kTipLangAuto;
    return raw == kTipLangAuto || kTipLangs.contains(raw) ? raw : kTipLangAuto;
  }

  Set<String> _categories(SharedPreferences prefs, TipCatalog catalog) {
    final stored = prefs.getStringList(TipPrefsKeys.categories);
    final all = catalog.categoryIds.toSet();
    if (stored == null || stored.isEmpty) return all;
    final kept = stored.where(catalog.categoryByIdContains).toSet();
    return kept.isEmpty ? all : kept;
  }

  @override
  TipsViewState build() {
    ref.onDispose(() => _disposed = true);
    // A dependency change (e.g. the catalog finishing loading) re-runs build
    // on this same notifier instance after onDispose fired.
    _disposed = false;
    final prefs = ref.watch(prefsProvider);
    final catalogAsync = ref.watch(tipsCatalogProvider);
    final appLang = ref.watch(languageControllerProvider);
    // Watch context so a change rebuilds state (the tip itself is read from
    // prefs, so nothing jumps unless next() is called).
    ref.watch(tipContextProvider);

    final catalog = catalogAsync.asData?.value;
    if (catalog == null) return const TipsViewState.loading();

    final setting = _validLangSetting(prefs);
    final lang = resolveTipLang(setting, appLang);
    final currentId = prefs.getString(TipPrefsKeys.current);
    final tip = currentId == null ? null : catalog.tip(currentId);
    final favorites = (prefs.getStringList(TipPrefsKeys.favorites) ?? const [])
        .where((id) => catalog.tip(id) != null)
        .toSet();
    return TipsViewState(
      ready: true,
      enabled: prefs.getBool(TipPrefsKeys.enabled) ?? true,
      languageSetting: setting,
      lang: lang,
      categories: _categories(prefs, catalog),
      favorites: favorites,
      tip: tip,
      contextual: tip?.isContextual ?? false,
      lastShownAtMs: prefs.getInt(TipPrefsKeys.lastShownAt),
    );
  }

  /// Rotates to the next tip immediately (tap, pull-to-refresh, 4h timer).
  Future<TipPick?> next() async {
    if (_busy) return null;
    _busy = true;
    try {
      final catalog = await ref.read(tipsCatalogProvider.future);
      if (_disposed) return null;
      final prefs = _prefs;
      final nowMs = _nowIstMs(ref.read(tipClockProvider));
      final stored = TipRotationPrefs(prefs).read();
      final rotation = stored.firstSeenAtMs == null
          ? stored.copyWith(firstSeenAtMs: nowMs)
          : stored;
      final active = ref.read(tipContextProvider);
      final setting = _validLangSetting(prefs);
      final lang = resolveTipLang(setting, ref.read(languageControllerProvider));
      final pick = TipRotationEngine.next(
        catalog: catalog,
        state: rotation,
        enabledCategories: _categories(prefs, catalog),
        activeConditions: active,
        nowMs: nowMs,
        random: ref.read(tipRandomProvider),
      );
      if (pick == null) return null;
      await TipRotationPrefs(prefs).write(pick.nextState);
      if (_disposed) return pick;
      state = TipsViewState(
        ready: true,
        enabled: prefs.getBool(TipPrefsKeys.enabled) ?? true,
        languageSetting: setting,
        lang: lang,
        categories: _categories(prefs, catalog),
        favorites:
            (prefs.getStringList(TipPrefsKeys.favorites) ?? const []).toSet(),
        tip: pick.tip,
        contextual: pick.contextual,
        lastShownAtMs: nowMs,
      );
      return pick;
    } finally {
      _busy = false;
    }
  }

  /// Cold-start rotation: one new tip per app session when tips are on.
  Future<TipPick?> rotateOnOpen() async {
    if (!state.ready || !state.enabled) return null;
    if (_openedThisSession) return null;
    _openedThisSession = true;
    return next();
  }

  /// Called on app resume and by the periodic timer. Rotates only when at
  /// least [every] has passed since the last rotation.
  Future<TipPick?> maybeRotate({Duration every = kTipRotationInterval}) async {
    if (!state.ready || !state.enabled) return null;
    final prefs = _prefs;
    final last = prefs.getInt(TipPrefsKeys.lastShownAt);
    final nowMs = _nowIstMs(ref.read(tipClockProvider));
    if (last != null && nowMs - last < every.inMilliseconds) return null;
    return next();
  }

  Future<void> setEnabled(bool value) async {
    final prefs = _prefs;
    await prefs.setBool(TipPrefsKeys.enabled, value);
    if (_disposed) return;
    state = state.copyWith(enabled: value);
    if (value && state.tip == null) {
      await next();
    }
  }

  Future<void> setLanguage(String setting) async {
    final value =
        setting == kTipLangAuto || kTipLangs.contains(setting)
            ? setting
            : kTipLangAuto;
    final prefs = _prefs;
    await prefs.setString(TipPrefsKeys.lang, value);
    if (_disposed) return;
    final appLang = ref.read(languageControllerProvider);
    state = state.copyWith(
      languageSetting: value,
      lang: resolveTipLang(value, appLang),
    );
  }

  Future<void> setCategories(Set<String> cats) async {
    if (cats.isEmpty) return; // at least one category stays on
    final prefs = _prefs;
    final sorted = cats.toList()..sort();
    await prefs.setStringList(TipPrefsKeys.categories, sorted);
    if (_disposed) return;
    state = state.copyWith(categories: sorted.toSet());
  }

  Future<void> toggleFavorite(String tipId) async {
    final prefs = _prefs;
    final current = (prefs.getStringList(TipPrefsKeys.favorites) ?? const [])
        .toList();
    if (current.contains(tipId)) {
      current.remove(tipId);
    } else {
      current.add(tipId);
    }
    await prefs.setStringList(TipPrefsKeys.favorites, current);
    if (_disposed) return;
    state = state.copyWith(favorites: current.toSet());
  }

  /// Test seam: forget that this session already rotated on open.
  void debugResetSession() => _openedThisSession = false;
}

extension on TipCatalog {
  bool categoryByIdContains(String id) => category(id) != null;
}
