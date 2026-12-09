import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/theme_controller.dart';
import 'sms_pending_store.dart';
import 'sms_processed_store.dart';
import 'sms_reader.dart';
import 'sms_scan_service.dart';
import 'sms_sender_allow_list.dart';

/// Android inbox bridge. Overridden in tests with a fake reader.
final smsReaderProvider = Provider<SmsReader>((ref) => const SmsReader());

/// Whether this build declares SMS inbox permissions at all. Used by the home
/// shortcut to say "Scan SMS" (sideload) or "Import SMS" (Play) honestly.
final smsInboxCapabilityProvider = FutureProvider<bool>((ref) async {
  return ref.watch(smsReaderProvider).hasInboxCapability();
});

/// Device-local set of SMS ids already handled by the user.
final smsProcessedStoreProvider = Provider<SmsProcessedStore>(
  (ref) => SmsProcessedStore(ref.watch(prefsProvider)),
);

/// Device-local queue of parsed drafts that are waiting for review.
final smsPendingStoreProvider = Provider<SmsPendingStore>(
  (ref) => SmsPendingStore(ref.watch(prefsProvider)),
);

/// Reading + parsing + caching pipeline.
final smsScanServiceProvider = Provider<SmsScanService>((ref) {
  return SmsScanService(
    reader: ref.watch(smsReaderProvider),
    processed: ref.watch(smsProcessedStoreProvider),
    pending: ref.watch(smsPendingStoreProvider),
    allowList: ref.watch(smsSenderAllowListProvider),
  );
});

/// Number of unreviewed SMS drafts. Drives the home-screen badge.
///
/// Auto-scan is opt-in: when enabled it refreshes at most once per cooldown
/// (app open/resume). It never prompts for permission and never surfaces an
/// error badge — if the scan fails or access was revoked, cached drafts remain
/// visible and the user can still review them after granting access again.
final smsAutoScanProvider = FutureProvider<int>((ref) async {
  final service = ref.watch(smsScanServiceProvider);
  final reader = service.reader;
  final enabled = ref.watch(themeControllerProvider).smsAutoScan;

  if (!reader.isSupported) return 0;
  if (!await reader.hasPermission()) return 0;

  // Turning auto-scan off must not hide drafts the user has not reviewed yet.
  if (!enabled) return (await service.loadPending()).length;

  final refreshed = await service.autoScan();
  return refreshed.length;
});

/// Background SMS capture provider. Only runs when enabled in settings
/// and RECEIVE_SMS permission is granted.
///
/// Drains the native queue populated by SmsReceiver, parses, and merges
/// into the pending store. Returns the new total count of pending drafts.
final smsBackgroundCaptureProvider = FutureProvider<int>((ref) async {
  final service = ref.watch(smsScanServiceProvider);
  final reader = service.reader;
  final enabled = ref.watch(themeControllerProvider).smsBackgroundCapture;

  if (!reader.isSupported) return (await service.loadPending()).length;
  if (!enabled) return (await service.loadPending()).length;
  if (!await reader.hasReceivePermission()) return (await service.loadPending()).length;

  final refreshed = await service.drainIncoming();
  return refreshed.length;
});

/// User's allow/block list for SMS senders.
final smsSenderAllowListProvider = Provider<SmsSenderAllowListStore>((ref) {
  return SmsSenderAllowListStore(ref.watch(prefsProvider));
});
