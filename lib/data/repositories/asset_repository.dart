import 'package:drift/drift.dart';

import '../../domain/models/enums.dart';
import '../db/app_database.dart';

/// CRUD for the generic Wealth Hub asset rows.
class AssetRepository {
  final AppDatabase db;
  AssetRepository(this.db);

  Stream<List<Asset>> watchAll({bool includeArchived = false}) {
    final q = db.select(db.assets);
    if (!includeArchived) {
      q.where((t) => t.isArchived.equals(false));
    }
    q.orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    return q.watch();
  }

  Future<List<Asset>> getAll({bool includeArchived = false}) {
    final q = db.select(db.assets);
    if (!includeArchived) {
      q.where((t) => t.isArchived.equals(false));
    }
    q.orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);
    return q.get();
  }

  Future<Asset?> byId(int id) =>
      (db.select(db.assets)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Asset?> watchById(int id) =>
      (db.select(db.assets)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<int> insert(AssetsCompanion entry) =>
      db.into(db.assets).insert(entry);

  Future<bool> update(Asset asset) =>
      db.update(db.assets).replace(asset);

  Future<void> setIncludeInNetWorth(int id, bool include) =>
      (db.update(db.assets)..where((t) => t.id.equals(id))).write(
        AssetsCompanion(includeInNetWorth: Value(include)),
      );

  Future<void> archive(int id) =>
      (db.update(db.assets)..where((t) => t.id.equals(id))).write(
        AssetsCompanion(
          isArchived: const Value(true),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ),
      );

  Future<void> deleteById(int id) =>
      (db.delete(db.assets)..where((t) => t.id.equals(id))).go();

  Future<int> count() async {
    final c = db.assets.id.count();
    final q = db.selectOnly(db.assets)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }

  /// Assets grouped for the Holdings tab.
  Future<Map<AssetGroup, List<Asset>>> grouped() async {
    final rows = await getAll();
    final out = <AssetGroup, List<Asset>>{};
    for (final a in rows) {
      out.putIfAbsent(a.type.group, () => []).add(a);
    }
    return out;
  }
}
