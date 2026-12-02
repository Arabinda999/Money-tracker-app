import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import 'passphrase_strength.dart';

/// Bump when the file layout changes. Restores reject unknown versions.
const int kBackupFormatVersion = 1;
const int kBackupIterations = 120000;
const int kBackupMinPassphrase = kPassphraseMinLength;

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
    required this.headerBytes,
    required this.headerLength,
  });

  static BackupHeader parse(Uint8List file) {
    final newline = file.indexOf(0x0A);
    if (newline <= 0 || newline > 8192) {
      throw const BackupException('This is not an Arabinda Money backup.');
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
      throw const BackupException('This is not an Arabinda Money backup.');
    }
    final version = map['version'];
    if (version is! int || version < 1) {
      throw const BackupException('This backup file is damaged.');
    }
    if (version > kBackupFormatVersion) {
      throw const BackupException(
        'This backup was made by a newer version of Arabinda Money.',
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
  const BackupRestoreResult({
    required this.backupCreatedAt,
    required this.transactions,
    required this.accounts,
    required this.categories,
  });
}

/// Snapshots the live database with `VACUUM INTO`, then encrypts the snapshot
/// with AES-256-GCM under a PBKDF2-derived passphrase key.
///
/// File layout:
///   `utf8 JSON header\n`
///   `32-byte HMAC-SHA256 of the header, keyed by the derived key`
///   `ciphertext (same length as the database)`
///   `16-byte GCM tag`
class BackupService {
  final AppDatabase db;
  final int iterations;
  final bool runInBackground;
  final Future<Directory> Function() tempDirectory;

  BackupService(
    this.db, {
    this.iterations = kBackupIterations,
    this.runInBackground = true,
    Future<Directory> Function()? tempDirectory,
  }) : tempDirectory = tempDirectory ?? getTemporaryDirectory;

  Future<Uint8List> createBackup(String passphrase) async {
    _validatePassphrase(passphrase);
    final dir = await _tempDirectory('ambackup');
    try {
      final path = '${dir.path}/snapshot.sqlite';
      await db.customStatement('VACUUM INTO ?', [path]);
      final snapshot = await File(path).readAsBytes();

      final salt = _randomBytes(16);
      final nonce = _randomBytes(12);
      final counts = await _counts();
      final headerMap = <String, dynamic>{
        'format': 'arabinda-money-backup',
        'version': kBackupFormatVersion,
        'schema': db.schemaVersion,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'kdf': 'PBKDF2-HMAC-SHA256',
        'iterations': iterations,
        'cipher': 'AES-256-GCM',
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
        'transactions': counts.$1,
        'accounts': counts.$2,
      };
      final headerBytes = Uint8List.fromList(
        utf8.encode(jsonEncode(headerMap)),
      );

      // Prefix is [headerMac 32][ciphertext][gcmTag 16].
      final payload = await _runCrypto(() async {
        final key = await _deriveKey(passphrase, salt, iterations);
        final headerMac = await Hmac.sha256().calculateMac(
          headerBytes,
          secretKey: key,
        );
        final box = await AesGcm.with256bits().encrypt(
          snapshot,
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
        'This backup was made by a newer version of Arabinda Money. '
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

    final dir = await _tempDirectory('ambrestore');
    try {
      final path = '${dir.path}/restore.sqlite';
      await File(path).writeAsBytes(plaintext, flush: true);
      await _validateSnapshot(path);
      await _copySnapshotIntoMain(path);
    } finally {
      await _deleteQuietly(dir);
    }

    final counts = await _counts();
    return BackupRestoreResult(
      backupCreatedAt: header.createdAt,
      transactions: counts.$1,
      accounts: counts.$2,
      categories: await _count('categories'),
    );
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
}

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(ref.watch(dbProvider)),
);

/// Suggested filename, e.g. `arabinda-money-2026-11-21.ambackup`.
String backupFileName([DateTime? now]) =>
    'arabinda-money-${AppDate.dateKey(now ?? DateTime.now())}.ambackup';
