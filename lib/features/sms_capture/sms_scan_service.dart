import 'sms_parser.dart';
import 'sms_pending_store.dart';
import 'sms_processed_store.dart';
import 'sms_reader.dart';
import 'sms_sender_allow_list.dart';

/// Orchestrates reading, parsing and caching SMS drafts.
///
/// The reader stays a thin platform bridge and the parser stays pure; this
/// service owns the small amount of state that connects them:
/// * filter out messages the user already handled,
/// * de-duplicate by message id,
/// * cache parsed drafts so auto-scan results survive until the next visit,
/// * throttle background scans so resuming the app cannot hammer the inbox.
class SmsScanService {
  /// Background scans only look at the recent window so app-open stays cheap.
  static const autoScanDays = 7;

  /// Do not re-read the inbox more than once per window on resume.
  static const autoScanCooldown = Duration(minutes: 15);

  final SmsReader reader;
  final SmsProcessedStore processed;
  final SmsPendingStore pending;
  final SmsTransactionParser parser;
  final SmsSenderAllowListStore? allowList;

  SmsScanService({
    required this.reader,
    required this.processed,
    required this.pending,
    this.parser = const SmsTransactionParser(),
    this.allowList,
  });

  /// Read [days] of inbox messages and return unhandled payment candidates,
  /// newest first. Does not persist anything.
  Future<List<SmsCandidate>> scan({int days = 30}) async {
    final messages = await reader.readMessages(days: days);
    final handled = processed.ids();
    final seen = <String>{};
    final out = <SmsCandidate>[];
    for (final message in messages) {
      if (handled.contains(message.id) || !seen.add(message.id)) continue;
      final candidate = parser.parseWithAllowList(message, allowList);
      if (candidate != null) out.add(candidate);
    }
    out.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return out;
  }

  /// Cached drafts, with anything already handled dropped (defensive: the
  /// queue is also pruned on add/dismiss).
  Future<List<SmsCandidate>> loadPending() async {
    final cached = pending.read();
    final handled = processed.ids();
    final kept = [
      for (final candidate in cached)
        if (!handled.contains(candidate.messageId)) candidate,
    ];
    if (kept.length != cached.length) await pending.write(kept);
    return kept;
  }

  /// Background-friendly refresh used by app open/resume.
  ///
  /// Returns cached drafts (never an error) and only reads the inbox when the
  /// cooldown has elapsed. Permission is checked but never requested here.
  Future<List<SmsCandidate>> autoScan({
    int days = autoScanDays,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now();
    final last = pending.lastAutoScanAt;
    if (last != null && current.difference(last) < autoScanCooldown) {
      return loadPending();
    }
    if (!reader.isSupported) return loadPending();
    if (!await reader.hasPermission()) return loadPending();
    try {
      final found = await scan(days: days);
      await pending.merge(found);
    } on SmsReadException {
      // Permission may have been revoked mid-session or the inbox is busy.
      // Keep existing drafts and retry after the cooldown.
    }
    await pending.markAutoScanAt(current);
    return loadPending();
  }

  /// Drains the native background SMS queue (populated by SmsReceiver),
  /// parses, dedups, and merges into the pending store.
  ///
  /// Called on app resume when background capture is enabled. Does not
  /// auto-insert transactions — parsed candidates stay in the pending store
  /// for the user to review.
  Future<List<SmsCandidate>> drainIncoming() async {
    if (!reader.isSupported) return loadPending();
    if (!await reader.hasReceivePermission()) return loadPending();

    final incoming = await reader.drainPending();
    if (incoming.isEmpty) return loadPending();

    final handled = processed.ids();
    final seen = <String>{};
    final out = <SmsCandidate>[];

    for (final message in incoming) {
      if (handled.contains(message.id) || !seen.add(message.id)) continue;
      final candidate = parser.parseWithAllowList(message, allowList);
      if (candidate != null) out.add(candidate);
    }

    if (out.isNotEmpty) {
      await pending.merge(out);
    }

    return loadPending();
  }

  /// Replace the cache with everything a manual scan just parsed.
  ///
  /// Also stamps the read time so the badge provider does not immediately
  /// re-scan the inbox right after a manual refresh.
  Future<void> saveDrafts(Iterable<SmsCandidate> drafts, {DateTime? at}) async {
    await pending.write(drafts);
    await pending.markAutoScanAt(at ?? DateTime.now());
  }

  /// Mark one message handled (added or dismissed) and drop its draft.
  Future<void> markHandled(String messageId) async {
    await processed.markProcessed(messageId);
    await pending.remove(messageId);
  }

  Future<void> clearDrafts() async {
    await pending.clear();
    await pending.clearAutoScanStamp();
  }
}
