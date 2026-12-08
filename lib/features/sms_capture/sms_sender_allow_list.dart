import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'sms_sender.dart';

/// User's explicit decision for a sender.
enum SmsSenderAction {
  /// User trusts this sender — treat as verified even if classifier doesn't know it.
  allow,
  /// User considers this sender spam/promo — always reject.
  block,
  /// No explicit decision yet.
  unknown,
}

/// A single entry in the user's sender allow/block list.
class SmsSenderEntry {
  /// Normalised sender key (same normalisation as [SmsSenderClassifier]).
  final String key;

  /// What the user decided.
  final SmsSenderAction action;

  /// When the decision was made (epoch millis).
  final int decidedAt;

  const SmsSenderEntry({
    required this.key,
    required this.action,
    required this.decidedAt,
  });

  Map<String, Object?> toJson() => {
        'key': key,
        'action': action.name,
        'decidedAt': decidedAt,
      };

  static SmsSenderEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = raw['key']?.toString();
    final actionName = raw['action']?.toString();
    final at = (raw['decidedAt'] as num?)?.toInt();
    if (key == null || key.isEmpty || actionName == null || at == null) {
      return null;
    }
    return SmsSenderEntry(
      key: key,
      action: SmsSenderAction.values.byName(actionName),
      decidedAt: at,
    );
  }
}

/// Device-local, user-maintained allow/block list for SMS senders.
///
/// Keys are the same normalised form used by [SmsSenderClassifier.normalize]
/// so lookups are O(1). The list is capped to prevent unbounded growth.
class SmsSenderAllowListStore {
  static const _key = 'sms_sender_allowlist_v1';
  static const _maxEntries = 500;

  final SharedPreferences sp;

  SmsSenderAllowListStore(this.sp);

  /// Current list, newest decisions first.
  List<SmsSenderEntry> read() {
    final raw = sp.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    final out = <SmsSenderEntry>[];
    for (final item in decoded) {
      final entry = SmsSenderEntry.fromJson(item);
      if (entry != null) out.add(entry);
    }
    out.sort((a, b) => b.decidedAt.compareTo(a.decidedAt));
    return out;
  }

  /// Fast lookup of the user's action for a given normalised sender key.
  SmsSenderAction actionFor(String key) {
    final normalizedKey = SmsSenderClassifier.normalize(key);
    final list = read();
    for (final entry in list) {
      if (entry.key == normalizedKey) return entry.action;
    }
    return SmsSenderAction.unknown;
  }

  /// Add or update a decision for a sender.
  Future<void> setAction(String rawSender, SmsSenderAction action) async {
    final key = SmsSenderClassifier.normalize(rawSender);
    if (key.isEmpty) return;

    final list = [...read()]; // Create mutable copy
    // Remove any existing entry for this key
    list.removeWhere((e) => e.key == key);

    // Add the new decision at the front
    final entry = SmsSenderEntry(
      key: key,
      action: action,
      decidedAt: DateTime.now().millisecondsSinceEpoch,
    );
    list.insert(0, entry);

    // Cap
    final capped = list.length > _maxEntries
        ? list.sublist(0, _maxEntries)
        : list;

    await sp.setString(_key, jsonEncode([for (final e in capped) e.toJson()]));
  }

  /// Remove a decision (returns to unknown).
  Future<void> clearAction(String rawSender) async {
    final key = SmsSenderClassifier.normalize(rawSender);
    if (key.isEmpty) return;
    final list = [...read()]; // Create mutable copy
    list.removeWhere((e) => e.key == key);
    if (list.isEmpty) {
      await sp.remove(_key);
    } else {
      await sp.setString(_key, jsonEncode([for (final e in list) e.toJson()]));
    }
  }

  /// Clear the entire list.
  Future<void> clear() => sp.remove(_key);
}
