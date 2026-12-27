import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/backup/backup_service.dart';
import 'package:dhan_diary/features/doc_import/attachment_store.dart';

import 'db_helper.dart';

/// Host half of the Step 2 "R8 / backup round-trip" smoke test.
///
/// R8 minifies the Java/Kotlin layer only; the backup archive, KDF/AES-GCM and
/// SQLite snapshot are Dart/JNI code that runs unchanged in release. What can
/// break after minification is the native glue around it (Tink secure storage,
/// SAF file picker, share sheet) — that is covered by the device checklist in
/// `docs/DATA_BACKUP_AND_IMPORT.md` ("Release (minified) smoke"). This test
/// keeps the production pipeline honest by using the release defaults:
/// 120,000 PBKDF2 iterations and `Isolate.run` for the crypto, a file written
/// through real I/O (like the SAF target), and a restore onto a *fresh* empty
/// database with its own attachment key.
const _pass = 'monsoon-2026-backup-pass';

class _MemoryKeyStore implements AttachmentKeyStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async => this.value = value;
  @override
  Future<void> delete() async => value = null;
}

void main() {
  test(
    'release defaults: createBackup -> file -> fresh install restore -> re-backup',
    () async {
      final rootA = await Directory.systemTemp.createTemp('bk-rel-a-');
      final rootB = await Directory.systemTemp.createTemp('bk-rel-b-');
      final shared = await Directory.systemTemp.createTemp('bk-rel-file-');
      addTearDown(() async {
        for (final d in [rootA, rootB, shared]) {
          if (await d.exists()) await d.delete(recursive: true);
        }
      });

      // ---- Device A: populate a realistic ledger + encrypted receipt. ----
      final dbA = createTestDb();
      addTearDown(dbA.close);
      await seedBasic(dbA);
      final cash = await idOfAccount(dbA, 'Cash');
      final food = await idOfCategory(dbA, 'Food');
      await addTx(
        dbA,
        kind: TxKind.expense,
        amountMinor: 42550,
        accountId: cash,
        categoryId: food,
        note: 'Groceries — राशन',
      );
      await dbA
          .into(dbA.prefs)
          .insertOnConflictUpdate(
            PrefsCompanion.insert(key: 'demo_active', value: '1'),
          );

      final keysA = _MemoryKeyStore();
      final storeA = AttachmentStore(
        keyStore: keysA,
        supportDirectory: () async => rootA,
      );
      final receiptBytes = Uint8List.fromList(List.generate(64, (i) => i));
      final stored = await storeA.store(
        receiptBytes,
        mimeType: 'application/octet-stream',
        extension: 'bin',
      );
      await dbA
          .into(dbA.attachments)
          .insert(
            AttachmentsCompanion.insert(
              filePath: stored.path,
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );

      // Production defaults: iterations = kBackupIterations, isolate on.
      final serviceA = BackupService(
        dbA,
        attachments: storeA,
        tempDirectory: () async => rootA,
        supportDirectory: () async => rootA,
        documentsDirectory: () async => rootA,
      );
      final bytes = await serviceA.createBackup(_pass);

      // SAF-style write: the backup leaves the app as an ordinary file.
      final saved = File(
        '${shared.path}${Platform.pathSeparator}arabinda-money-2026-12-27.ambackup',
      );
      await saved.writeAsBytes(bytes, flush: true);
      final header = BackupHeader.parse(await saved.readAsBytes());
      expect(header.formatVersion, kBackupFormatVersion);
      expect(header.transactions, 1);
      expect(header.accounts, 2);
      expect(header.attachments, 1);

      // ---- Device B: empty database, new key store, new app-support dir. ----
      final dbB = createTestDb();
      addTearDown(dbB.close);
      final keysB = _MemoryKeyStore();
      final storeB = AttachmentStore(
        keyStore: keysB,
        supportDirectory: () async => rootB,
      );
      final serviceB = BackupService(
        dbB,
        attachments: storeB,
        tempDirectory: () async => rootB,
        supportDirectory: () async => rootB,
        documentsDirectory: () async => rootB,
      );

      // Wrong passphrase first: must fail cleanly and leave B empty.
      await expectLater(
        serviceB.restoreBackup(await saved.readAsBytes(), 'not-the-passphrase'),
        throwsA(isA<BackupException>()),
      );
      expect(await dbB.select(dbB.transactions).get(), isEmpty);

      final restored = await serviceB.restoreBackup(
        await saved.readAsBytes(),
        _pass,
      );
      expect(restored.transactions, 1);
      expect(restored.accounts, 2);
      expect(restored.categories, 3);
      expect(restored.attachments, 1);

      final txs = await dbB.select(dbB.transactions).get();
      expect(txs, hasLength(1));
      expect(txs.single.amountMinor, 42550);
      expect(txs.single.note, 'Groceries — राशन');
      expect(
        (await (dbB.select(dbB.prefs)
              ..where((p) => p.key.equals('demo_active')))
            .getSingle())
            .value,
        '1',
      );

      // The receipt key travelled inside the archive and still decrypts.
      expect(keysB.value, keysA.value);
      final rows = await dbB.select(dbB.attachments).get();
      expect(rows, hasLength(1));
      expect(await storeB.read(rows.single.filePath), receiptBytes);

      // Re-backup from B succeeds and reports the same ledger: the restored
      // database is a valid source, not just readable rows.
      final again = await serviceB.createBackup(_pass);
      final headerAgain = BackupHeader.parse(again);
      expect(headerAgain.transactions, 1);
      expect(headerAgain.accounts, 2);
      expect(headerAgain.attachments, 1);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
