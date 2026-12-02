/// Gold rate service: a user-entered 24K reference rate, cached on-device.
///
/// This app is offline and has no licence or contract for a live bullion feed
/// (MCX/IBJA), so it deliberately does **not** fabricate one. The user sets the
/// current 24K rate — from a jeweller, a newspaper, or IBJA — and that number
/// drives every valuation until they update it.
///
/// A previously saved rate is reused across restarts (see
/// [GoldRateController]); [isStale] tells the UI when it is old enough to be
/// labelled as such.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arabinda_money/features/gold/gold_providers.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

/// Stores and reloads the manual gold rate.
class GoldRateService {
  GoldRateService(this._ref);

  final Ref _ref;

  /// Cached rate if one was ever saved, regardless of age.
  int? get savedRate => _ref.read(prefsProvider).getInt(kGoldRateCacheKey);

  /// When the saved rate was last set (null if never).
  DateTime? get savedAt {
    final ms = _ref.read(prefsProvider).getInt(kGoldRateCacheTimeKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// True when no rate was ever set, or the saved one is older than
  /// [kGoldRateStaleAfterHours].
  bool get isStale {
    final at = savedAt;
    if (at == null) return true;
    return DateTime.now().difference(at).inHours >= kGoldRateStaleAfterHours;
  }

  /// Persists a user-entered 24K rate (paise per gram) and publishes it.
  ///
  /// Throws [ArgumentError] for non-positive values so a typo can never make
  /// the whole portfolio worth ₹0.
  Future<void> setManualRate(int paisePerGram) async {
    if (paisePerGram <= 0) {
      throw ArgumentError.value(paisePerGram, 'paisePerGram', 'must be > 0');
    }
    final prefs = _ref.read(prefsProvider);
    await prefs.setInt(kGoldRateCacheKey, paisePerGram);
    await prefs.setInt(
      kGoldRateCacheTimeKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    _ref.read(goldRateProvider.notifier).setRate(paisePerGram);
  }

  /// Re-reads the saved rate into the provider (e.g. after app resume).
  ///
  /// Does nothing when no rate has been saved; the provider already holds the
  /// documented fallback.
  void reload() {
    final saved = savedRate;
    if (saved != null && saved > 0) {
      _ref.read(goldRateProvider.notifier).setRate(saved);
    }
  }
}

/// Provider for the rate service.
final goldRateServiceProvider = Provider<GoldRateService>((ref) {
  return GoldRateService(ref);
});
