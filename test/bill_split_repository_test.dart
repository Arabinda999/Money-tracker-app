import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/bill_split_repository.dart';

/// Integration-style tests for [BillSplitRepository].
void main() {
  group('BillSplitRepository', () {
    late AppDatabase db;
    late BillSplitRepository repo;

    setUp(() async {
      driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
      db = AppDatabase(NativeDatabase.memory());
      repo = BillSplitRepository(db);
    });

    tearDown(() => db.close());

    test('watchAll returns empty initially', () async {
      final stream = repo.watchAll();
      // First emission should be an empty list
      final first = await stream.first;
      expect(first, equals([]));
    });

    test('create and read back', () async {
      final now = DateTime.now();
      final dateKey = AppDate.dateKey(now);

      final splitId = await repo.create(
        title: 'Dinner',
        dateKey: dateKey,
        totalMinor: 15000, // ₹150
        payerAccountId: null,
        note: 'Pizza night',
        members: const [],
      );

      expect(splitId, greaterThan(0));

      final all = await repo.getAll();
      expect(all.length, equals(1));
      expect(all[0].title, equals('Dinner'));
      expect(all[0].dateKey, equals(dateKey));
      expect(all[0].totalMinor, equals(15000));

      final byId = await repo.byId(splitId);
      expect(byId, isNotNull);
      expect(byId!.title, equals('Dinner'));
    });

    test('update and delete', () async {
      final now = DateTime.now();
      final dateKey = AppDate.dateKey(now);

      final splitId = await repo.create(
        title: 'Original',
        dateKey: dateKey,
        totalMinor: 10000,
        payerAccountId: null,
        note: '',
        members: const [],
      );

      await repo.update(
        splitId: splitId,
        title: 'Updated',
        dateKey: dateKey,
        totalMinor: 20000,
        payerAccountId: null,
        note: 'Updated note',
        members: [],
      );

      final updated = await repo.byId(splitId);
      expect(updated!.title, equals('Updated'));
      expect(updated.totalMinor, equals(20000));

      await repo.delete(splitId);
      final afterDelete = await repo.getAll();
      expect(afterDelete.length, equals(0));
    });

    test('paid member updates', () async {
      final now = DateTime.now();
      final dateKey = AppDate.dateKey(now);

      final splitId = await repo.create(
        title: 'Lunch',
        dateKey: dateKey,
        totalMinor: 6000,
        payerAccountId: null,
        note: '',
        members: const [],
      );

      // Add members
      await repo.update(
        splitId: splitId,
        title: 'Lunch',
        dateKey: dateKey,
        totalMinor: 6000,
        payerAccountId: null,
        note: '',
        members: [
          BillSplitMemberUpdate(
            name: 'Alice',
            shareMinor: 3000,
            isPaid: true,
            paidOn: '2026-01-15',
          ),
          BillSplitMemberUpdate(
            name: 'Bob',
            shareMinor: 3000,
            isPaid: false,
            paidOn: null,
          ),
        ],
      );

      final members = await repo.getMembers(splitId);
      expect(members.length, equals(2));
      expect(members[0].name, equals('Alice'));
      expect(members[0].isPaid, equals(true));
      expect(members[0].paidOn, equals('2026-01-15'));
      expect(members[1].name, equals('Bob'));
      expect(members[1].isPaid, equals(false));
      expect(members[1].paidOn, isNull);

      // Update Bob to paid
      await repo.updateMemberPaid(
        memberId: members[1].id,
        isPaid: true,
        paidOn: '2026-01-16',
      );

      final updatedMembers = await repo.getMembers(splitId);
      expect(updatedMembers[1].isPaid, equals(true));
      expect(updatedMembers[1].paidOn, equals('2026-01-16'));
    });
  });
}