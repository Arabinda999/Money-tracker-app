import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/prefs/settings_store.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/data/delete_all_data_service.dart';
import 'package:dhan_diary/features/doc_import/attachment_store.dart';
import 'package:dhan_diary/features/security/security_store.dart';

import 'db_helper.dart';

class _MemorySecrets implements SecretStore {
  final Map<String, String> values = {
    'app_lock_pin_hash': 'hash',
    'app_lock_pin_salt': 'salt',
    'amb_sync_dek_v1': 'dek',
  };

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('dhan-delete-');
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('erases rows, attachments, avatar files and secrets', () async {
    SharedPreferences.setMockInitialValues({
      'onboarded': true,
      'app_lock_enabled': true,
    });
    final prefs = await SharedPreferences.getInstance();
    final settings = SettingsStore(prefs);

    final db = createTestDb();
    addTearDown(db.close);
    await seedBasic(db);
    final cash = await idOfAccount(db, 'Cash');
    await addTx(db, kind: TxKind.expense, amountMinor: 1200, accountId: cash);

    // Encrypted attachment + avatar image on disk.
    final attachmentDir = Directory('${root.path}/attachments');
    await attachmentDir.create(recursive: true);
    final attachment = File('${attachmentDir.path}/receipt.enc');
    await attachment.writeAsBytes([1, 2, 3]);
    final avatar = File('${root.path}/avatar_123.jpg');
    await avatar.writeAsBytes([9, 9, 9]);
    final safety = Directory('${root.path}/safety');
    await safety.create(recursive: true);
    final snapshot = File('${safety.path}/pre-import-1.sqlite');
    await snapshot.writeAsBytes([4, 5, 6]);

    final secrets = _MemorySecrets();
    final service = DeleteAllDataService(
      db: db,
      attachments: AttachmentStore(supportDirectory: () async => root),
      settings: settings,
      secrets: secrets,
      documentsDirectory: () async => root,
      supportDirectory: () async => root,
    );

    await service.deleteEverything();

    expect(await db.select(db.transactions).get(), isEmpty);
    expect(await db.select(db.accounts).get(), isEmpty);
    expect(await attachmentDir.exists(), isFalse);
    expect(await avatar.exists(), isFalse);
    expect(await safety.exists(), isFalse);
    expect(settings.onboarded, isFalse);
    expect(settings.lockEnabled, isFalse);
    expect(secrets.values, isEmpty);
  });
}
