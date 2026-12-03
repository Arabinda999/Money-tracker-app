import 'dart:convert';

import '../models/enums.dart';
import 'category_input.dart';

/// On-device model that learns a merchant → category mapping from explicit
/// user corrections.
///
/// When the user changes a transaction's category (or overrides the
/// auto-suggestion on a new entry), we remember that the note's merchant
/// belongs to that category. The mapping is stored as weighted counts
/// (correction count per category), so a later re-correction shifts the
/// preference toward the newest explicit intent. It is the highest-priority
/// signal in [SmartSuggest] because it encodes explicit user intent rather
/// than a passive guess.
///
/// Pure Dart + JSON-serializable — no Flutter or drift imports.
class MerchantLearningModel {
  MerchantLearningModel._();

  /// Safety cap so the mapping cannot grow without bound.
  static const maxKeys = 300;

  /// Derives a stable merchant key from a note.
  ///
  /// If the note contains any category keyword (>=3 chars), the longest
  /// matching keyword is used ("swiggy order #1234" → "swiggy"). Otherwise
  /// the full normalized note is used ("rent", "salary").
  static String keyFor(String note, List<CategoryInput> categories) {
    final n = _norm(note);
    if (n.isEmpty) return '';
    String? best;
    var bestLen = 0;
    for (final c in categories) {
      for (final kw in c.keywords.split(',')) {
        final k = _norm(kw);
        if (k.length < 3) continue;
        if (n.contains(k) && k.length > bestLen) {
          best = k;
          bestLen = k.length;
        }
      }
    }
    return best ?? n;
  }

  /// Bumps the correction count for [categoryId] under [key].
  static void recordCorrection(
    Map<String, Map<int, int>> map,
    String key,
    int categoryId,
  ) {
    if (key.isEmpty || categoryId <= 0) return;
    final weights = map.putIfAbsent(key, () => <int, int>{});
    weights[categoryId] = (weights[categoryId] ?? 0) + 1;
  }

  /// Highest-weight learned category for [key] that matches [kind].
  ///
  /// Ties break toward the higher category id for determinism. Returns null
  /// when the merchant has no learned category of the matching kind.
  static int? bestCategoryFor(
    Map<String, Map<int, int>> map,
    String key,
    CategoryKind kind,
    List<CategoryInput> categories,
  ) {
    final weights = map[key];
    if (weights == null || weights.isEmpty) return null;
    int? bestId;
    var bestWeight = 0;
    final ids = weights.keys.toList()..sort();
    for (final cid in ids) {
      final w = weights[cid] ?? 0;
      if (w <= 0) continue;
      final cat = _catById(categories, cid);
      if (cat == null || cat.kind != kind) continue;
      if (w > bestWeight ||
          (w == bestWeight && (bestId == null || cid > bestId))) {
        bestId = cid;
        bestWeight = w;
      }
    }
    return bestId;
  }

  /// True when the learned model has a winning entry for this note/kind.
  ///
  /// Used by the sheet to explain why a suggestion was made.
  static bool hasWinner(
    Map<String, Map<int, int>> map,
    String note,
    CategoryKind kind,
    List<CategoryInput> categories,
  ) {
    if (map.isEmpty) return false;
    final key = keyFor(note, categories);
    return bestCategoryFor(map, key, kind, categories) != null;
  }

  /// Drops the lowest-weight keys when over [maxKeys], tie-broken by key so
  /// the kept set is deterministic.
  static Map<String, Map<int, int>> cap(Map<String, Map<int, int>> map) {
    if (map.length <= maxKeys) return map;
    int totalWeight(Map<int, int> w) => w.values.fold(0, (a, b) => a + b);
    final entries = map.entries.toList()
      ..sort((a, b) {
        final c = totalWeight(a.value).compareTo(totalWeight(b.value));
        if (c != 0) return c;
        return a.key.compareTo(b.key);
      });
    final keep = entries.sublist(entries.length - maxKeys);
    return {for (final e in keep) e.key: Map<int, int>.of(e.value)};
  }

  /// Serializes the map to compact JSON. Keys (merchant/category ids) are
  /// stringified because JSON object keys are always strings.
  static String encode(Map<String, Map<int, int>> map) {
    return jsonEncode({
      for (final e in map.entries)
        e.key: {for (final w in e.value.entries) '${w.key}': w.value},
    });
  }

  /// Parses stored JSON; malformed rows are dropped. Returns null when the
  /// payload is unusable so the store can fall back to empty.
  static Map<String, Map<int, int>>? decode(String raw) {
    if (raw.isEmpty) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    final out = <String, Map<int, int>>{};
    for (final e in decoded.entries) {
      final key = e.key.toString();
      if (e.value is! Map) continue;
      final weights = <int, int>{};
      for (final w in (e.value as Map).entries) {
        final id = int.tryParse(w.key.toString());
        final count = w.value;
        if (id == null || count is! int || count <= 0) continue;
        weights[id] = count;
      }
      if (weights.isNotEmpty) out[key] = weights;
    }
    return out;
  }

  static String _norm(String s) =>
      s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');

  static CategoryInput? _catById(List<CategoryInput> cats, int id) {
    for (final c in cats) {
      if (c.id == id) return c;
    }
    return null;
  }
}
