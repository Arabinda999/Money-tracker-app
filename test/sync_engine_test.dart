import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/features/sync/sync_backend.dart';
import 'package:arabinda_money/features/sync/sync_crypto.dart';
import 'package:arabinda_money/features/sync/sync_engine.dart';

void main() {
  late AppDatabase db;
  late SyncVault vault;
  late MemorySyncBackend backend;
  late SyncEngine engine;
  late SyncEngine engine2;
  late AppDatabase db2;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    final data = await SyncVault.create('testPass123!');
    vault = data.vault;
    backend = MemorySyncBackend();
    engine = SyncEngine(
      db: db,
      vault: vault,
      backend: backend,
      deviceId: 'dev1',
      deviceName: 'Phone 1',
    );
    await engine.registerThisDevice();

    db2 = AppDatabase(NativeDatabase.memory());
    engine2 = SyncEngine(
      db: db2,
      vault: vault,
      backend: backend,
      deviceId: 'dev2',
      deviceName: 'Phone 2',
    );
    await engine2.registerThisDevice();
  });

  tearDown(() async {
    await db.close();
    await db2.close();
  });

  test('registers device and stores device record', () async {
    final devices = await engine.devices();
    expect(devices, hasLength(1));
    expect(devices.first.deviceId, equals('dev1'));
    expect(devices.first.name, equals('Phone 1'));
  });

  test('pending outbox is 0 when empty', () async {
    final count = await engine.pendingOutbox();
    expect(count, equals(0));
  });

  test('two devices sync: push from dev1 and pull into dev2', () async {
    // Insert an account so capture has something to sync
    await db.customStatement(
      'INSERT INTO accounts (id, name, type, opening_balance_minor, emoji, '
      'color_value, sort_order, is_archived, is_demo, created_at) '
      "VALUES (1, 'Cash', 0, 0, '💵', 0, 0, 0, 0, 0)",
    );

    // dev1 captures and pushes
    final stats1 = await engine.syncNow();
    expect(stats1.captured, greaterThanOrEqualTo(1));
    expect(stats1.pushed, greaterThanOrEqualTo(1));

    // dev2 pulls and applies
    final stats2 = await engine2.syncNow();
    expect(stats2.applied, greaterThanOrEqualTo(1));

    // Verify the record landed in dev2's sync_records
    final records = await db2.customSelect('SELECT * FROM sync_records').get();
    expect(records.isNotEmpty, isTrue);
  });
}
