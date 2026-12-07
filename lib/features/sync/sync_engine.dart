import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../data/db/app_database.dart';
import 'sync_backend.dart';
import 'sync_crypto.dart';
import 'sync_models.dart';
import 'sync_uuid.dart';

/// The tables that take part in sync, in dependency order. Integer primary
/// keys stay local; the portable identity is the UUID in `sync_records`.
class SyncEntitySpec {
  final String name;
  final String table;
  final Map<String, String> refs;
  final Set<String> deviceLocalColumns;

  const SyncEntitySpec(
    this.name,
    this.table, {
    this.refs = const {},
    this.deviceLocalColumns = const {},
  });
}

const List<SyncEntitySpec> kSyncEntities = [
  SyncEntitySpec('accounts', 'accounts'),
  SyncEntitySpec('categories', 'categories', refs: {'parent_id': 'categories'}),
  SyncEntitySpec(
    'credit_cards',
    'credit_cards',
    refs: {'account_id': 'accounts'},
  ),
  SyncEntitySpec('loans', 'loans', refs: {'account_id': 'accounts'}),
  SyncEntitySpec(
    'assets',
    'assets',
    refs: {'account_id': 'accounts'},
    deviceLocalColumns: {'photo_path'},
  ),
  SyncEntitySpec('goals', 'goals', refs: {'linked_asset_id': 'assets'}),
  SyncEntitySpec('budgets', 'budgets', refs: {'category_id': 'categories'}),
  SyncEntitySpec(
    'transactions',
    'transactions',
    refs: {
      'account_id': 'accounts',
      'to_account_id': 'accounts',
      'category_id': 'categories',
      'card_id': 'credit_cards',
      'loan_id': 'loans',
      'goal_id': 'goals',
      // Recurring rules are not synced yet: the link is device-local.
      'recurring_rule_id': '',
    },
  ),
];

SyncEntitySpec? _specFor(String entity) {
  for (final s in kSyncEntities) {
    if (s.name == entity) return s;
  }
  return null;
}

class SyncStats {
  int captured = 0;
  int pushed = 0;
  int pulled = 0;
  int applied = 0;
  int conflicts = 0;
  int skipped = 0;
  int failed = 0;
  DateTime at = DateTime.now();
  String? error;

  Map<String, dynamic> toJson() => {
    'captured': captured,
    'pushed': pushed,
    'pulled': pulled,
    'applied': applied,
    'conflicts': conflicts,
    'skipped': skipped,
    'failed': failed,
    'at': at.toUtc().toIso8601String(),
    'error': error,
  };

  static SyncStats? fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      return SyncStats()
        ..captured = (map['captured'] as num?)?.toInt() ?? 0
        ..pushed = (map['pushed'] as num?)?.toInt() ?? 0
        ..pulled = (map['pulled'] as num?)?.toInt() ?? 0
        ..applied = (map['applied'] as num?)?.toInt() ?? 0
        ..conflicts = (map['conflicts'] as num?)?.toInt() ?? 0
        ..skipped = (map['skipped'] as num?)?.toInt() ?? 0
        ..failed = (map['failed'] as num?)?.toInt() ?? 0
        ..at = DateTime.tryParse('${map['at']}')?.toLocal() ?? DateTime.now()
        ..error = map['error'] as String?;
    } catch (_) {
      return null;
    }
  }
}

enum ApplyOutcome { applied, skipped, deferred }

/// Encrypted, offline-first sync engine.
///
/// Design:
/// * local edits are detected by hashing each row against `sync_records`, so
///   repositories do not need to know sync exists;
/// * every change becomes one AES-256-GCM sealed `SyncOp` in an append-only
///   device log (the outbox can retry it safely);
/// * pulls apply last-writer-wins by (version, updatedAtUs), but a record that
///   changed on both sides is queued for review instead of being overwritten;
/// * deletes are tombstones; applying an already-seen op is a no-op.
class SyncEngine {
  final AppDatabase db;
  final SyncVault vault;
  final SyncBackend backend;
  final String deviceId;
  final String deviceName;
  final DateTime Function() now;

  SyncEngine({
    required this.db,
    required this.vault,
    required this.backend,
    required this.deviceId,
    required this.deviceName,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  static const _cursorKey = 'pull.cursor';
  static const _statusKey = 'last.status';

  Future<void> registerThisDevice() async {
    await db
        .into(db.syncDevices)
        .insertOnConflictUpdate(
          SyncDevicesCompanion.insert(
            deviceId: deviceId,
            name: deviceName,
            platform: defaultTargetPlatform.name,
            lastSeenAtMs: now().millisecondsSinceEpoch,
            isThisDevice: const Value(true),
            revoked: const Value(false),
          ),
        );
  }

  // -------------------------------------------------------------------------
  // Capture
  // -------------------------------------------------------------------------

  /// Scans the synced tables and queues any row whose content changed.
  Future<int> capture() async {
    var captured = 0;
    for (final spec in kSyncEntities) {
      final rows = await db.customSelect('SELECT * FROM "${spec.table}"').get();
      final seen = <int>{};
      for (final row in rows) {
        final data = Map<String, dynamic>.from(row.data);
        final id = (data['id'] as num?)?.toInt();
        if (id == null) continue;
        seen.add(id);
        data.remove('id');
        for (final c in spec.deviceLocalColumns) {
          data.remove(c);
        }
        final meta = await _recordFor(spec.name, localId: id);
        final payload = await _serialise(spec, data);
        final hash = await sha256Text(canonicalJson(payload));
        if (meta != null && !meta.deleted && meta.hash == hash) continue;

        final uuid = meta?.uuid ?? Uuid7.next();
        final version = (meta?.version ?? 0) + 1;
        final updatedUs = _rowUpdatedUs(data);
        await _upsertRecord(
          entity: spec.name,
          localId: id,
          uuid: uuid,
          version: version,
          updatedAtUs: updatedUs,
          hash: hash,
          deleted: false,
          syncedHash: meta?.syncedHash,
        );
        await _enqueue(
          entity: spec.name,
          uuid: uuid,
          version: version,
          updatedAtUs: updatedUs,
          payload: payload,
          deleted: false,
        );
        captured++;
      }

      // Rows that disappeared since the last capture are tombstones.
      final known = await (db.select(
        db.syncRecords,
      )..where((t) => t.entity.equals(spec.name))).get();
      for (final meta in known) {
        if (meta.deleted || seen.contains(meta.localId)) continue;
        final version = meta.version + 1;
        final at = now().microsecondsSinceEpoch;
        await _upsertRecord(
          entity: spec.name,
          localId: meta.localId,
          uuid: meta.uuid,
          version: version,
          updatedAtUs: at,
          hash: await sha256Text(canonicalJson(const {})),
          deleted: true,
          syncedHash: meta.syncedHash,
        );
        await _enqueue(
          entity: spec.name,
          uuid: meta.uuid,
          version: version,
          updatedAtUs: at,
          payload: const {},
          deleted: true,
        );
        captured++;
      }
    }
    return captured;
  }

  int _rowUpdatedUs(Map<String, dynamic> data) {
    final raw = data['updated_at'];
    if (raw is int && raw > 0) return raw * 1000;
    return now().microsecondsSinceEpoch;
  }

  /// Converts foreign-key ints to portable UUID references. A link that has no
  /// UUID yet is dropped (nullable) rather than mixing local ids into the log.
  Future<Map<String, dynamic>> _serialise(
    SyncEntitySpec spec,
    Map<String, dynamic> data,
  ) async {
    final out = <String, dynamic>{};
    for (final entry in data.entries) {
      final col = entry.key;
      final value = entry.value;
      if (spec.refs.containsKey(col)) {
        final targetEntity = spec.refs[col]!;
        if (value is int && targetEntity.isNotEmpty) {
          final uuid = await _uuidFor(targetEntity, value);
          if (uuid != null) out[col] = uuid;
        }
        // Unresolvable/unsynced relations are omitted.
        continue;
      }
      out[col] = value;
    }
    return out;
  }

  Future<Map<String, dynamic>> _resolveRefs(
    SyncEntitySpec spec,
    Map<String, dynamic> payload,
  ) async {
    final out = <String, dynamic>{};
    for (final entry in payload.entries) {
      final col = entry.key;
      final value = entry.value;
      if (spec.refs.containsKey(col)) {
        final target = spec.refs[col]!;
        if (value is String && target.isNotEmpty) {
          final localId = await _localIdFor(target, value);
          if (localId != null) out[col] = localId;
        }
        continue;
      }
      out[col] = value;
    }
    return out;
  }

  // -------------------------------------------------------------------------
  // Push
  // -------------------------------------------------------------------------

  /// Drains due outbox entries. Failures are retried with exponential backoff
  /// (1 s, 2 s, 4 s … capped at 5 minutes) and never lose the local row.
  Future<int> push({int limit = 200}) async {
    final at = now();
    final due =
        await (db.select(db.syncOutbox)
              ..where(
                (t) => t.nextAttemptAtMs.isSmallerOrEqualValue(
                  at.millisecondsSinceEpoch,
                ),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.id)])
              ..limit(limit))
            .get();
    var pushed = 0;
    for (final entry in due) {
      final op = SyncOp(
        opId: entry.opId,
        entity: entry.entity,
        uuid: entry.recordUuid,
        deviceId: deviceId,
        deviceName: deviceName,
        version: entry.payloadVersion,
        updatedAtUs: entry.recordUpdatedAtUs,
        deleted: entry.deleted,
        payload: _decodePayload(entry.payload),
      );
      try {
        final blob = await vault.seal(
          Uint8List.fromList(utf8.encode(jsonEncode(op.toJson()))),
          aad: 'sync-op',
        );
        await backend.append(deviceId: deviceId, blob: blob);
        await (db.delete(
          db.syncOutbox,
        )..where((t) => t.id.equals(entry.id))).go();
        final pushedHash = await sha256Text(canonicalJson(op.payload));
        final meta = await _recordFor(entry.entity, uuid: entry.recordUuid);
        if (meta != null && meta.hash == pushedHash) {
          await (db.update(db.syncRecords)..where((t) => t.id.equals(meta.id)))
              .write(SyncRecordsCompanion(syncedHash: Value(pushedHash)));
        }
        pushed++;
      } catch (e) {
        final attempts = entry.attempts + 1;
        final delayMs = _backoffMs(attempts);
        await (db.update(
          db.syncOutbox,
        )..where((t) => t.id.equals(entry.id))).write(
          SyncOutboxCompanion(
            attempts: Value(attempts),
            nextAttemptAtMs: Value(now().millisecondsSinceEpoch + delayMs),
            lastError: Value('$e'),
          ),
        );
      }
    }
    return pushed;
  }

  int _backoffMs(int attempts) {
    final seconds = 1 << (attempts - 1).clamp(0, 8);
    return (seconds * 1000).clamp(1000, 5 * 60 * 1000);
  }

  Map<String, dynamic> _decodePayload(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return const {};
  }

  // -------------------------------------------------------------------------
  // Pull / merge
  // -------------------------------------------------------------------------

  Future<SyncStats> pull() async {
    final stats = SyncStats()..at = now();
    final offsets = decodeOffsets(await _kvGet(_cursorKey));
    final result = await backend.pull(offsets: offsets);
    stats.pulled = result.blobs.length;

    final ops = <SyncOp>[];
    for (final pulled in result.blobs) {
      try {
        final clear = await vault.open(pulled.blob, aad: 'sync-op');
        final decoded = jsonDecode(utf8.decode(clear));
        if (decoded is! Map) continue;
        final op = SyncOp.fromJson(Map<String, dynamic>.from(decoded));
        if (op == null) continue;
        // Own ops are already applied locally.
        if (op.deviceId == deviceId) continue;
        if (await _isRevoked(op.deviceId)) {
          stats.skipped++;
          continue;
        }
        ops.add(op);
        await _touchDevice(op);
      } catch (_) {
        stats.failed++;
      }
    }

    ops.sort((a, b) {
      final rankA = kSyncEntities.indexWhere((s) => s.name == a.entity);
      final rankB = kSyncEntities.indexWhere((s) => s.name == b.entity);
      final byRank = (rankA < 0 ? 99 : rankA).compareTo(rankB < 0 ? 99 : rankB);
      if (byRank != 0) return byRank;
      return a.updatedAtUs.compareTo(b.updatedAtUs);
    });

    final deferred = <SyncOp>[];
    for (final op in ops) {
      final outcome = await applyRemote(op, stats: stats);
      if (outcome == ApplyOutcome.deferred) deferred.add(op);
    }
    for (final op in deferred) {
      final outcome = await applyRemote(op, stats: stats, finalPass: true);
      if (outcome == ApplyOutcome.deferred) {
        stats.skipped++;
      }
    }

    await _kvSet(_cursorKey, encodeOffsets(result.offsets));
    await _kvSet(_statusKey, jsonEncode(stats.toJson()));
    return stats;
  }

  /// Applies one remote op. Public for tests and conflict resolution.
  Future<ApplyOutcome> applyRemote(
    SyncOp op, {
    SyncStats? stats,
    bool finalPass = false,
  }) async {
    final spec = _specFor(op.entity);
    if (spec == null) return ApplyOutcome.skipped;
    final remoteHash = await sha256Text(canonicalJson(op.payload));
    final meta = await _recordFor(op.entity, uuid: op.uuid);

    if (meta != null &&
        !meta.deleted &&
        meta.hash == remoteHash &&
        meta.version >= op.version) {
      return ApplyOutcome.skipped; // already applied
    }

    final dirty = meta != null && meta.syncedHash != meta.hash;
    final concurrent =
        dirty &&
        meta.version >= op.version &&
        meta.hash != remoteHash &&
        op.deviceId != deviceId;

    if (concurrent) {
      await _queueConflict(op, meta, remoteHash);
      stats?.conflicts++;
      return ApplyOutcome.skipped;
    }

    final localWins =
        meta != null &&
        !meta.deleted &&
        (meta.version > op.version ||
            (meta.version == op.version && meta.updatedAtUs >= op.updatedAtUs));
    if (localWins) {
      return ApplyOutcome.skipped;
    }

    final localId = meta?.localId;
    if (op.deleted) {
      if (localId != null) {
        try {
          await db.customStatement('DELETE FROM "${spec.table}" WHERE id = ?', [
            localId,
          ]);
        } catch (_) {
          await _queueConflict(op, meta, remoteHash);
          stats?.conflicts++;
          return ApplyOutcome.skipped;
        }
      }
      if (localId != null) {
        await _upsertRecord(
          entity: op.entity,
          localId: localId,
          uuid: op.uuid,
          version: op.version,
          updatedAtUs: op.updatedAtUs,
          hash: await sha256Text(canonicalJson(const {})),
          deleted: true,
          syncedHash: await sha256Text(canonicalJson(const {})),
        );
      }
      stats?.applied++;
      return ApplyOutcome.applied;
    }

    final payload = await _resolveRefs(spec, op.payload);
    final missingRequired = _missingRequired(spec, op.payload, payload);
    if (missingRequired.isNotEmpty) {
      if (!finalPass) return ApplyOutcome.deferred;
      await _queueConflict(op, meta, remoteHash);
      stats?.conflicts++;
      return ApplyOutcome.skipped;
    }

    int newLocalId;
    try {
      newLocalId = await _writeRemote(spec, payload, localId);
    } catch (_) {
      if (!finalPass) return ApplyOutcome.deferred;
      await _queueConflict(op, meta, remoteHash);
      stats?.conflicts++;
      return ApplyOutcome.skipped;
    }

    await _upsertRecord(
      entity: op.entity,
      localId: newLocalId,
      uuid: op.uuid,
      version: op.version,
      updatedAtUs: op.updatedAtUs,
      hash: remoteHash,
      deleted: false,
      syncedHash: remoteHash,
    );
    stats?.applied++;
    return ApplyOutcome.applied;
  }

  List<String> _missingRequired(
    SyncEntitySpec spec,
    Map<String, dynamic> original,
    Map<String, dynamic> resolved,
  ) {
    if (spec.name != 'transactions') return const [];
    final required = ['account_id'];
    return required
        .where((c) => original[c] != null && resolved[c] == null)
        .toList();
  }

  Future<int> _writeRemote(
    SyncEntitySpec spec,
    Map<String, dynamic> payload,
    int? localId,
  ) async {
    final columns = payload.keys.toList();
    if (columns.isEmpty) {
      if (localId != null) {
        await db.customStatement('DELETE FROM "${spec.table}" WHERE id = ?', [
          localId,
        ]);
      }
      throw const FormatException('empty payload');
    }
    final placeholders = List.filled(columns.length, '?').join(', ');
    final values = columns.map((c) => payload[c]).toList();
    if (localId == null) {
      await db.customStatement(
        'INSERT INTO "${spec.table}" '
        '(${columns.map((c) => '"$c"').join(', ')}) VALUES ($placeholders)',
        values,
      );
      final row = await db
          .customSelect('SELECT last_insert_rowid() AS id')
          .getSingle();
      return (row.data['id'] as num).toInt();
    }
    final sets = columns.map((c) => '"$c" = ?').join(', ');
    await db.customStatement('UPDATE "${spec.table}" SET $sets WHERE id = ?', [
      ...values,
      localId,
    ]);
    return localId;
  }

  Future<void> _queueConflict(
    SyncOp op,
    SyncRecord? meta,
    String remoteHash,
  ) async {
    final existing =
        await (db.select(db.syncConflicts)..where(
              (t) => t.recordUuid.equals(op.uuid) & t.status.equals('pending'),
            ))
            .get();
    final localPayload = meta == null
        ? '{}'
        : jsonEncode(await _localPayload(op.entity, meta));
    if (existing.isNotEmpty) {
      await (db.update(
        db.syncConflicts,
      )..where((t) => t.id.equals(existing.first.id))).write(
        SyncConflictsCompanion(
          localPayload: Value(localPayload),
          remotePayload: Value(jsonEncode(op.payload)),
          remoteDevice: Value(op.deviceId),
          remoteVersion: Value(op.version),
          remoteUpdatedAtUs: Value(op.updatedAtUs),
        ),
      );
      return;
    }
    await db
        .into(db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            entity: op.entity,
            recordUuid: op.uuid,
            localPayload: localPayload,
            remotePayload: jsonEncode(op.payload),
            remoteDevice: op.deviceId,
            remoteVersion: op.version,
            remoteUpdatedAtUs: op.updatedAtUs,
            createdAtMs: now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<Map<String, dynamic>> _localPayload(
    String entity,
    SyncRecord meta,
  ) async {
    final spec = _specFor(entity);
    if (spec == null || meta.localId < 0) return const {};
    final rows = await db
        .customSelect(
          'SELECT * FROM "${spec.table}" WHERE id = ?',
          variables: [Variable.withInt(meta.localId)],
        )
        .get();
    if (rows.isEmpty) return const {};
    final data = Map<String, dynamic>.from(rows.first.data)..remove('id');
    for (final c in spec.deviceLocalColumns) {
      data.remove(c);
    }
    return data;
  }

  Future<void> _touchDevice(SyncOp op) async {
    await db
        .into(db.syncDevices)
        .insertOnConflictUpdate(
          SyncDevicesCompanion.insert(
            deviceId: op.deviceId,
            name: op.deviceName,
            platform: 'unknown',
            lastSeenAtMs: now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<bool> _isRevoked(String device) async {
    final row = await (db.select(
      db.syncDevices,
    )..where((t) => t.deviceId.equals(device))).getSingleOrNull();
    return row?.revoked ?? false;
  }

  // -------------------------------------------------------------------------
  // Conflicts
  // -------------------------------------------------------------------------

  Future<List<SyncConflict>> pendingConflicts() =>
      (db.select(db.syncConflicts)
            ..where((t) => t.status.equals('pending'))
            ..orderBy([(t) => OrderingTerm.desc(t.createdAtMs)]))
          .get();

  /// Keep this device's value; the remote side will receive it next sync.
  Future<void> resolveKeepLocal(int conflictId) async {
    final conflict = await (db.select(
      db.syncConflicts,
    )..where((t) => t.id.equals(conflictId))).getSingle();
    final meta = await _recordFor(conflict.entity, uuid: conflict.recordUuid);
    if (meta != null) {
      final version =
          (meta.version > conflict.remoteVersion
              ? meta.version
              : conflict.remoteVersion) +
          1;
      final at = now().microsecondsSinceEpoch;
      final payload = await _localPayload(conflict.entity, meta);
      await _upsertRecord(
        entity: conflict.entity,
        localId: meta.localId,
        uuid: meta.uuid,
        version: version,
        updatedAtUs: at,
        hash: await sha256Text(canonicalJson(payload)),
        deleted: false,
        syncedHash: null,
      );
      await _enqueue(
        entity: conflict.entity,
        uuid: conflict.recordUuid,
        version: version,
        updatedAtUs: at,
        payload: payload,
        deleted: false,
      );
    }
    await _closeConflict(conflictId);
  }

  /// Accept the other device's value.
  Future<void> resolveUseRemote(int conflictId) async {
    final conflict = await (db.select(
      db.syncConflicts,
    )..where((t) => t.id.equals(conflictId))).getSingle();
    final op = SyncOp(
      opId: Uuid7.next(),
      entity: conflict.entity,
      uuid: conflict.recordUuid,
      deviceId: conflict.remoteDevice,
      deviceName: 'Remote',
      version: conflict.remoteVersion,
      updatedAtUs: conflict.remoteUpdatedAtUs,
      deleted: false,
      payload: _decodePayload(conflict.remotePayload),
    );
    final spec = _specFor(op.entity);
    final meta = await _recordFor(op.entity, uuid: op.uuid);
    if (spec != null) {
      final payload = await _resolveRefs(spec, op.payload);
      final localId = await _writeRemote(spec, payload, meta?.localId);
      await _upsertRecord(
        entity: op.entity,
        localId: localId,
        uuid: op.uuid,
        version: op.version,
        updatedAtUs: op.updatedAtUs,
        hash: await sha256Text(canonicalJson(op.payload)),
        deleted: false,
        syncedHash: await sha256Text(canonicalJson(op.payload)),
      );
    }
    await _closeConflict(conflictId);
  }

  Future<void> _closeConflict(int id) async {
    await (db.update(db.syncConflicts)..where((t) => t.id.equals(id))).write(
      const SyncConflictsCompanion(status: Value('resolved')),
    );
  }

  // -------------------------------------------------------------------------
  // Orchestration
  // -------------------------------------------------------------------------

  Future<SyncStats> syncNow() async {
    final stats = SyncStats()..at = now();
    try {
      await registerThisDevice();
      stats.captured = await capture();
      stats.pushed = await push();
      final pullStats = await pull();
      stats
        ..pulled = pullStats.pulled
        ..applied = pullStats.applied
        ..conflicts = pullStats.conflicts
        ..skipped = pullStats.skipped
        ..failed += pullStats.failed;
      await _kvSet(_statusKey, jsonEncode(stats.toJson()));
    } catch (e) {
      stats.error = '$e';
      stats.failed++;
      await _kvSet(_statusKey, jsonEncode(stats.toJson()));
    }
    return stats;
  }

  Future<SyncStats?> lastStatus() async =>
      SyncStats.fromJson(await _kvGet(_statusKey));

  Future<int> pendingOutbox() async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS c FROM sync_outbox')
        .getSingle();
    return (row.data['c'] as num?)?.toInt() ?? 0;
  }

  Future<void> revokeDevice(String otherDeviceId) async {
    if (otherDeviceId == deviceId) {
      throw StateError('Use "Delete cloud data" to remove this device.');
    }
    await (db.update(db.syncDevices)
          ..where((t) => t.deviceId.equals(otherDeviceId)))
        .write(const SyncDevicesCompanion(revoked: Value(true)));
    await backend.revoke(otherDeviceId);
  }

  Future<List<SyncDevice>> devices() async {
    final rows = await (db.select(
      db.syncDevices,
    )..orderBy([(t) => OrderingTerm.desc(t.lastSeenAtMs)])).get();
    return rows;
  }

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  Future<SyncRecord?> _recordFor(
    String entity, {
    int? localId,
    String? uuid,
  }) async {
    final query = db.select(db.syncRecords)
      ..where((t) {
        var expr = t.entity.equals(entity);
        if (localId != null) expr = expr & t.localId.equals(localId);
        if (uuid != null) expr = expr & t.uuid.equals(uuid);
        return expr;
      });
    return query.getSingleOrNull();
  }

  Future<String?> _uuidFor(String entity, int localId) async {
    final row = await _recordFor(entity, localId: localId);
    return row?.uuid;
  }

  Future<int?> _localIdFor(String entity, String uuid) async {
    final row = await _recordFor(entity, uuid: uuid);
    return row?.localId;
  }

  Future<void> _upsertRecord({
    required String entity,
    required int localId,
    required String uuid,
    required int version,
    required int updatedAtUs,
    required String hash,
    required bool deleted,
    String? syncedHash,
  }) async {
    if (localId < 0) {
      // Never seen locally; a tombstone with no local row is a no-op.
      return;
    }
    final existing = await _recordFor(entity, localId: localId);
    if (existing == null) {
      await db
          .into(db.syncRecords)
          .insert(
            SyncRecordsCompanion.insert(
              entity: entity,
              localId: localId,
              uuid: uuid,
              version: Value(version),
              updatedAtUs: updatedAtUs,
              deleted: Value(deleted),
              deviceId: deviceId,
              hash: hash,
              syncedHash: Value(syncedHash),
            ),
          );
    } else {
      await (db.update(
        db.syncRecords,
      )..where((t) => t.id.equals(existing.id))).write(
        SyncRecordsCompanion(
          uuid: Value(uuid),
          version: Value(version),
          updatedAtUs: Value(updatedAtUs),
          deleted: Value(deleted),
          deviceId: Value(deviceId),
          hash: Value(hash),
          syncedHash: Value(syncedHash),
        ),
      );
    }
  }

  Future<void> _enqueue({
    required String entity,
    required String uuid,
    required int version,
    required int updatedAtUs,
    required Map<String, dynamic> payload,
    required bool deleted,
  }) async {
    // Only the latest change per record needs to travel.
    await (db.delete(
      db.syncOutbox,
    )..where((t) => t.entity.equals(entity) & t.recordUuid.equals(uuid))).go();
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            opId: Uuid7.next(),
            entity: entity,
            recordUuid: uuid,
            payload: jsonEncode(deleted ? const <String, dynamic>{} : payload),
            payloadVersion: version,
            recordUpdatedAtUs: updatedAtUs,
            deleted: Value(deleted),
            nextAttemptAtMs: now().millisecondsSinceEpoch,
            createdAtMs: now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<String?> _kvGet(String key) async {
    final row = await (db.select(
      db.syncKv,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _kvSet(String key, String value) async {
    await db
        .into(db.syncKv)
        .insertOnConflictUpdate(SyncKvCompanion.insert(key: key, value: value));
  }
}
