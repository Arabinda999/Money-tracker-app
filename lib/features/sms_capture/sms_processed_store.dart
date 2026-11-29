import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which SMS messages the user already added or dismissed.
///
/// Stored in SharedPreferences (device-local, cheap, no schema change). The
/// list is capped so it cannot grow without bound; the cap is far larger than
/// the inbox window the scanner reads.
class SmsProcessedStore {
  static const _key = 'sms_processed_ids_v1';
  static const _maxIds = 2000;

  final SharedPreferences sp;

  SmsProcessedStore(this.sp);

  Set<String> ids() => (sp.getStringList(_key) ?? const <String>[]).toSet();

  bool contains(String id) => ids().contains(id);

  Future<void> markProcessed(String id) => markAll([id]);

  Future<void> markAll(Iterable<String> newIds) async {
    final list = [...(sp.getStringList(_key) ?? const <String>[])];
    final seen = list.toSet();
    var changed = false;
    for (final id in newIds) {
      if (id.isEmpty || !seen.add(id)) continue;
      list.add(id);
      changed = true;
    }
    if (!changed) return;
    if (list.length > _maxIds) {
      list.removeRange(0, list.length - _maxIds);
    }
    await sp.setStringList(_key, list);
  }

  Future<void> clear() => sp.remove(_key);
}
