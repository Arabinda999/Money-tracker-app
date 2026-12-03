import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/services/merchant_learning.dart';

/// Durable, device-local store of merchant → category corrections.
///
/// Mirrors [SmsPendingStore]: compact JSON in SharedPreferences, capped so it
/// cannot grow without bound. Corrections are recorded after the ledger write
/// and never block the save — the user is never held up by a learning write.
class MerchantLearningStore {
  static const _key = 'merchant_learning_v1';

  final SharedPreferences sp;

  MerchantLearningStore(this.sp);

  /// Current corrections. Corrupt JSON falls back to empty so the app never
  /// fails to open because of a bad payload.
  Map<String, Map<int, int>> read() {
    final raw = sp.getString(_key);
    if (raw == null || raw.isEmpty) return {};
    return MerchantLearningModel.decode(raw) ?? {};
  }

  /// Replace the whole mapping (capped).
  Future<void> write(Map<String, Map<int, int>> map) async {
    final capped = MerchantLearningModel.cap(map);
    if (capped.isEmpty) {
      await sp.remove(_key);
      return;
    }
    await sp.setString(_key, MerchantLearningModel.encode(capped));
  }

  /// Bump the correction count for [key] → [categoryId].
  Future<void> record(String key, int categoryId) async {
    final map = read();
    MerchantLearningModel.recordCorrection(map, key, categoryId);
    await write(map);
  }

  Future<void> clear() => sp.remove(_key);
}
