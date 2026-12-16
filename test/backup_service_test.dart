import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/backup/backup_service.dart';
import 'package:dhan_diary/features/doc_import/attachment_store.dart';

import 'db_helper.dart';

const _pass = 'open sesame 123';

BackupService _service(AppDatabase db) => BackupService(
  db,
  iterations: 10000,
  runInBackground: false,
  tempDirectory: () async => Directory.systemTemp,
);

void main() {
  test('backup round-trips every row and replaces changed data', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 42550,
      accountId: cash,
      categoryId: food,
      note: 'Groceries',
    );
    await db
        .into(db.prefs)
        .insertOnConflictUpdate(
          PrefsCompanion.insert(key: 'demo_active', value: '1'),
        );

    final service = _service(db);
    final bytes = await service.createBackup(_pass);

    final header = BackupHeader.parse(bytes);
    expect(header.formatVersion, kBackupFormatVersion);
    expect(header.schemaVersion, db.schemaVersion);
    expect(header.transactions, 1);
    expect(header.accounts, 2);

    // Change the live database after the snapshot: restore must undo this.
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 99900,
      accountId: cash,
      categoryId: food,
      note: 'After backup',
    );
    await (db.update(db.accounts)..where((a) => a.id.equals(cash))).write(
      const AccountsCompanion(name: Value('Wallet')),
    );

    final result = await service.restoreBackup(bytes, _pass);

    expect(result.transactions, 1);
    expect(result.accounts, 2);
    expect(result.categories, 3);

    final txs = await db.select(db.transactions).get();
    expect(txs, hasLength(1));
    expect(txs.single.amountMinor, 42550);
    expect(txs.single.note, 'Groceries');

    final accounts = await db.select(db.accounts).get();
    expect(accounts.map((a) => a.name), containsAll(['Cash', 'HDFC']));
    expect(accounts.map((a) => a.name), isNot(contains('Wallet')));

    final demo = await (db.select(
      db.prefs,
    )..where((p) => p.key.equals('demo_active'))).getSingle();
    expect(demo.value, '1');
  });

  test('runs backup crypto in an isolate without capturing the database', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 12300,
      accountId: cash,
      categoryId: food,
      note: 'Isolate path',
    );

    // Default service: `runInBackground` is true, so the key derivation and
    // AES-GCM work happen in Isolate.run. The closure must not capture
    // `this`, because the drift database is not sendable between isolates.
    final service = BackupService(
      db,
      iterations: 10000,
      tempDirectory: () async => Directory.systemTemp,
    );

    final bytes = await service.createBackup(_pass);
    final result = await service.restoreBackup(bytes, _pass);

    expect(result.transactions, 1);
    final txs = await db.select(db.transactions).get();
    expect(txs.single.note, 'Isolate path');
  });

  test('wrong passphrase leaves the database untouched', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final cash = await idOfAccount(db, 'Cash');
    final food = await idOfCategory(db, 'Food');
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 1000,
      accountId: cash,
      categoryId: food,
    );

    final service = _service(db);
    final bytes = await service.createBackup(_pass);

    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 2000,
      accountId: cash,
      categoryId: food,
    );

    await expectLater(
      service.restoreBackup(bytes, 'not the passphrase'),
      throwsA(
        isA<BackupException>().having(
          (e) => e.message,
          'message',
          contains('Wrong passphrase'),
        ),
      ),
    );

    expect(await db.select(db.transactions).get(), hasLength(2));
  });

  test('a tampered byte is rejected', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final service = _service(db);
    final bytes = await service.createBackup(_pass);

    final tampered = Uint8List.fromList(bytes);
    tampered[tampered.length - 20] ^= 0x40;

    await expectLater(
      service.restoreBackup(tampered, _pass),
      throwsA(isA<BackupException>()),
    );
  });

  test('a tampered header is rejected by the header HMAC', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final service = _service(db);
    final bytes = await service.createBackup(_pass);

    // Change the authenticated transaction count without touching the cipher.
    final newline = bytes.indexOf(0x0A);
    final text = utf8.decode(bytes.sublist(0, newline));
    final at = text.indexOf('"transactions":0');
    expect(at, greaterThan(0));
    final tampered = Uint8List.fromList(bytes);
    tampered[at + 15] = '9'.codeUnitAt(0); // 0 -> 9

    await expectLater(
      service.restoreBackup(tampered, _pass),
      throwsA(isA<BackupException>()),
    );
  });

  test('rejects non-backup bytes', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final service = _service(db);

    await expectLater(
      service.restoreBackup(
        Uint8List.fromList(utf8.encode('just some text\n')),
        _pass,
      ),
      throwsA(isA<BackupException>()),
    );
  });

  test('enforces a minimum passphrase length', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    await expectLater(
      _service(db).createBackup('short'),
      throwsA(isA<BackupException>()),
    );
  });

  test('refuses a backup from a newer schema before decrypting', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);

    // A structurally valid header whose schema is newer than this app.
    // The guard must reject it on the header alone, before any KDF work.
    final header = jsonEncode({
      'format': 'arabinda-money-backup',
      'version': kBackupFormatVersion,
      'schema': db.schemaVersion + 1,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': 10000,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(List<int>.filled(16, 1)),
      'nonce': base64Encode(List<int>.filled(12, 2)),
      'transactions': 0,
      'accounts': 0,
      'attachments': 0,
      'checksum': base64Encode(List<int>.filled(32, 3)),
    });
    final bytes = Uint8List.fromList([
      ...utf8.encode(header),
      0x0A,
      ...List<int>.filled(64, 0), // header HMAC + cipher block + tag
    ]);

    await expectLater(
      _service(db).restoreBackup(bytes, _pass),
      throwsA(
        isA<BackupException>().having(
          (e) => e.message,
          'message',
          contains('newer version'),
        ),
      ),
    );
  });

  test('backup filename is date-stamped', () {
    expect(
      backupFileName(DateTime(2026, 11, 21)),
      'arabinda-money-2026-11-21.ambackup',
    );
  });

  test(
    'v2 backup carries attachments and restores them on a new device',
    () async {
      final root1 = await Directory.systemTemp.createTemp('bk1-');
      final root2 = await Directory.systemTemp.createTemp('bk2-');
      addTearDown(() async {
        if (await root1.exists()) await root1.delete(recursive: true);
        if (await root2.exists()) await root2.delete(recursive: true);
      });

      final key1 = base64Encode(List<int>.generate(32, (i) => i));
      final keys1 = _FakeKeyStore()..value = key1;
      final store1 = AttachmentStore(
        keyStore: keys1,
        supportDirectory: () async => root1,
      );
      final blob = Uint8List.fromList([1, 2, 3, 4, 5]);
      final dir1 = await store1.attachmentsDirectory();
      final original = File('${dir1.path}/receipt.enc');
      await original.writeAsBytes(blob);

      final db = createTestDb();
      addTearDown(db.close);
      await seedBasic(db);
      await db
          .into(db.attachments)
          .insert(
            AttachmentsCompanion.insert(
              filePath: original.path,
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );

      final service1 = BackupService(
        db,
        iterations: 10000,
        runInBackground: false,
        tempDirectory: () async => root1,
        attachments: store1,
        supportDirectory: () async => root1,
        documentsDirectory: () async => root1,
      );
      final bytes = await service1.createBackup(_pass);
      expect(BackupHeader.parse(bytes).attachments, 1);

      // A fresh phone: new database, new app-support directory, new key.
      final keys2 = _FakeKeyStore();
      final store2 = AttachmentStore(
        keyStore: keys2,
        supportDirectory: () async => root2,
      );
      final db2 = createTestDb();
      addTearDown(db2.close);
      await seedBasic(db2);
      final service2 = BackupService(
        db2,
        iterations: 10000,
        runInBackground: false,
        tempDirectory: () async => root2,
        attachments: store2,
        supportDirectory: () async => root2,
        documentsDirectory: () async => root2,
      );

      final result = await service2.restoreBackup(bytes, _pass);
      expect(result.attachments, 1);
      expect(keys2.value, key1);

      final rows = await db2.select(db2.attachments).get();
      expect(rows, hasLength(1));
      expect(rows.single.filePath, isNot(original.path));
      final restored = File(rows.single.filePath);
      expect(await restored.exists(), isTrue);
      expect(await restored.readAsBytes(), blob);

      // A safety snapshot of the pre-restore database is kept on the device.
      expect(await Directory('${root2.path}/safety').exists(), isTrue);
    },
  );

  test('restores a legacy v1 backup (raw SQLite payload)', () async {
    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final cash = await idOfAccount(db, 'Cash');
    await addTx(db, kind: TxKind.expense, amountMinor: 700, accountId: cash);

    final file = await _buildLegacyV1Backup(db, _pass);

    final restoredDb = createTestDb();
    addTearDown(restoredDb.close);
    final result = await _service(restoredDb).restoreBackup(file, _pass);

    expect(result.transactions, 1);
    expect(
      await restoredDb.select(restoredDb.transactions).get(),
      hasLength(1),
    );
  });
}

class _FakeKeyStore implements AttachmentKeyStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;

  @override
  Future<void> delete() async => value = null;
}

Future<Uint8List> _buildLegacyV1Backup(
  AppDatabase db,
  String passphrase,
) async {
  final dir = await Directory.systemTemp.createTemp('v1-');
  try {
    final path = '${dir.path}/snapshot.sqlite';
    await db.customStatement('VACUUM INTO ?', [path]);
    final snapshot = await File(path).readAsBytes();

    final salt = Uint8List.fromList(List<int>.filled(16, 1));
    final nonce = Uint8List.fromList(List<int>.filled(12, 2));
    final header = jsonEncode({
      'format': 'arabinda-money-backup',
      'version': 1,
      'schema': db.schemaVersion,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': 10000,
      'cipher': 'AES-256-GCM',
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'transactions': 0,
      'accounts': 0,
    });
    final headerBytes = utf8.encode(header);
    final key = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: 10000,
      bits: 256,
    ).deriveKey(secretKey: SecretKey(utf8.encode(passphrase)), nonce: salt);
    final mac = await Hmac.sha256().calculateMac(headerBytes, secretKey: key);
    final box = await AesGcm.with256bits().encrypt(
      snapshot,
      secretKey: key,
      nonce: nonce,
    );
    return Uint8List.fromList([
      ...headerBytes,
      0x0A,
      ...mac.bytes,
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
  } finally {
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
