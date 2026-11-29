import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'sms_parser.dart';

/// Durable, device-local queue of parsed SMS drafts.
///
/// Auto-scan runs while the user is elsewhere (app open/resume), so the parsed
/// candidates must outlive that moment: they are stored as compact JSON in
/// SharedPreferences and shown in the review queue on the next visit. Nothing
/// is ever inserted into the ledger from here — the user still taps **Add**.
///
/// The list is capped so it cannot grow without bound, and raw bodies never
/// leave the device.
class SmsPendingStore {
  static const _key = 'sms_pending_candidates_v1';
  static const _lastScanKey = 'sms_last_auto_scan_v1';

  /// Keep the newest drafts; older ones fall off first.
  static const maxCandidates = 200;

  final SharedPreferences sp;

  SmsPendingStore(this.sp);

  /// Cached drafts, newest first. Corrupt JSON or individual bad rows are
  /// ignored so the review queue never fails to open.
  List<SmsCandidate> read() {
    final raw = sp.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    final out = <SmsCandidate>[];
    for (final item in decoded) {
      final candidate = SmsCandidate.fromJson(item);
      if (candidate != null) out.add(candidate);
    }
    out.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return out;
  }

  int get count => read().length;

  /// Replace the queue. Duplicate message ids collapse to the newest parse and
  /// the list is capped at [maxCandidates].
  Future<void> write(Iterable<SmsCandidate> candidates) async {
    final byId = <String, SmsCandidate>{};
    for (final candidate in candidates) {
      byId[candidate.messageId] = candidate;
    }
    final list = byId.values.toList()
      ..sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    final capped = list.length > maxCandidates
        ? list.sublist(0, maxCandidates)
        : list;
    if (capped.isEmpty) {
      await sp.remove(_key);
      return;
    }
    await sp.setString(
      _key,
      jsonEncode([for (final candidate in capped) candidate.toJson()]),
    );
  }

  /// Add freshly parsed drafts while keeping older cached ones that are still
  /// inside their own scan window.
  Future<void> merge(Iterable<SmsCandidate> candidates) =>
      write([...read(), ...candidates]);

  Future<void> remove(String messageId) async {
    final current = read();
    final kept = [
      for (final candidate in current)
        if (candidate.messageId != messageId) candidate,
    ];
    if (kept.length == current.length) return;
    await write(kept);
  }

  Future<void> removeAll(Iterable<String> messageIds) async {
    final ids = messageIds.toSet();
    final current = read();
    final kept = [
      for (final candidate in current)
        if (!ids.contains(candidate.messageId)) candidate,
    ];
    if (kept.length == current.length) return;
    await write(kept);
  }

  Future<void> clear() => sp.remove(_key);

  /// When the last background scan ran, used to throttle re-scans.
  DateTime? get lastAutoScanAt {
    final millis = sp.getInt(_lastScanKey);
    return millis == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(millis);
  }

  Future<void> markAutoScanAt(DateTime at) =>
      sp.setInt(_lastScanKey, at.millisecondsSinceEpoch);

  Future<void> clearAutoScanStamp() => sp.remove(_lastScanKey);
}
