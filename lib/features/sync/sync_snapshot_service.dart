import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';

import '../../data/db/app_database.dart';
import 'snapshot_retention.dart';
import 'sync_crypto.dart';
import 'sync_models.dart';

class SyncSnapshotException implements Exception {
  final String message;
  const SyncSnapshotException(this.message);
  @override
  String toString() => message;
}

const int kSnapshotFormatVersion = 1;

class SnapshotFileHeader {
  final String kind;
  final DateTime createdAt;
  final String aad;
  final int schemaVersion;
  final int formatVersion;

  const SnapshotFileHeader({
    required this.kind,
    required this.createdAt,
    required this.aad,
    required this.schemaVersion,
    required this.formatVersion,
  });

  /// Parses the small plaintext header. It contains no financial data.
  static ({SnapshotFileHeader header, int offset}) parse(Uint8List bytes) {
    final newline = bytes.indexOf(0x0A);
    if (newline <= 0 || newline > 4096) {
      throw const SyncSnapshotException('This is not a snapshot file.');
    }
    try {
      final decoded = jsonDecode(utf8.decode(bytes.sublist(0, newline)));
      if (decoded is! Map) throw const FormatException();
      if (decoded['format'] != 'arabinda-sync-snapshot') {
        throw const SyncSnapshotException('This is not a snapshot file.');
      }
      final version = decoded['version'];
      if (version is! int || version < 1) {
        throw const SyncSnapshotException('This snapshot is damaged.');
      }
      final schema = decoded['schema'];
      final kind = decoded['kind'];
      final aad = decoded['aad'];
      final createdAt = DateTime.tryParse('${decoded['createdAt']}');
      if (schema is! int ||
          kind is! String ||
          aad is! String ||
          createdAt == null) {
        throw const SyncSnapshotException('This snapshot is damaged.');
      }
      return (
        header: SnapshotFileHeader(
          kind: kind,
          createdAt: createdAt.toLocal(),
          aad: aad,
          schemaVersion: schema,
          formatVersion: version,
        ),
        offset: newline + 1,
      );
    } on SyncSnapshotException {
      rethrow;
    } catch (_) {
      throw const SyncSnapshotException('This snapshot is damaged.');
    }
  }
}

/// Creates and restores encrypted, versioned snapshots of the database.
///
/// A snapshot is `plaintext JSON header\n` + `AMS1 envelope`. The header only
/// names the snapshot; every rupee is inside the authenticated envelope.
class SyncSnapshotService {
  final AppDatabase db;
  final SyncVault vault;
  final Directory root;
  final DateTime Function() now;
  final Future<Directory> Function() tempDirectory;

  SyncSnapshotService({
    required this.db,
    required this.vault,
    required this.root,
    DateTime Function()? now,
    Future<Directory> Function()? tempDirectory,
  }) : now = now ?? DateTime.now,
       tempDirectory = tempDirectory ?? Directory.systemTemp.createTemp;

  Directory get directory => Directory('${root.path}/snapshots');

  Future<List<SyncSnapshot>> list() => (db.select(
    db.syncSnapshots,
  )..orderBy([(t) => OrderingTerm.desc(t.createdAtMs)])).get();

  Future<SyncSnapshot?> latest(SnapshotKind kind) async {
    final rows =
        await (db.select(db.syncSnapshots)
              ..where((t) => t.kind.equals(kind.wire))
              ..orderBy([(t) => OrderingTerm.desc(t.createdAtMs)])
              ..limit(1))
            .get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Creates whatever snapshots are due today (daily, Monday weekly, 1st
  /// monthly). Manual snapshots are only created on request.
  Future<int> ensureDue() async {
    final daily = await latest(SnapshotKind.daily);
    final weekly = await latest(SnapshotKind.weekly);
    final monthly = await latest(SnapshotKind.monthly);
    final due = snapshotsDue(
      now: now(),
      lastDaily: daily == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(daily.createdAtMs),
      lastWeekly: weekly == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(weekly.createdAtMs),
      lastMonthly: monthly == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(monthly.createdAtMs),
    );
    var created = 0;
    if (due.daily) {
      await create(SnapshotKind.daily);
      created++;
    }
    if (due.weekly) {
      await create(SnapshotKind.weekly);
      created++;
    }
    if (due.monthly) {
      await create(SnapshotKind.monthly);
      created++;
    }
    return created;
  }

  Future<SyncSnapshot> create(SnapshotKind kind, {String? label}) async {
    await directory.create(recursive: true);
    final temp = await tempDirectory();
    final sqlitePath = '${temp.path}/snapshot.sqlite';
    try {
      await db.customStatement('VACUUM INTO ?', [sqlitePath]);
      final plain = await File(sqlitePath).readAsBytes();
      final at = now();
      final aad =
          'snapshot/${kind.wire}/${at.millisecondsSinceEpoch}/${_nonce()}';
      final sealed = await vault.seal(plain, aad: aad);
      final bytes = _withHeader(
        kind: kind,
        createdAt: at,
        aad: aad,
        sealed: sealed,
      );
      final fileName =
          'snapshot-${kind.wire}-${at.millisecondsSinceEpoch}.ambsnap';
      final path = '${directory.path}/$fileName';
      await File(path).writeAsBytes(bytes, flush: true);

      final txCount = await _count('transactions');
      final row = await db
          .into(db.syncSnapshots)
          .insertReturning(
            SyncSnapshotsCompanion.insert(
              kind: kind.wire,
              fileName: fileName,
              aad: aad,
              createdAtMs: at.millisecondsSinceEpoch,
              byteSize: bytes.length,
              sha256: await sha256Hex(bytes),
              schemaVersion: db.schemaVersion,
              formatVersion: kSnapshotFormatVersion,
              transactionCount: Value(txCount),
              label: Value(label),
            ),
          );
      await _applyRetention();
      return row;
    } finally {
      try {
        if (await temp.exists()) await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> _applyRetention() async {
    final all = await list();
    final doomed = selectSnapshotsToDelete(
      all.map(
        (s) => SnapshotInfo(
          id: s.id,
          kind: SnapshotKind.parse(s.kind),
          createdAtUs: DateTime.fromMillisecondsSinceEpoch(s.createdAtMs),
        ),
      ),
    );
    for (final id in doomed) {
      await delete(id);
    }
  }

  Future<Uint8List> readFile(SyncSnapshot row) async {
    final file = File('${directory.path}/${row.fileName}');
    if (!await file.exists()) {
      throw const SyncSnapshotException(
        'This snapshot file is missing from this phone.',
      );
    }
    final bytes = await file.readAsBytes();
    final hash = await sha256Hex(bytes);
    if (hash != row.sha256) {
      throw const SyncSnapshotException(
        'This snapshot is damaged (integrity check failed).',
      );
    }
    return bytes;
  }

  Future<void> restore(SyncSnapshot row) async {
    if (row.schemaVersion > db.schemaVersion) {
      throw const SyncSnapshotException(
        'This snapshot was made by a newer app version. Update first.',
      );
    }
    final bytes = await readFile(row);
    final parsed = SnapshotFileHeader.parse(bytes);
    if (parsed.header.aad != row.aad) {
      throw const SyncSnapshotException(
        'This snapshot does not match its record.',
      );
    }
    final Uint8List plain;
    try {
      plain = await vault.open(
        Uint8List.sublistView(bytes, parsed.offset),
        aad: parsed.header.aad,
      );
    } catch (e) {
      throw SyncSnapshotException('$e');
    }

    final temp = await tempDirectory();
    try {
      final path = '${temp.path}/restore.sqlite';
      await File(path).writeAsBytes(plain, flush: true);
      await _validate(path);
      await _copyIntoLive(path);
    } finally {
      try {
        if (await temp.exists()) await temp.delete(recursive: true);
      } catch (_) {}
    }
  }

  Future<void> delete(int id) async {
    final row = await (db.select(
      db.syncSnapshots,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (row != null) {
      final file = File('${directory.path}/${row.fileName}');
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
    await (db.delete(db.syncSnapshots)..where((t) => t.id.equals(id))).go();
  }

  /// Imports a snapshot exported from another device. The envelope is checked
  /// with this vault's key; a file from a different vault is refused.
  Future<SyncSnapshot> import(Uint8List bytes, {String? label}) async {
    final parsed = SnapshotFileHeader.parse(bytes);
    if (parsed.header.schemaVersion > db.schemaVersion) {
      throw const SyncSnapshotException(
        'This snapshot needs a newer app version.',
      );
    }
    try {
      await vault.open(
        Uint8List.sublistView(bytes, parsed.offset),
        aad: parsed.header.aad,
      );
    } catch (_) {
      throw const SyncSnapshotException(
        'This snapshot cannot be opened with the current sync key.',
      );
    }
    await directory.create(recursive: true);
    final at = now();
    final fileName =
        'imported-${at.millisecondsSinceEpoch}-${_nonce()}.ambsnap';
    await File('${directory.path}/$fileName').writeAsBytes(bytes, flush: true);
    return db
        .into(db.syncSnapshots)
        .insertReturning(
          SyncSnapshotsCompanion.insert(
            kind: SnapshotKind.parse(parsed.header.kind).wire,
            fileName: fileName,
            aad: parsed.header.aad,
            createdAtMs: parsed.header.createdAt.millisecondsSinceEpoch,
            byteSize: bytes.length,
            sha256: await sha256Hex(bytes),
            schemaVersion: parsed.header.schemaVersion,
            formatVersion: parsed.header.formatVersion,
            label: Value(label ?? 'Imported'),
          ),
        );
  }

  // -------------------------------------------------------------------------

  Uint8List _withHeader({
    required SnapshotKind kind,
    required DateTime createdAt,
    required String aad,
    required Uint8List sealed,
  }) {
    final header = utf8.encode(
      jsonEncode({
        'format': 'arabinda-sync-snapshot',
        'version': kSnapshotFormatVersion,
        'kind': kind.wire,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'aad': aad,
        'schema': db.schemaVersion,
      }),
    );
    return Uint8List.fromList([...header, 0x0A, ...sealed]);
  }

  String _nonce() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  Future<int> _count(String table) async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS c FROM "$table"')
        .getSingle();
    return (row.data['c'] as num?)?.toInt() ?? 0;
  }

  Future<void> _validate(String path) async {
    final probe = AppDatabase(NativeDatabase(File(path)));
    try {
      final version = await probe
          .customSelect('PRAGMA user_version')
          .getSingle();
      final v = (version.data['user_version'] as num?)?.toInt() ?? 0;
      if (v > db.schemaVersion) {
        throw const SyncSnapshotException(
          'This snapshot is from a newer schema.',
        );
      }
      final check = await probe
          .customSelect('PRAGMA integrity_check')
          .getSingle();
      if ('${check.data['integrity_check']}' != 'ok') {
        throw const SyncSnapshotException('This snapshot is damaged.');
      }
    } finally {
      await probe.close();
    }
  }

  Future<void> _copyIntoLive(String path) async {
    await db.customStatement('ATTACH DATABASE ? AS imported', [path]);
    try {
      await db.transaction(() async {
        await db.customStatement('PRAGMA defer_foreign_keys = ON');
        for (final table in db.allTables) {
          final name = table.actualTableName;
          // Sync metadata is device-local and always stays current.
          if (name.startsWith('sync_')) continue;
          final columns = table.$columns.map((c) => '"${c.name}"').join(', ');
          if (columns.isEmpty) continue;
          await db.customStatement('DELETE FROM main."$name"');
          await db.customStatement(
            'INSERT INTO main."$name" ($columns) '
            'SELECT $columns FROM imported."$name"',
          );
        }
        final violations = await db
            .customSelect('PRAGMA foreign_key_check')
            .get();
        if (violations.isNotEmpty) {
          throw const SyncSnapshotException(
            'This snapshot is inconsistent and was not restored.',
          );
        }
      });
    } finally {
      await db.customStatement('DETACH DATABASE imported');
    }
  }
}
