import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/features/backup/backup_service.dart';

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
}
