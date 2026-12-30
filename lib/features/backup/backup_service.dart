import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../doc_import/attachment_store.dart';
import 'backup_archive.dart';
import 'passphrase_strength.dart';

/// Bump when the file layout changes. Restores reject unknown versions.
///
/// v1 = encrypted raw SQLite snapshot (legacy `.ambackup`).
/// v2 = encrypted [BackupArchive]: SQLite + encrypted attachments + avatar.
/// Version for the backup file format
/// v2 = encrypted archive with SQLite + attachments + avatar
const int kBackupFormatVersion = 2;

/// Number of iterations for PBKDF2 key derivation (security parameter)
const int kBackupIterations = 120000;

/// Minimum passphrase strength (in bits) - derived from password strength
const int kBackupMinPassphrase = kPassphraseMinLength;
const int kBackupIterations = 120000;
const int kBackupMinPassphrase = kPassphraseMinLength;

/// How many automatic pre-restore snapshots to keep on the device.
const int kSafetySnapshotsToKeep = 5;

class BackupException implements Exception {
  final String message;
  const BackupException(this.message);
  @override
  String toString() => message;
}

/// Parsed, unauthenticated metadata. The header is authenticated with an
/// HMAC derived from the passphrase before any bytes are trusted.
class BackupHeader {
  final DateTime createdAt;
  final int formatVersion;
  final int schemaVersion;
  final int iterations;
  final Uint8List salt;
  final Uint8List nonce;
  final int transactions;
  final int accounts;
  final int attachments;
  final Uint8List? checksum; // v2 only: sha256 of the plaintext archive
  final Uint8List headerBytes; // without the trailing newline
  final int headerLength; // includes the trailing newline

  const BackupHeader({
    required this.createdAt,
    required this.formatVersion,
    required this.schemaVersion,
    required this.iterations,
    required this.salt,
    required this.nonce,
    required this.transactions,
    required this.accounts,
    required this.attachments,
    required this.checksum,
    required this.headerBytes,
    required this.headerLength,
  });

  static BackupHeader parse(Uint8List file) {
    final newline = file.indexOf(0x0A);
    if (newline <= 0 || newline > 8192) {
      throw const BackupException('This is not a Dhan Diary backup.');
    }
    final headerBytes = Uint8List.sublistView(file, 0, newline);
    final Map<String, dynamic> map;
    try {
      final decoded = jsonDecode(utf8.decode(headerBytes));
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      map = decoded;
    } catch (_) {
      throw const BackupException('This backup file is damaged.');
    }

    if (map['format'] != 'arabinda-money-backup') {
      throw const BackupException('This is not a Dhan Diary backup.');
    }
    final version = map['version'];
    if (version is! int || version < 1) {
      throw const BackupException('This backup file is damaged.');
    }
    if (version > kBackupFormatVersion) {
      throw const BackupException(
        'This backup was made by a newer version of Dhan Diary.',
      );
    }
    if (map['kdf'] != 'PBKDF2-HMAC-SHA256' || map['cipher'] != 'AES-256-GCM') {
      throw const BackupException('Unsupported backup encryption.');
    }

    final createdAt = DateTime.tryParse(map['createdAt'] as String? ?? '');
    final iterations = map['iterations'];
    final schema = map['schema'];
    if (createdAt == null ||
        iterations is! int ||
        iterations < 10000 ||
        iterations > 2000000 ||
        schema is! int ||
        schema < 1) {
      throw const BackupException('This backup file is damaged.');
    }

    Uint8List bytesField(String key, int expectedLength) {
      final raw = map[key];
      if (raw is! String) {
        throw const BackupException('This backup file is damaged.');
      }
      try {
        final bytes = base64Decode(raw);
        if (bytes.length != expectedLength) throw const FormatException();
        return bytes;
      } catch (_) {
        throw const BackupException('This backup file is damaged.');
      }
    }

    final salt = bytesField('salt', 16);
    final nonce = bytesField('nonce', 12);
    Uint8List? checksum;
    if (version >= 2) {
      checksum = bytesField('checksum', 32);
    }
    final headerLength = newline + 1;
    // header HMAC (32) + at least one cipher block + GCM tag (16)
    if (file.length < headerLength + 32 + 16 + 16) {
      throw const BackupException('This backup file is incomplete.');
    }

    return BackupHeader(
      createdAt: createdAt.toLocal(),
      formatVersion: version,
      schemaVersion: schema,
      iterations: iterations,
      salt: salt,
      nonce: nonce,
      transactions: map['transactions'] is int ? map['transactions'] as int : 0,
      accounts: map['accounts'] is int ? map['accounts'] as int : 0,
      attachments: map['attachments'] is int ? map['attachments'] as int : 0,
      checksum: checksum,
      headerBytes: headerBytes,
      headerLength: headerLength,
    );
  }
}

class BackupRestoreResult {
  final DateTime backupCreatedAt;
  final int transactions;
  final int accounts;
  final int categories;
  final int attachments;
  const BackupRestoreResult({
    required this.backupCreatedAt,
    required this.transactions,
    required this.accounts,
    required this.categories,
    this.attachments = 0,
  });
}

/// Snapshots the live database with `VACUUM INTO`, then encrypts the snapshot
/// (and, for v2, encrypted attachments and the avatar) with AES-256-GCM under a
/// PBKDF2-derived passphrase key.
///
/// File layout:
///   `utf8 JSON header\n`
///   `32-byte HMAC-SHA256 of the header, keyed by the derived key`
///   `ciphertext`
///   `16-byte GCM tag`
class BackupService {
  final AppDatabase db;
  final int iterations;
  final bool runInBackground;
  final Future<Directory> Function() tempDirectory;

  /// When provided, encrypted attachments and the attachment key travel with
  /// the backup. Tests may pass a fake store or omit it.
  final AttachmentStore? attachments;

  /// Where automatic pre-restore safety snapshots are kept.
  final Future<Directory> Function() supportDirectory;

  /// Where the profile avatar lives.
  final Future<Directory> Function() documentsDirectory;

  BackupService(
    this.db, {
    this.iterations = kBackupIterations,
    this.runInBackground = true,
    Future<Directory> Function()? tempDirectory,
    this.attachments,
    Future<Directory> Function()? supportDirectory,
    this.documentsDirectory = getApplicationDocumentsDirectory,
  }) : tempDirectory = tempDirectory ?? getTemporaryDirectory,
       supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  Future<Uint8List> createBackup(String passphrase) async {
    _validatePassphrase(passphrase);
    final dir = await _tempDirectory('ambackup');
    try {
      final path = '${dir.path}/snapshot.sqlite';
      await db.customStatement('VACUUM INTO ?', [path]);
      final snapshot = await File(path).readAsBytes();

      final salt = _randomBytes(16);
      final nonce = _randomBytes(12);
      // Copy instance state into locals before handing work to an isolate.
      // A closure that reads a field captures `this` (and with it the drift
      // database), which is unsendable and fails only in the release path.
      final kdfIterations = iterations;
      final counts = await _counts();
      final entries = <String, Uint8List>{
        BackupArchive.databaseEntry: snapshot,
      };
      final manifest = <String, dynamic>{
        'format': 'dhandiary-archive-v2',
        'database': BackupArchive.databaseEntry,
        'attachments': <Map<String, Object?>>[],
        'attachmentKey': null,
        'avatar': null,
      };

      var attachmentCount = 0;
      if (attachments != null) {
        final rows = await db.select(db.attachments).get();
        final key = await attachments!.exportKey();
        if (key != null && rows.isNotEmpty) {
          manifest['attachmentKey'] = key;
        }
        final usedNames = <String>{BackupArchive.databaseEntry};
        for (final row in rows) {
          final blob = await attachments!.readEncryptedBlob(row.filePath);
          if (blob == null) continue;
          final name = _uniqueEntryName(_basename(row.filePath), usedNames);
          entries[name] = blob;
          (manifest['attachments'] as List).add({
            'name': name,
            'original': row.filePath,
            'size': blob.length,
            'sha256': base64Encode((await Sha256().hash(blob)).bytes),
          });
          attachmentCount++;
        }
      }

      // Profile avatar (a plain image in app documents). Saving it here keeps
      // restores on a new phone from showing an empty avatar.
      final profile = await (db.select(db.profiles)).getSingleOrNull();
      final avatarPath = profile?.photoPath;
      if (avatarPath != null && avatarPath.isNotEmpty) {
        final avatar = File(avatarPath);
        if (await avatar.exists()) {
          final name = 'avatar/${_basename(avatarPath)}';
          entries[name] = await avatar.readAsBytes();
          manifest['avatar'] = name;
        }
      }

      final archive = BackupArchive(
        manifest: manifest,
        entries: entries,
      ).encode();
      final checksum = (await Sha256().hash(archive)).bytes;

      final headerMap = <String, dynamic>{
        'format': 'arabinda-money-backup',
        'version': kBackupFormatVersion,
        'schema': db.schemaVersion,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'kdf': 'PBKDF2-HMAC-SHA256',
        'iterations': kdfIterations,
        'cipher': 'AES-256-GCM',
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
        'transactions': counts.$1,
        'accounts': counts.$2,
        'attachments': attachmentCount,
        'checksum': base64Encode(checksum),
      };
      final headerBytes = Uint8List.fromList(
        utf8.encode(jsonEncode(headerMap)),
      );

      // Prefix is [headerMac 32][ciphertext][gcmTag 16].
      final payload = await _runCrypto(() async {
        final key = await _deriveKey(passphrase, salt, kdfIterations);
        final headerMac = await Hmac.sha256().calculateMac(
          headerBytes,
          secretKey: key,
        );
        final box = await AesGcm.with256bits().encrypt(
          archive,
          secretKey: key,
          nonce: nonce,
        );
        return Uint8List.fromList([
          ...headerMac.bytes,
          ...box.cipherText,
          ...box.mac.bytes,
        ]);
      });

      final out = BytesBuilder(copy: false)
        ..add(headerBytes)
        ..addByte(0x0A)
        ..add(payload);
      return out.takeBytes();
    } finally {
      await _deleteQuietly(dir);
    }
  }

  Future<BackupRestoreResult> restoreBackup(
    Uint8List file,
    String passphrase,
  ) async {
    final header = BackupHeader.parse(file);
    if (header.schemaVersion > db.schemaVersion) {
      throw const BackupException(
        'This backup was made by a newer version of Dhan Diary. '
        'Update the app first.',
      );
    }
    if (passphrase.isEmpty) {
      throw const BackupException('Enter the backup passphrase.');
    }

    final headerMac = Uint8List.sublistView(
      file,
      header.headerLength,
      header.headerLength + 32,
    );
    final cipherStart = header.headerLength + 32;
    final cipherText = Uint8List.sublistView(
      file,
      cipherStart,
      file.length - 16,
    );
    final tag = Uint8List.sublistView(file, file.length - 16);

    final Uint8List plaintext;
    try {
      plaintext = await _runCrypto(() async {
        final key = await _deriveKey(
          passphrase,
          header.salt,
          header.iterations,
        );
        final expected = await Hmac.sha256().calculateMac(
          header.headerBytes,
          secretKey: key,
        );
        if (!_constantTimeEquals(expected.bytes, headerMac)) {
          throw const BackupException('header');
        }
        final clear = await AesGcm.with256bits().decrypt(
          SecretBox(cipherText, nonce: header.nonce, mac: Mac(tag)),
          secretKey: key,
        );
        return Uint8List.fromList(clear);
      });
    } catch (_) {
      throw const BackupException(
        'Wrong passphrase, or the backup file is damaged.',
      );
    }

    if (header.formatVersion >= 2) {
      final expected = header.checksum;
      if (expected == null ||
          !_constantTimeEquals(
            (await Sha256().hash(plaintext)).bytes,
            expected,
          )) {
        throw const BackupException('This backup is damaged.');
      }
    }

    final PreparedRestore prepared;
    try {
      prepared = header.formatVersion >= 2
          ? _prepareArchive(plaintext)
          : PreparedRestore(database: plaintext);
    } on BackupArchiveException catch (e) {
      throw BackupException(e.message);
    }

    final dir = await _tempDirectory('ambrestore');
    try {
      final path = '${dir.path}/restore.sqlite';
      await File(path).writeAsBytes(prepared.database, flush: true);
      await _validateSnapshot(path);

      // Only now that we know the backup is sound do we touch the live DB.
      await _createSafetySnapshot();
      await _copySnapshotIntoMain(path);

      await _restoreSideData(prepared);
    } finally {
      await _deleteQuietly(dir);
    }

    final counts = await _counts();
    return BackupRestoreResult(
      backupCreatedAt: header.createdAt,
      transactions: counts.$1,
      accounts: counts.$2,
      categories: await _count('categories'),
      attachments: prepared.attachments,
    );
  }

  // -------------------------------------------------------------------------

  PreparedRestore _prepareArchive(Uint8List plaintext) {
    final archive = BackupArchive.decode(plaintext);
    final files = <RestoredFile>[];
    final entries = archive.entries;
    for (final entry in entries.entries) {
      if (entry.key == BackupArchive.databaseEntry) continue;
      files.add(RestoredFile(name: entry.key, bytes: entry.value));
    }
    final avatar = archive.manifest['avatar'];
    final attachmentKey = archive.manifest['attachmentKey'];
    return PreparedRestore(
      database: entries[BackupArchive.databaseEntry]!,
      files: files,
      attachmentKey: attachmentKey is String ? attachmentKey : null,
      avatarName: avatar is String ? avatar : null,
      attachments: (archive.manifest['attachments'] as List?)?.length ?? 0,
    );
  }

  Future<void> _restoreSideData(PreparedRestore prepared) async {
    if (prepared.files.isEmpty && prepared.avatarName == null) return;

    if (prepared.attachmentKey != null && attachments != null) {
      await attachments!.importKey(prepared.attachmentKey!);
    }

    // Write attachment blobs and build basename -> new path.
    final restored = <String, String>{};
    for (final file in prepared.files) {
      if (file.name.startsWith('avatar/')) continue;
      if (attachments == null) continue;
      final newPath = await attachments!.writeEncryptedBlob(
        _basename(file.name),
        file.bytes,
      );
      restored[_basename(file.name)] = newPath;
    }

    // Rewrite attachment rows to the new directory (cross-package safe).
    if (restored.isNotEmpty && attachments != null) {
      final rows = await db.select(db.attachments).get();
      await db.batch((batch) {
        for (final row in rows) {
          final newPath = restored[_basename(row.filePath)];
          if (newPath == null) continue;
          batch.update(
            db.attachments,
            AttachmentsCompanion(filePath: Value(newPath)),
            where: (t) => t.id.equals(row.id),
          );
        }
      });
    }

    if (prepared.avatarName != null) {
      final matches = prepared.files.where(
        (f) => f.name == prepared.avatarName,
      );
      final avatar = matches.isEmpty ? null : matches.first;
      if (avatar != null) {
        try {
          final dir = await documentsDirectory();
          if (!await dir.exists()) await dir.create(recursive: true);
          final name = _basename(prepared.avatarName!);
          final file = File('${dir.path}/$name');
          await file.writeAsBytes(avatar.bytes, flush: true);
          await db
              .update(db.profiles)
              .write(ProfilesCompanion(photoPath: Value(file.path)));
        } catch (_) {
          // A missing avatar must never fail an otherwise good restore.
        }
      }
    }
  }

  /// Copies the live database to an app-private, automatically pruned safety
  /// snapshot before a restore replaces it.
  Future<void> _createSafetySnapshot() async {
    try {
      final root = await supportDirectory();
      final dir = Directory('${root.path}/safety');
      if (!await dir.exists()) await dir.create(recursive: true);
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
        RegExp(r'[:.]'),
        '-',
      );
      final path = '${dir.path}/pre-restore-$stamp.sqlite';
      await db.customStatement('VACUUM INTO ?', [path]);
      await _pruneSafetySnapshots(dir);
    } catch (_) {
      // Safety copies are best-effort; a full disk must not block a restore
      // the user explicitly asked for.
    }
  }

  static Future<void> _pruneSafetySnapshots(Directory dir) async {
    try {
      final files = await dir
          .list()
          .where((e) => e is File && e.path.endsWith('.sqlite'))
          .cast<File>()
          .toList();
      files.sort((a, b) => b.path.compareTo(a.path));
      for (var i = kSafetySnapshotsToKeep; i < files.length; i++) {
        try {
          await files[i].delete();
        } catch (_) {
          // Ignore one locked file.
        }
      }
    } catch (_) {
      // Pruning is cosmetic.
    }
  }

  // -------------------------------------------------------------------------

  void _validatePassphrase(String passphrase) {
    if (passphrase.length < kBackupMinPassphrase) {
      throw BackupException(
        'Use a passphrase of at least $kBackupMinPassphrase characters.',
      );
    }
    if (passphrase.length > 256) {
      throw const BackupException('Use a passphrase under 256 characters.');
    }
  }

  Future<Uint8List> _runCrypto(Future<Uint8List> Function() work) {
    return runInBackground ? Isolate.run(work) : work();
  }

  static Future<SecretKey> _deriveKey(
    String passphrase,
    Uint8List salt,
    int iterations,
  ) {
    final kdf = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: iterations,
      bits: 256,
    );
    return kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  static Uint8List _randomBytes(int length) {
    final rnd = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rnd.nextInt(256)),
    );
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  Future<Directory> _tempDirectory(String prefix) async {
    final base = await tempDirectory();
    return Directory(
      '${base.path}/$prefix-${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);
  }

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // A leftover cache file is harmless; never fail the operation for it.
    }
  }

  Future<(int, int)> _counts() async {
    final tx = await _count('transactions');
    final accounts = await _count('accounts');
    return (tx, accounts);
  }

  Future<int> _count(String table) async {
    final row = await db
        .customSelect('SELECT COUNT(*) AS c FROM "$table"')
        .getSingle();
    return (row.data['c'] as num?)?.toInt() ?? 0;
  }

  /// Opens the decrypted snapshot with Drift so its migration strategy runs,
  /// then checks that the finished file is healthy before touching live data.
  Future<void> _validateSnapshot(String path) async {
    final probe = AppDatabase(NativeDatabase(File(path)));
    try {
      final versionRow = await probe
          .customSelect('PRAGMA user_version')
          .getSingle();
      final version = (versionRow.data['user_version'] as num?)?.toInt() ?? 0;
      if (version != db.schemaVersion) {
        throw const BackupException(
          'This backup could not be migrated to the current version.',
        );
      }
      final check = await probe
          .customSelect('PRAGMA integrity_check')
          .getSingle();
      final result = check.data['integrity_check']?.toString();
      if (result != 'ok') {
        throw const BackupException('This backup is damaged.');
      }
    } finally {
      await probe.close();
    }
  }

  Future<void> _copySnapshotIntoMain(String path) async {
    await db.customStatement('ATTACH DATABASE ? AS imported', [path]);
    try {
      await db.transaction(() async {
        // Copy in any order; foreign keys are checked once, before commit.
        await db.customStatement('PRAGMA defer_foreign_keys = ON');
        for (final table in db.allTables) {
          final name = table.actualTableName;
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
          throw const BackupException(
            'This backup is inconsistent and was not restored.',
          );
        }
      });
    } finally {
      await db.customStatement('DETACH DATABASE imported');
    }
  }

  static String _basename(String path) {
    final normalized = path.replaceAll('\\', '/');
    final at = normalized.lastIndexOf('/');
    return at < 0 ? normalized : normalized.substring(at + 1);
  }

  static String _uniqueEntryName(String base, Set<String> used) {
    var name = base;
    var i = 1;
    while (used.contains(name)) {
      name = '${i}_$base';
      i++;
    }
    used.add(name);
    return name;
  }
}

/// Parsed plaintext ready to be validated and copied into the live database.
class PreparedRestore {
  final Uint8List database;
  final List<RestoredFile> files;
  final String? attachmentKey;
  final String? avatarName;
  final int attachments;

  const PreparedRestore({
    required this.database,
    this.files = const [],
    this.attachmentKey,
    this.avatarName,
    this.attachments = 0,
  });
}

class RestoredFile {
  final String name;
  final Uint8List bytes;
  const RestoredFile({required this.name, required this.bytes});
}

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    ref.watch(dbProvider),
    attachments: ref.watch(attachmentStoreProvider),
  ),
);

/// Suggested filename, e.g. `arabinda-money-2026-11-21.ambackup`.
String backupFileName([DateTime? now]) =>
    'arabinda-money-${AppDate.dateKey(now ?? DateTime.now())}.ambackup';

/// Extensions the restore picker accepts. New files keep `.ambackup` for
/// compatibility; `.dhbackup` is accepted as an alias.
const backupFileExtensions = ['ambackup', 'dhbackup'];

bool isBackupFileName(String name) {
  final lower = name.toLowerCase();
  return backupFileExtensions.any((ext) => lower.endsWith('.$ext'));
}
