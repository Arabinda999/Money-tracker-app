import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/net_worth_repository.dart';

import 'db_helper.dart';

void main() {
  late AppDatabase db;
  late NetWorthRepository repo;

  setUp(() {
    db = createTestDb();
    repo = NetWorthRepository(db);
  });

  tearDown(() => db.close());

  test('upsert inserts a snapshot', () async {
    await repo.upsert(
      dateKey: '2026-11-01',
      assetsMinor: 50000000,
      liabilitiesMinor: 12000000,
    );

    expect(await repo.count(), 1);
    final latest = await repo.latest();
    expect(latest, isNotNull);
    expect(latest!.dateKey, '2026-11-01');
    expect(latest.assetsMinor, 50000000);
    expect(latest.liabilitiesMinor, 12000000);
  });

  test('upsert for the same date updates instead of duplicating', () async {
    await repo.upsert(
      dateKey: '2026-11-01',
      assetsMinor: 50000000,
      liabilitiesMinor: 12000000,
    );
    await repo.upsert(
      dateKey: '2026-11-01',
      assetsMinor: 60000000,
      liabilitiesMinor: 10000000,
    );

    expect(await repo.count(), 1);
    final latest = await repo.latest();
    expect(latest!.assetsMinor, 60000000);
    expect(latest.liabilitiesMinor, 10000000);
  });

  test('getAll returns snapshots newest first', () async {
    await repo.upsert(
        dateKey: '2026-09-01', assetsMinor: 100, liabilitiesMinor: 0);
    await repo.upsert(
        dateKey: '2026-11-01', assetsMinor: 300, liabilitiesMinor: 0);
    await repo.upsert(
        dateKey: '2026-10-01', assetsMinor: 200, liabilitiesMinor: 0);

    final all = await repo.getAll();
    expect(all.map((s) => s.dateKey),
        ['2026-11-01', '2026-10-01', '2026-09-01']);
  });

  test('latest returns the most recent month, not the last inserted', () async {
    await repo.upsert(
        dateKey: '2026-11-01', assetsMinor: 300, liabilitiesMinor: 0);
    await repo.upsert(
        dateKey: '2026-09-01', assetsMinor: 100, liabilitiesMinor: 0);

    final latest = await repo.latest();
    expect(latest!.dateKey, '2026-11-01');
  });

  test('deleteById removes a row and restore brings it back', () async {
    await repo.upsert(
      dateKey: '2026-11-01',
      assetsMinor: 50000000,
      liabilitiesMinor: 12000000,
    );
    final saved = (await repo.getAll()).single;

    await repo.deleteById(saved.id);
    expect(await repo.count(), 0);

    await repo.restore(saved);
    expect(await repo.count(), 1);
    final restored = await repo.latest();
    expect(restored!.assetsMinor, 50000000);
    expect(restored.liabilitiesMinor, 12000000);
  });

  test('watchAll emits newest first', () async {
    await repo.upsert(
        dateKey: '2026-10-01', assetsMinor: 200, liabilitiesMinor: 0);

    final first = await repo.watchAll().first;
    expect(first.single.dateKey, '2026-10-01');
  });
}
