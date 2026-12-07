import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db.dart';
import '../../features/settings/theme_controller.dart';
import 'sync_engine.dart';
import 'sync_service.dart';

/// App-lifetime instance of [SyncService]. Initializes lazily.
final syncServiceProvider = FutureProvider<SyncService>((ref) async {
  final db = ref.watch(dbProvider);
  final store = ref.watch(settingsStoreProvider);
  return openSyncService(db: db, store: store);
});

/// Async state for sync status card.
final syncStatusProvider = FutureProvider<SyncStats?>((ref) async {
  final service = await ref.watch(syncServiceProvider.future);
  if (!service.configured || !service.unlocked) return null;
  return service.storedStatus();
});

/// Pending conflict count provider.
final syncConflictCountProvider = FutureProvider<int>((ref) async {
  final service = await ref.watch(syncServiceProvider.future);
  if (!service.configured || !service.unlocked) return 0;
  final conflicts = await service.conflicts();
  return conflicts.length;
});
