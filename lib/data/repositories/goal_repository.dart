import 'package:drift/drift.dart';

import '../../domain/models/enums.dart';
import '../db/app_database.dart';

/// Goals + contributions.
class GoalRepository {
  final AppDatabase db;
  GoalRepository(this.db);

  Stream<List<Goal>> watchAll() => (db.select(db.goals)
        ..orderBy([
          (t) => OrderingTerm.desc(t.priority),
          (t) => OrderingTerm.desc(t.createdAt),
        ]))
      .watch();

  Future<List<Goal>> getAll() => (db.select(db.goals)
        ..orderBy([
          (t) => OrderingTerm.desc(t.priority),
          (t) => OrderingTerm.desc(t.createdAt),
        ]))
      .get();

  Future<Goal?> byId(int id) =>
      (db.select(db.goals)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Goal?> watchById(int id) =>
      (db.select(db.goals)..where((t) => t.id.equals(id))).watchSingleOrNull();

  Future<int> insert(GoalsCompanion entry) =>
      db.into(db.goals).insert(entry);

  Future<bool> update(Goal goal) => db.update(db.goals).replace(goal);

  Future<void> setStatus(int id, GoalStatus status) =>
      (db.update(db.goals)..where((t) => t.id.equals(id))).write(
        GoalsCompanion(status: Value(status)),
      );

  Future<void> deleteById(int id) async {
    await (db.delete(db.goalContributions)
          ..where((t) => t.goalId.equals(id)))
        .go();
    await (db.delete(db.goals)..where((t) => t.id.equals(id))).go();
  }

  Stream<List<GoalContribution>> watchContributions(int goalId) =>
      (db.select(db.goalContributions)
            ..where((t) => t.goalId.equals(goalId))
            ..orderBy([(t) => OrderingTerm.desc(t.dateKey)]))
          .watch();

  Future<List<GoalContribution>> contributions(int goalId) =>
      (db.select(db.goalContributions)
            ..where((t) => t.goalId.equals(goalId))
            ..orderBy([(t) => OrderingTerm.desc(t.dateKey)]))
          .get();

  Future<int> addContribution(GoalContributionsCompanion entry) =>
      db.into(db.goalContributions).insert(entry);

  Future<void> deleteContribution(int id) =>
      (db.delete(db.goalContributions)..where((t) => t.id.equals(id))).go();

  /// Saved per goal (contributions include negative withdrawals).
  Future<Map<int, int>> savedByGoal() async {
    final rows = await db.customSelect(
      'SELECT goal_id AS goal_id, COALESCE(SUM(amount_minor), 0) AS saved '
      'FROM goal_contributions GROUP BY goal_id',
    ).get();
    return {
      for (final r in rows) r.read<int>('goal_id'): r.read<int>('saved'),
    };
  }

  Future<int> savedMinor(int goalId) async {
    final row = await db.customSelect(
      'SELECT COALESCE(SUM(amount_minor), 0) AS saved '
      'FROM goal_contributions WHERE goal_id = ?',
      variables: [Variable.withInt(goalId)],
    ).getSingle();
    return row.read<int>('saved');
  }

  /// Per goal, the set of date keys (YYYY-MM-DD) whose net contribution is
  /// positive. Used to compute daily contribution streaks without loading
  /// every row into memory per card.
  Future<Map<int, Set<String>>> positiveDayKeysByGoal() async {
    final rows = await db.customSelect(
      'SELECT goal_id AS goal_id, date_key AS date_key, '
      'SUM(amount_minor) AS net '
      'FROM goal_contributions '
      'GROUP BY goal_id, date_key '
      'HAVING SUM(amount_minor) > 0',
    ).get();
    final out = <int, Set<String>>{};
    for (final r in rows) {
      out
          .putIfAbsent(r.read<int>('goal_id'), () => <String>{})
          .add(r.read<String>('date_key'));
    }
    return out;
  }
}
