import 'package:drift/drift.dart';

import '../db/app_database.dart';

/// Repository for bill splits and split members.
class BillSplitRepository {
  final AppDatabase db;
  BillSplitRepository(this.db);

  /// Watch all bill splits, newest first.
  Stream<List<BillSplit>> watchAll() {
    return (db.select(db.billSplits)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Get all bill splits, newest first.
  Future<List<BillSplit>> getAll() {
    return (db.select(db.billSplits)
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Get a single bill split by ID.
  Future<BillSplit?> byId(int id) {
    return (db.select(db.billSplits)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Watch a single bill split by ID.
  Stream<BillSplit?> watchById(int id) {
    return (db.select(db.billSplits)..where((t) => t.id.equals(id)))
        .watchSingleOrNull();
  }

  /// Watch members for a given split.
  Stream<List<BillSplitMember>> watchMembers(int splitId) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .watch();
  }

  /// Get members for a given split.
  Future<List<BillSplitMember>> getMembers(int splitId) {
    return (db.select(db.billSplitMembers)
          ..where((t) => t.splitId.equals(splitId))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
  }

  /// Create a new bill split with members in a transaction.
  /// Returns the new split ID.
  Future<int> create({
    required String title,
    required String dateKey,
    required int totalMinor,
    required int? payerAccountId,
    required String? note,
    required List<BillSplitMembersCompanion> members,
  }) async {
    return await db.transaction(() async {
      final splitId = await db.into(db.billSplits).insert(
            BillSplitsCompanion.insert(
              title: title,
              dateKey: dateKey,
              totalMinor: totalMinor,
              payerAccountId: payerAccountId == null
                  ? const Value.absent()
                  : Value(payerAccountId),
              note: note == null ? const Value.absent() : Value(note),
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );
      for (final m in members) {
        await db.into(db.billSplitMembers).insert(
              BillSplitMembersCompanion.insert(
                splitId: splitId,
                name: m.name.value,
                shareMinor: m.shareMinor.value,
                isPaid: Value(m.isPaid.value),
                paidOn: m.paidOn.present ? m.paidOn : const Value.absent(),
              ),
            );
      }
      return splitId;
    });
  }

  /// Update a bill split and its members.
  Future<void> update({
    required int splitId,
    required String title,
    required String dateKey,
    required int totalMinor,
    required int? payerAccountId,
    required String? note,
    required List<BillSplitMemberUpdate> members,
  }) async {
    await db.transaction(() async {
      // Update the split
      await (db.update(db.billSplits)..where((t) => t.id.equals(splitId)))
          .write(BillSplitsCompanion(
        title: Value(title),
        dateKey: Value(dateKey),
        totalMinor: Value(totalMinor),
        payerAccountId: payerAccountId == null
            ? const Value.absent()
            : Value(payerAccountId),
        note: note == null ? const Value.absent() : Value(note),
      ));

      // Get existing member IDs
      final existingMembers = await getMembers(splitId);
      final existingIds = existingMembers.map((m) => m.id).toSet();
      final updatedIds = <int>{};

      for (final m in members) {
        if (m.id != null) {
          // Update existing
          updatedIds.add(m.id!);
          await (db.update(db.billSplitMembers)
                ..where((t) => t.id.equals(m.id!)))
              .write(BillSplitMembersCompanion(
            name: Value(m.name),
            shareMinor: Value(m.shareMinor),
            isPaid: Value(m.isPaid),
            paidOn: m.paidOn == null
                ? const Value.absent()
                : Value(m.paidOn!),
          ));
        } else {
          // Insert new
          await db.into(db.billSplitMembers).insert(
                BillSplitMembersCompanion.insert(
                  splitId: splitId,
                  name: m.name,
                  shareMinor: m.shareMinor,
                  isPaid: Value(m.isPaid),
                  paidOn: m.paidOn == null
                      ? const Value.absent()
                      : Value(m.paidOn!),
                ),
              );
        }
      }

      // Delete removed members
      final toDelete = existingIds.difference(updatedIds);
      for (final id in toDelete) {
        await (db.delete(db.billSplitMembers)..where((t) => t.id.equals(id)))
            .go();
      }
    });
  }

  /// Update a single member's paid status and paidOn date.
  Future<void> updateMemberPaid({
    required int memberId,
    required bool isPaid,
    String? paidOn,
  }) async {
    await (db.update(db.billSplitMembers)..where((t) => t.id.equals(memberId)))
        .write(BillSplitMembersCompanion(
      isPaid: Value(isPaid),
      paidOn: paidOn == null ? const Value.absent() : Value(paidOn),
    ));
  }

  /// Delete a bill split and its members.
  Future<void> delete(int splitId) {
    return db.transaction(() async {
      await (db.delete(db.billSplitMembers)
            ..where((t) => t.splitId.equals(splitId)))
          .go();
      await (db.delete(db.billSplits)..where((t) => t.id.equals(splitId)))
          .go();
    });
  }

  /// Restore a bill split and its members (for undo).
  Future<void> restore(BillSplit split, List<BillSplitMember> members) {
    return db.transaction(() async {
      await db.into(db.billSplits).insert(split.toCompanion(true));
      for (final m in members) {
        await db.into(db.billSplitMembers).insert(m.toCompanion(true));
      }
    });
  }
}

/// Helper for updating members in [BillSplitRepository.update].
class BillSplitMemberUpdate {
  final int? id;
  final String name;
  final int shareMinor;
  final bool isPaid;
  final String? paidOn;

  const BillSplitMemberUpdate({
    this.id,
    required this.name,
    required this.shareMinor,
    required this.isPaid,
    this.paidOn,
  });
}
