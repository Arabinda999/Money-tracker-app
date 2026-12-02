/// Riverpod providers for Gold Tracker.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:arabinda_money/data/db/db.dart';
import 'package:arabinda_money/data/repositories/gold_repository.dart';
import 'package:arabinda_money/domain/models/gold_holding.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

/// Shared Prefs keys for the user-set 24K gold rate.
const kGoldRateCacheKey = 'gold_rate_cached';
const kGoldRateCacheTimeKey = 'gold_rate_cached_time';

/// Fallback rate: ₹6,500 per gram of 24K gold, in paise.
const kDefaultGoldRatePerGramMinor = 650000;

/// A user-entered rate is shown as "manual" after this many hours so the
/// valuation is never mistaken for a live quote.
const kGoldRateStaleAfterHours = 24;

/// Gold repository provider
final goldRepositoryProvider = Provider<GoldRepository>((ref) {
  final db = ref.watch(dbProvider);
  return GoldRepository(db);
});

/// Stream of all gold holdings
final goldHoldingsStreamProvider = StreamProvider<List<GoldHolding>>((ref) {
  final repo = ref.watch(goldRepositoryProvider);
  return repo.watchAll();
});

/// Stream of active (unsold) gold holdings
final activeGoldHoldingsStreamProvider = StreamProvider<List<GoldHolding>>((
  ref,
) {
  final repo = ref.watch(goldRepositoryProvider);
  return repo.watchActive();
});

/// Stream of sold gold holdings
final soldGoldHoldingsStreamProvider = StreamProvider<List<GoldHolding>>((ref) {
  final repo = ref.watch(goldRepositoryProvider);
  return repo.watchSold();
});

/// Current gold rate per gram (24K equivalent) in minor units (paise).
///
/// The app is offline and has no bullion feed, so this is always a rate the
/// user entered (or the documented ₹6,500/g fallback). It is loaded from
/// SharedPreferences so a restart does not silently reset the valuation.
class GoldRateController extends Notifier<int> {
  @override
  int build() {
    final prefs = ref.watch(prefsProvider);
    return prefs.getInt(kGoldRateCacheKey) ?? kDefaultGoldRatePerGramMinor;
  }

  void setRate(int rate) => state = rate;
}

final goldRateProvider = NotifierProvider<GoldRateController, int>(
  GoldRateController.new,
);

/// Gold portfolio summary computed from holdings + current rate
final goldPortfolioSummaryProvider = Provider<GoldPortfolioSummary>((ref) {
  final holdings = ref.watch(activeGoldHoldingsStreamProvider).value ?? [];
  final rate = ref.watch(goldRateProvider);
  return GoldPortfolioSummary(
    holdings: holdings,
    currentRatePerGramMinor: rate,
    asOf: DateTime.now(),
  );
});

/// Controller for gold operations
final goldControllerProvider = Provider<GoldController>((ref) {
  return GoldController(ref.read(goldRepositoryProvider));
});

class GoldController {
  GoldController(this._repo);

  final GoldRepository _repo;

  Future<int> addHolding(GoldHolding holding) => _repo.insert(holding);

  Future<bool> updateHolding(GoldHolding holding) => _repo.update(holding);

  Future<int> deleteHolding(int id) => _repo.delete(id);

  Future<int> markSold({
    required int id,
    required String soldDateKey,
    required int soldPricePerGramMinor,
  }) => _repo.markSold(
    id: id,
    soldDateKey: soldDateKey,
    soldPricePerGramMinor: soldPricePerGramMinor,
  );
}
