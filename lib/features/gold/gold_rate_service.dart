/// Gold rate service for fetching live rates (MCX/IBJA) with offline caching.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:arabinda_money/features/gold/gold_providers.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

/// Gold rate service for refreshing rates
class GoldRateService {
  GoldRateService(this._ref);

  final Ref _ref;
  static const _cacheKey = 'gold_rate_cached';
  static const _cacheTimeKey = 'gold_rate_cached_time';
  static const _cacheDurationHours = 6; // Cache for 6 hours

  /// Get cached rate if not stale
  Future<int?> _getCachedRate() async {
    final prefs = _ref.read(prefsProvider);
    final cached = prefs.getInt(_cacheKey);
    final cachedTime = prefs.getInt(_cacheTimeKey);

    if (cached == null || cachedTime == null) return null;

    final age = DateTime.now().millisecondsSinceEpoch - cachedTime;
    if (age > _cacheDurationHours * 60 * 60 * 1000) return null;

    return cached;
  }

  /// Fetch fresh rate from API (placeholder for real implementation)
  Future<void> refresh() async {
    try {
      final rate = await _fetchFromApi();
      await _cacheRate(rate);
      _ref.read(goldRateProvider.notifier).setRate(rate);
    } catch (e) {
      // On error, try to return cached rate
      final cached = await _getCachedRate();
      if (cached != null) {
        _ref.read(goldRateProvider.notifier).setRate(cached);
      } else {
        _ref.read(goldRateProvider.notifier).setRate(650000);
      }
    }
  }

  /// Simulated API fetch - replace with real implementation
  Future<int> _fetchFromApi() async {
    await Future.delayed(const Duration(milliseconds: 500));
    // In production, fetch from:
    // - MCX Gold futures
    // - IBJA (Indian Bullion & Jewellers Association)
    // - Bank gold rates
    // Return 24K equivalent rate in paise/gram
    return 650000 + (DateTime.now().millisecondsSinceEpoch % 50000);
  }

  /// Cache the rate locally
  Future<void> _cacheRate(int rate) async {
    final prefs = _ref.read(prefsProvider);
    await prefs.setInt(_cacheKey, rate);
    await prefs.setInt(_cacheTimeKey, DateTime.now().millisecondsSinceEpoch);
  }

  /// Manually set rate (for testing/offline)
  Future<void> setRate(int rate) async {
    await _cacheRate(rate);
    _ref.read(goldRateProvider.notifier).setRate(rate);
  }
}

/// Provider for the rate service
final goldRateServiceProvider = Provider<GoldRateService>((ref) {
  return GoldRateService(ref);
});