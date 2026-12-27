import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/db/app_database.dart';
import '../../data/prefs/settings_store.dart';
import 'recovery_phrase.dart';
import 'snapshot_retention.dart';
import 'sync_backend.dart';
import 'sync_crypto.dart';
import 'sync_engine.dart';
import 'sync_snapshot_service.dart';
import 'sync_uuid.dart';

class SyncServiceException implements Exception {
  final String message;
  const SyncServiceException(this.message);
  @override
  String toString() => message;
}

/// Higher-level sync/backup facade used by the Backup & Sync screen.
///
/// Nothing happens unless the user explicitly enables sync. Guest/offline
/// remains the default and is fully functional.
class SyncService {
  final AppDatabase db;
  final SettingsStore store;
  final FlutterSecureStorage secure;
  final Directory documents;
  final DateTime Function() now;

  SyncVault? _vault;
  String? _deviceId;

  static const _dekKey = 'amb_sync_dek_v1';
  SyncService({
    required this.db,
    required this.store,
    required this.secure,
    required this.documents,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  bool get configured => store.syncEnabled && _vaultExists;
  bool get unlocked => _vault != null;
  String? get folder => store.syncFolder;
  SyncVault get vault {
    final v = _vault;
    if (v == null) throw const SyncServiceException('Sync is locked.');
    return v;
  }

  String get deviceId {
    final existing = _deviceId ?? store.syncDeviceId;
    if (existing != null && existing.isNotEmpty) {
      _deviceId = existing;
      return existing;
    }
    final id = Uuid7.next();
    _deviceId = id;
    store.setSyncDeviceId(id);
    return id;
  }

  String get deviceName => store.syncDeviceName ?? 'This phone';

  File get _localVaultFile => File('${documents.path}/sync/vault.json');

  Directory get remoteDirectory =>
      Directory(store.syncFolder ?? '${documents.path}/sync/remote');

  File get _remoteVaultFile => File('${remoteDirectory.path}/vault.json');

  bool get _vaultExists =>
      _localVaultFile.existsSync() || _remoteVaultFile.existsSync();

  Directory get _syncRoot => Directory('${documents.path}/sync');

  Future<void> init() async {
    final savedId = store.syncDeviceId;
    if (savedId == null || savedId.isEmpty) {
      _deviceId = Uuid7.next();
      await store.setSyncDeviceId(_deviceId!);
    } else {
      _deviceId = savedId;
    }
    if (store.syncDeviceName == null) {
      final platform = defaultTargetPlatform == TargetPlatform.android
          ? 'Android phone'
          : defaultTargetPlatform == TargetPlatform.iOS
          ? 'iPhone'
          : 'This device';
      await store.setSyncDeviceName(platform);
    }
    // Pull the vault from the sync folder when this is a fresh install.
    if (!_localVaultFile.existsSync() && _remoteVaultFile.existsSync()) {
      await _localVaultFile.parent.create(recursive: true);
      await _localVaultFile.writeAsString(
        await _remoteVaultFile.readAsString(),
        flush: true,
      );
    }
    if (!_localVaultFile.existsSync()) return;
    try {
      final cached = await secure.read(key: _dekKey);
      if (cached == null || cached.isEmpty) return;
      final key = base64Decode(cached);
      final json = await _localVaultFile.readAsString();
      _vault = SyncVault.fromStoredKey(json, Uint8List.fromList(key));
    } catch (_) {
      _vault = null;
      await secure.delete(key: _dekKey);
    }
  }

  /// First-time setup. Returns the recovery phrase exactly once; the caller
  /// must show it before continuing.
  Future<SyncVaultData> enable(String passphrase) async {
    if (passphrase.trim().length < 8) {
      throw const SyncServiceException(
        'Use a passphrase of at least 8 characters.',
      );
    }
    final data = await SyncVault.create(passphrase);
    _vault = data.vault;
    await _persistVault(data.vault);
    await secure.write(key: _dekKey, value: base64Encode(data.vault.dataKey));
    await store.setSyncEnabled(true);
    await store.setSyncConsentAt(now().millisecondsSinceEpoch);
    await (await _engine()).registerThisDevice();
    return data;
  }

  Future<void> unlock({String? passphrase, String? recoveryPhrase}) async {
    final json = await _readVaultJson();
    final vault = await SyncVault.unlock(
      json,
      passphrase: passphrase,
      recoveryPhrase: recoveryPhrase,
    );
    _vault = vault;
    await _persistVault(vault);
    await secure.write(key: _dekKey, value: base64Encode(vault.dataKey));
    await store.setSyncEnabled(true);
    await (await _engine()).registerThisDevice();
  }

  Future<void> lock() async {
    _vault = null;
    await secure.delete(key: _dekKey);
  }

  /// True when a vault.json (a valid encrypted backup) is present in the
  /// given folder, or in the current sync folder when [folderPath] is null.
  Future<bool> remoteVaultExists({String? folderPath}) async {
    final dir = Directory(
      folderPath ??
          store.syncFolder ??
          '${documents.path}/sync/remote',
    );
    return File('${dir.path}/vault.json').exists();
  }

  /// Pairs this device with an existing encrypted backup in [folderPath].
  ///
  /// Used on a fresh install (or a second phone): the user points at the
  /// folder that already holds the vault and supplies their passphrase or
  /// 24-word recovery key. After a successful unlock the device is registered
  /// and a sync is triggered so the local DB is populated.
  Future<void> pairWithVault({
    required String folderPath,
    String? passphrase,
    String? recoveryPhrase,
  }) async {
    if (passphrase == null && (recoveryPhrase == null || recoveryPhrase.isEmpty)) {
      throw const SyncServiceException(
        'Enter your passphrase or recovery key.',
      );
    }
    await store.setSyncFolder(folderPath);
    if (!await _remoteVaultFile.exists()) {
      throw const SyncServiceException(
        'No encrypted backup found in that folder. Choose the folder that '
        'holds your vault.json, or start fresh.',
      );
    }
    final json = await _remoteVaultFile.readAsString();
    final vault = await SyncVault.unlock(
      json,
      passphrase: passphrase,
      recoveryPhrase: recoveryPhrase,
    );
    _vault = vault;
    await _localVaultFile.parent.create(recursive: true);
    await _localVaultFile.writeAsString(json, flush: true);
    await secure.write(key: _dekKey, value: base64Encode(vault.dataKey));
    await store.setSyncEnabled(true);
    await (await _engine()).registerThisDevice();
    // Prime the local copy of any remote ops so the first sync merges.
    await syncNow();
  }

  Future<void> changePassphrase(String current, String next) async {
    final updated = await vault.changePassphrase(current, next);
    _vault = updated;
    await _persistVault(updated);
  }

  Future<String> replaceRecoveryPhrase() async {
    final phrase = generateRecoveryPhrase();
    final updated = await vault.replaceRecoveryPhrase(phrase);
    _vault = updated;
    await _persistVault(updated);
    return phrase;
  }

  Future<void> setFolder(String? path) async {
    await store.setSyncFolder(path);
    if (_vault != null) await _persistVault(_vault!);
  }

  Future<SyncEngine> _engine() async => SyncEngine(
    db: db,
    vault: vault,
    backend: FolderSyncBackend(remoteDirectory),
    deviceId: deviceId,
    deviceName: deviceName,
    now: now,
  );

  /// Capture, upload, pull and merge. Also takes any due daily/weekly/monthly
  /// snapshot first, so a bad merge can always be undone from a local version.
  Future<SyncStats> syncNow() async {
    await ensureDueSnapshots();
    final engine = await _engine();
    return engine.syncNow();
  }

  Future<SyncStats?> storedStatus() async {
    final row = await (db.select(
      db.syncKv,
    )..where((t) => t.key.equals('last.status'))).getSingleOrNull();
    return SyncStats.fromJson(row?.value);
  }

  Future<int> pendingOutbox() async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS c FROM sync_outbox')
        .getSingle();
    return (row.data['c'] as num?)?.toInt() ?? 0;
  }

  Future<List<SyncConflict>> conflicts() async {
    final engine = await _engine();
    return engine.pendingConflicts();
  }

  Future<void> resolveKeepLocal(int id) async {
    await (await _engine()).resolveKeepLocal(id);
  }

  Future<void> resolveUseRemote(int id) async {
    await (await _engine()).resolveUseRemote(id);
  }

  Future<List<SyncDevice>> devices() async {
    final engine = await _engine();
    return engine.devices();
  }

  Future<void> revokeDevice(String id) async {
    await (await _engine()).revokeDevice(id);
  }

  // -------------------------------------------------------------------------
  // Snapshots
  // -------------------------------------------------------------------------

  Future<SyncSnapshotService> snapshots() async =>
      SyncSnapshotService(db: db, vault: vault, root: _syncRoot, now: now);

  Future<int> ensureDueSnapshots() async {
    if (_vault == null) return 0;
    return (await snapshots()).ensureDue();
  }

  Future<SyncSnapshot> createSnapshot({String? label}) async =>
      (await snapshots()).create(SnapshotKind.manual, label: label);

  Future<void> restoreSnapshot(SyncSnapshot row) async =>
      (await snapshots()).restore(row);

  Future<void> deleteSnapshot(int id) async => (await snapshots()).delete(id);

  Future<Uint8List> exportSnapshot(SyncSnapshot row) async =>
      (await snapshots()).readFile(row);

  Future<SyncSnapshot> importSnapshot(Uint8List bytes) async =>
      (await snapshots()).import(bytes, label: 'Imported');

  // -------------------------------------------------------------------------
  // Deletion / account
  // -------------------------------------------------------------------------

  /// Removes every encrypted blob from the sync destination. Local books are
  /// untouched. Sync is switched off so nothing is re-uploaded accidentally.
  Future<void> deleteCloudData() async {
    final backend = FolderSyncBackend(remoteDirectory);
    await backend.deleteAll();
    await db.delete(db.syncKv).go();
    await (db.delete(
      db.syncDevices,
    )..where((t) => t.deviceId.isNotValue(deviceId))).go();
    await store.setSyncEnabled(false);
  }

  /// DPDP "delete account": cloud data plus (optionally) the local vault.
  /// Local financial data is wiped only when [wipeLocal] is true.
  Future<void> deleteAccount({required bool wipeLocal}) async {
    await deleteCloudData();
    await secure.delete(key: _dekKey);
    _vault = null;
    try {
      if (await _localVaultFile.exists()) await _localVaultFile.delete();
      if (await _remoteVaultFile.exists()) await _remoteVaultFile.delete();
    } catch (_) {}
    await store.setSyncEnabled(false);
    await store.setSyncFolder(null);
    if (wipeLocal) await db.wipeAllData();
  }

  /// Copies the current vault file into the sync folder so a reinstall can
  /// find it. Safe: it holds only wrapped keys.
  Future<void> _persistVault(SyncVault vault) async {
    final json = vault.toJson();
    await _localVaultFile.parent.create(recursive: true);
    await _localVaultFile.writeAsString(json, flush: true);
    try {
      await remoteDirectory.create(recursive: true);
      await _remoteVaultFile.writeAsString(json, flush: true);
    } catch (_) {
      // The folder may be temporarily unavailable; the local copy is enough.
    }
  }

  Future<String> _readVaultJson() async {
    if (await _localVaultFile.exists()) {
      return _localVaultFile.readAsString();
    }
    if (await _remoteVaultFile.exists()) {
      return _remoteVaultFile.readAsString();
    }
    throw const SyncServiceException(
      'No sync vault found. Choose the folder that holds your encrypted '
      'backup, or turn on sync on your other phone first.',
    );
  }
}

/// Opens the service and restores the cached session if the Keystore still
/// holds the data key. Safe to call many times; it creates no files unless the
/// user enables sync.
Future<SyncService> openSyncService({
  required AppDatabase db,
  required SettingsStore store,
  FlutterSecureStorage secure = const FlutterSecureStorage(),
  Directory? documents,
}) async {
  final docs = documents ?? await getApplicationDocumentsDirectory();
  final service = SyncService(
    db: db,
    store: store,
    secure: secure,
    documents: docs,
  );
  await service.init();
  return service;
}
