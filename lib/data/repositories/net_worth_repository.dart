import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Snapshot CRUD for the net-worth trend chart.
///
/// One row per calendar month is the intended cadence, enforced by the unique
/// index on [NetWorthSnapshots.dateKey]. [upsert] makes re-saving the same
/// month idempotent instead of creating duplicates.
class NetWorthRepository {
  final AppDatabase db;
  NetWorthRepository(this.db);

  /// Newest first — the order the list and chart read naturally.
  Stream<List<NetWorthSnapshot>> watchAll() {
    return (db.select(db.netWorthSnapshots)
          ..orderBy([(t) => OrderingTerm.desc(t.dateKey)]))
        .watch();
  }

  Future<List<NetWorthSnapshot>> getAll() {
    return (db.select(db.netWorthSnapshots)
          ..orderBy([(t) => OrderingTerm.desc(t.dateKey)]))
        .get();
  }

  /// The most recent snapshot, or null when none exist.
  Future<NetWorthSnapshot?> latest() {
    return (db.select(db.netWorthSnapshots)
          ..orderBy([(t) => OrderingTerm.desc(t.dateKey)])
          ..limit(1))
        .getSingleOrNull();
  }

  /// Insert or update the snapshot for [dateKey]. Returns the row id.
  Future<int> upsert({
    required String dateKey,
    required int assetsMinor,
    required int liabilitiesMinor,
  }) async {
    final existing = await (db.select(db.netWorthSnapshots)
          ..where((t) => t.dateKey.equals(dateKey)))
        .getSingleOrNull();
    if (existing != null) {
      await (db.update(db.netWorthSnapshots)
            ..where((t) => t.id.equals(existing.id)))
          .write(NetWorthSnapshotsCompanion(
        assetsMinor: Value(assetsMinor),
        liabilitiesMinor: Value(liabilitiesMinor),
      ));
      return existing.id;
    }
    return db.into(db.netWorthSnapshots).insert(
          NetWorthSnapshotsCompanion.insert(
            dateKey: dateKey,
            assetsMinor: Value(assetsMinor),
            liabilitiesMinor: Value(liabilitiesMinor),
          ),
        );
  }

  Future<void> deleteById(int id) =>
      (db.delete(db.netWorthSnapshots)..where((t) => t.id.equals(id))).go();

  /// Undo for [deleteById]: re-inserts the same payload (new id).
  Future<void> restore(NetWorthSnapshot snapshot) => db
      .into(db.netWorthSnapshots)
      .insert(snapshot.toCompanion(true));

  Future<int> count() async {
    final c = db.netWorthSnapshots.id.count();
    final q = db.selectOnly(db.netWorthSnapshots)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }
}
