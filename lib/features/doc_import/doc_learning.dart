import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'doc_models.dart';

/// On-device learning store for document extraction field corrections.
///
/// Records explicit user overrides (when a user corrects a field on the review
/// screen) and uses them to rank alternative candidates in future extractions.
/// Pure Dart + JSON — no Flutter imports so it can be unit-tested easily.
class DocLearningModel {
  DocLearningModel._();

  /// Maximum number of field keys to keep (prevents unbounded growth).
  static const maxKeys = 500;

  /// Generates a stable key for a field from its DocFields key and the
  /// document kind (e.g., "loanSanction.principal" or "fixedDeposit.annualRate").
  static String fieldKey(DocKind kind, String field) => '${kind.name}.$field';

  /// Records a user correction for a specific field.
  ///
  /// [chosenDisplay] is the value the user selected (from candidates or typed).
  /// Increments the weight for that value under the field key.
  static void recordCorrection(
    Map<String, Map<String, int>> map,
    String key,
    String chosenDisplay,
  ) {
    if (key.isEmpty || chosenDisplay.trim().isEmpty) return;
    final weights = map.putIfAbsent(key, () => <String, int>{});
    weights[chosenDisplay.trim()] = (weights[chosenDisplay.trim()] ?? 0) + 1;
  }

  /// Returns the learned display values for [key], sorted by weight (desc).
  static List<String> learnedValues(
    Map<String, Map<String, int>> map,
    String key,
  ) {
    final weights = map[key];
    if (weights == null || weights.isEmpty) return const [];
    final entries = weights.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return entries.map((e) => e.key).toList();
  }

  /// True when the model has any learned preference for this field.
  static bool hasLearned(Map<String, Map<String, int>> map, String key) {
    final weights = map[key];
    return weights != null && weights.isNotEmpty;
  }

  /// Drops lowest-weight keys when over [maxKeys].
  static Map<String, Map<String, int>> cap(Map<String, Map<String, int>> map) {
    if (map.length <= maxKeys) return map;
    int totalWeight(Map<String, int> w) => w.values.fold(0, (a, b) => a + b);
    final entries = map.entries.toList()
      ..sort((a, b) {
        final c = totalWeight(a.value).compareTo(totalWeight(b.value));
        if (c != 0) return c;
        return a.key.compareTo(b.key);
      });
    final keep = entries.sublist(entries.length - maxKeys);
    return {for (final e in keep) e.key: Map<String, int>.of(e.value)};
  }

  /// Serializes to compact JSON.
  static String encode(Map<String, Map<String, int>> map) {
    return jsonEncode({
      for (final e in map.entries)
        e.key: e.value,
    });
  }

  /// Parses stored JSON; malformed rows are dropped.
  static Map<String, Map<String, int>>? decode(String raw) {
    if (raw.isEmpty) return null;
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (decoded is! Map) return null;
    final out = <String, Map<String, int>>{};
    for (final e in decoded.entries) {
      final key = e.key.toString();
      if (e.value is! Map) continue;
      final weights = <String, int>{};
      for (final w in (e.value as Map).entries) {
        final display = w.key.toString();
        final count = w.value;
        if (count is! int || count <= 0) continue;
        weights[display] = count;
      }
      if (weights.isNotEmpty) out[key] = weights;
    }
    return out;
  }
}

/// Persistent device-local store for [DocLearningModel].
///
/// Uses SharedPreferences with a versioned key. Corrupt JSON falls back to
/// empty so the app never fails to open because of a bad payload.
class DocLearningStore {
  static const _key = 'doc_learning_v1';

  final SharedPreferences sp;

  DocLearningStore(this.sp);

  /// Current learned corrections.
  Map<String, Map<String, int>> read() {
    final raw = sp.getString(_key);
    if (raw == null || raw.isEmpty) return {};
    return DocLearningModel.decode(raw) ?? {};
  }

  /// Replaces the whole mapping (capped).
  Future<void> write(Map<String, Map<String, int>> map) async {
    final capped = DocLearningModel.cap(map);
    if (capped.isEmpty) {
      await sp.remove(_key);
      return;
    }
    await sp.setString(_key, DocLearningModel.encode(capped));
  }

  /// Records a user correction for a field in a specific document kind.
  Future<void> record(DocKind kind, String field, String chosenDisplay) async {
    final map = read();
    DocLearningModel.recordCorrection(
      map,
      DocLearningModel.fieldKey(kind, field),
      chosenDisplay,
    );
    await write(map);
  }

  /// Returns learned display values for a field, sorted by preference.
  List<String> learnedFor(DocKind kind, String field) {
    final map = read();
    return DocLearningModel.learnedValues(
      map,
      DocLearningModel.fieldKey(kind, field),
    );
  }

  /// True when there's any learned preference for this field.
  bool hasLearned(DocKind kind, String field) {
    final map = read();
    return DocLearningModel.hasLearned(
      map,
      DocLearningModel.fieldKey(kind, field),
    );
  }

  Future<void> clear() => sp.remove(_key);
}