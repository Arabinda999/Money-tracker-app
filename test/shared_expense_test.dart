import 'dart:convert';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/data/repositories/bill_split_repository.dart';
import 'package:dhan_diary/features/bill_split/bill_split_screen.dart';
import 'package:dhan_diary/features/bill_split/share_file_codec.dart';

import 'db_helper.dart';

const _pass = 'correct horse battery';

BillSplitMembersCompanion _member(
  String name,
  int share, {
  bool paid = false,
  String? paidOn,
}) {
  return BillSplitMembersCompanion.insert(
    splitId: 0,
    name: name,
    shareMinor: share,
    isPaid: Value(paid),
    paidOn: Value(paid ? paidOn : null),
  );
}

void main() {
  group('ShareFileCodec', () {
    test('round-trips a payload and uses fresh salt/nonce each time', () async {
      final payload = <String, dynamic>{
        'format': ShareFileCodec.payloadFormat,
        'version': ShareFileCodec.payloadVersion,
        'splits': [
          {
            'title': 'Dinner',
            'totalMinor': 90000,
            'members': [
              {'name': 'Alice', 'shareMinor': 45000, 'isPaid': true},
            ],
          },
        ],
      };
      final a = await ShareFileCodec.encrypt(payload, _pass);
      final b = await ShareFileCodec.encrypt(payload, _pass);
      expect(base64Encode(a), isNot(base64Encode(b)));
      final out = await ShareFileCodec.decrypt(a, _pass);
      expect(jsonEncode(out), jsonEncode(payload));
    });

    test('rejects short passphrases when encrypting', () async {
      await expectLater(
        ShareFileCodec.encrypt({'x': 1}, 'short'),
        throwsA(isA<ShareFileException>()),
      );
    });

    test('wrong passphrase reports a clean error', () async {
      final bytes = await ShareFileCodec.encrypt({'x': 1}, _pass);
      await expectLater(
        ShareFileCodec.decrypt(bytes, 'another passphrase'),
        throwsA(
          isA<ShareFileException>().having(
            (e) => e.message,
            'message',
            ShareFileCodec.wrongPassphraseMessage,
          ),
        ),
      );
    });

    test('tampered ciphertext is rejected', () async {
      final bytes = await ShareFileCodec.encrypt({'x': 1}, _pass);
      final env = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final ct = base64Decode(env['cipherText'] as String);
      ct[0] = ct[0] ^ 0x01;
      env['cipherText'] = base64Encode(ct);
      final tampered = Uint8List.fromList(utf8.encode(jsonEncode(env)));
      await expectLater(
        ShareFileCodec.decrypt(tampered, _pass),
        throwsA(
          isA<ShareFileException>().having(
            (e) => e.message,
            'message',
            ShareFileCodec.wrongPassphraseMessage,
          ),
        ),
      );
    });

    test('rejects non-share files and damaged envelopes', () async {
      await expectLater(
        ShareFileCodec.decrypt(
          Uint8List.fromList(utf8.encode('not a share file')),
          _pass,
        ),
        throwsA(
          isA<ShareFileException>().having(
            (e) => e.message,
            'message',
            ShareFileCodec.notAFileMessage,
          ),
        ),
      );
      final broken = Uint8List.fromList(
        utf8.encode(
          jsonEncode({'format': ShareFileCodec.format, 'version': 1}),
        ),
      );
      await expectLater(
        ShareFileCodec.decrypt(broken, _pass),
        throwsA(
          isA<ShareFileException>().having(
            (e) => e.message,
            'message',
            ShareFileCodec.damagedMessage,
          ),
        ),
      );
    });
  });

  group('BillSplitRepository shared-expense ledger', () {
    late AppDatabase db;
    late BillSplitRepository repo;

    setUp(() {
      db = createTestDb();
      repo = BillSplitRepository(db);
    });

    tearDown(() => db.close());

    Future<int> seedDinner() => repo.create(
      title: 'Dinner',
      dateKey: '2026-12-30',
      totalMinor: 90000,
      payerAccountId: null,
      note: 'Pizza night',
      members: [
        _member('Alice', 30000, paid: true, paidOn: '2026-12-30'),
        _member('Bob', 30000),
        _member('Cara', 30000),
      ],
    );

    test('create computes member balances and split totals', () async {
      final id = await seedDinner();
      final split = (await repo.byId(id))!;
      expect(split.owedMinor, 60000);
      expect(split.isSettled, isFalse);
      expect(await repo.watchSharedBalance(id).first, 60000);

      final members = await repo.getMembers(id);
      expect(members.map((m) => m.name).toList(), ['Alice', 'Bob', 'Cara']);
      expect(members[0].isPaid, isTrue);
      expect(members[0].netOwedMinor, 0);
      expect(members[0].isSettled, isTrue);
      expect(members[1].netOwedMinor, -30000);
      expect(members[1].isSettled, isFalse);
    });

    test('setMemberSettled toggles balances and split settled state', () async {
      final id = await seedDinner();
      final members = await repo.getMembers(id);

      await repo.setMemberSettled(members[1].id, true);
      var split = (await repo.byId(id))!;
      expect(split.owedMinor, 30000);
      expect(split.isSettled, isFalse);
      var updated = await repo.getMembers(id);
      expect(updated[1].isPaid, isTrue);
      expect(updated[1].netOwedMinor, 0);
      expect(updated[1].paidOn, isNotNull);

      await repo.setMemberSettled(members[1].id, false);
      split = (await repo.byId(id))!;
      expect(split.owedMinor, 60000);
      updated = await repo.getMembers(id);
      expect(updated[1].isPaid, isFalse);
      expect(updated[1].netOwedMinor, -30000);
      expect(updated[1].paidOn, isNull);
    });

    test(
      'settleAll clears every balance and marks the split settled',
      () async {
        final id = await seedDinner();
        await repo.settleAll(id);
        final split = (await repo.byId(id))!;
        expect(split.owedMinor, 0);
        expect(split.isSettled, isTrue);
        expect(await repo.watchSharedBalance(id).first, 0);
        final members = await repo.getMembers(id);
        for (final m in members) {
          expect(m.isPaid, isTrue);
          expect(m.isSettled, isTrue);
          expect(m.netOwedMinor, 0);
          expect(m.paidOn, isNotNull);
        }
      },
    );

    test(
      'update keeps balances in sync and preserves existing member ids',
      () async {
        final id = await seedDinner();
        final before = await repo.getMembers(id);
        final aliceId = before[0].id;
        final bobId = before[1].id;

        await repo.update(
          splitId: id,
          title: 'Dinner',
          dateKey: '2026-12-30',
          totalMinor: 90000,
          payerAccountId: null,
          note: 'Updated note',
          members: [
            BillSplitMemberUpdate(
              id: aliceId,
              name: 'Alice',
              shareMinor: 30000,
              isPaid: true,
              paidOn: '2026-12-30',
            ),
            BillSplitMemberUpdate(
              id: bobId,
              name: 'Bob',
              shareMinor: 30000,
              isPaid: true,
              paidOn: '2026-12-31',
            ),
            const BillSplitMemberUpdate(
              name: 'Cara',
              shareMinor: 30000,
              isPaid: true,
              paidOn: '2026-12-31',
            ),
          ],
        );

        final split = (await repo.byId(id))!;
        expect(split.owedMinor, 0);
        expect(split.isSettled, isTrue);
        final members = await repo.getMembers(id);
        expect(members.length, 3);
        expect(members[0].id, aliceId);
        expect(members[1].id, bobId);
        expect(members[1].netOwedMinor, 0);
        expect(members[2].name, 'Cara');
        expect(members[2].isPaid, isTrue);
      },
    );

    test('updateMemberPaid recalculates balances and paid date', () async {
      final id = await seedDinner();
      final bob = (await repo.getMembers(id))[1];
      await repo.updateMemberPaid(
        memberId: bob.id,
        isPaid: true,
        paidOn: '2026-12-31',
      );
      final split = (await repo.byId(id))!;
      expect(split.owedMinor, 30000);
      final updated = (await repo.getMembers(id))[1];
      expect(updated.netOwedMinor, 0);
      expect(updated.isSettled, isTrue);
      expect(updated.paidOn, '2026-12-31');
    });

    test('settleMember by name settles matching members', () async {
      final id = await seedDinner();
      await repo.settleMember(id, 'Bob');
      final bob = (await repo.getMembers(id))[1];
      expect(bob.isPaid, isTrue);
      expect(bob.netOwedMinor, 0);
      expect((await repo.byId(id))!.owedMinor, 30000);
    });

    test('export/import round-trips and is idempotent', () async {
      final id = await seedDinner();
      final bytes = await repo.exportSharedBytes(
        splitId: id,
        passphrase: _pass,
      );

      final db2 = createTestDb();
      addTearDown(db2.close);
      final repo2 = BillSplitRepository(db2);

      final first = await repo2.importSharedBytes(
        bytes: bytes,
        passphrase: _pass,
      );
      expect(first.ok, isTrue);
      expect(first.added, 1);
      expect(first.merged, 0);
      expect(first.membersAdded, 0);

      final imported = (await repo2.getAll()).single;
      expect(imported.title, 'Dinner');
      expect(imported.dateKey, '2026-12-30');
      expect(imported.totalMinor, 90000);
      expect(imported.note, 'Pizza night');
      expect(imported.owedMinor, 60000);
      expect(imported.isSettled, isFalse);
      final members = await repo2.getMembers(imported.id);
      expect(members.map((m) => m.name).toList(), ['Alice', 'Bob', 'Cara']);
      expect(members[0].isPaid, isTrue);
      expect(members[0].paidOn, '2026-12-30');
      expect(members[1].netOwedMinor, -30000);
      expect(members[2].netOwedMinor, -30000);

      final second = await repo2.importSharedBytes(
        bytes: bytes,
        passphrase: _pass,
      );
      expect(second.ok, isTrue);
      expect(second.added, 0);
      expect(second.merged, 1);
      expect((await repo2.getAll()).length, 1);
      expect((await repo2.getMembers(imported.id)).length, 3);
      expect((await repo2.byId(imported.id))!.owedMinor, 60000);
    });

    test('import merges by date+title without losing local state', () async {
      final sourceDb = createTestDb();
      addTearDown(sourceDb.close);
      final sourceRepo = BillSplitRepository(sourceDb);
      final sourceId = await sourceRepo.create(
        title: 'Dinner',
        dateKey: '2026-12-30',
        totalMinor: 90000,
        payerAccountId: null,
        note: 'Pizza night',
        members: [
          _member('Alice', 30000, paid: true, paidOn: '2026-12-30'),
          _member('Bob', 30000),
          _member('Cara', 30000),
        ],
      );
      final bytes = await sourceRepo.exportSharedBytes(
        splitId: sourceId,
        passphrase: _pass,
      );

      // Local device has the same split/date with Alice already settled and
      // an extra local member Dana who is still pending.
      final localId = await repo.create(
        title: '  dinner ',
        dateKey: '2026-12-30',
        totalMinor: 90000,
        payerAccountId: null,
        note: null,
        members: [
          _member('Alice', 30000, paid: true, paidOn: '2026-12-29'),
          _member('Dana', 30000),
          _member('Cara', 30000, paid: true, paidOn: '2026-12-30'),
        ],
      );

      final res = await repo.importSharedBytes(bytes: bytes, passphrase: _pass);
      expect(res.ok, isTrue);
      expect(res.added, 0);
      expect(res.merged, 1);
      expect(res.membersAdded, 1); // Bob is new locally

      final splits = await repo.getAll();
      expect(splits.length, 1);
      final members = await repo.getMembers(localId);
      expect(
        members.map((m) => m.name).toList(),
        containsAll(['Alice', 'Dana', 'Cara', 'Bob']),
      );
      final alice = members.firstWhere((m) => m.name == 'Alice');
      expect(alice.isPaid, isTrue);
      expect(alice.paidOn, '2026-12-29');
      final bob = members.firstWhere((m) => m.name == 'Bob');
      expect(bob.isPaid, isFalse);
      expect(bob.netOwedMinor, -30000);
      final dana = members.firstWhere((m) => m.name == 'Dana');
      expect(dana.isPaid, isFalse);
      expect((await repo.byId(localId))!.owedMinor, 60000);
    });

    test('same title on a different date is a separate split', () async {
      final sourceDb = createTestDb();
      addTearDown(sourceDb.close);
      final sourceRepo = BillSplitRepository(sourceDb);
      final sourceId = await sourceRepo.create(
        title: 'Dinner',
        dateKey: '2026-12-30',
        totalMinor: 90000,
        payerAccountId: null,
        note: null,
        members: [_member('Alice', 90000)],
      );
      final bytes = await sourceRepo.exportSharedBytes(
        splitId: sourceId,
        passphrase: _pass,
      );
      final localId = await repo.create(
        title: 'Dinner',
        dateKey: '2026-12-31',
        totalMinor: 50000,
        payerAccountId: null,
        note: null,
        members: [_member('Alice', 50000)],
      );
      final res = await repo.importSharedBytes(bytes: bytes, passphrase: _pass);
      expect(res.ok, isTrue);
      expect(res.added, 1);
      expect(res.merged, 0);
      final all = await repo.getAll();
      expect(all.length, 2);
      expect(all.map((s) => s.dateKey).toSet(), {'2026-12-30', '2026-12-31'});
      expect((await repo.byId(localId))!.totalMinor, 50000);
    });

    test(
      'wrong passphrase or damaged payload leaves the database untouched',
      () async {
        final id = await seedDinner();
        final bytes = await repo.exportSharedBytes(
          splitId: id,
          passphrase: _pass,
        );

        final wrong = await repo.importSharedBytes(
          bytes: bytes,
          passphrase: 'definitely wrong',
        );
        expect(wrong.ok, isFalse);
        expect(wrong.message, ShareFileCodec.wrongPassphraseMessage);
        expect((await repo.getAll()).length, 1);

        // A structurally valid encrypted file with an invalid payload.
        final bad = await ShareFileCodec.encrypt({
          'format': ShareFileCodec.payloadFormat,
          'version': ShareFileCodec.payloadVersion,
          'splits': [
            {
              'title': 'Broken',
              'dateKey': '2026-12-30',
              'totalMinor': 1000,
              'members': [
                {'name': 'A', 'shareMinor': 2000, 'isPaid': false},
              ],
            },
          ],
        }, _pass);
        final badResult = await repo.importSharedBytes(
          bytes: bad,
          passphrase: _pass,
        );
        expect(badResult.ok, isFalse);
        expect((await repo.getAll()).length, 1);
      },
    );

    test('exporting a missing split throws a clean error', () async {
      await expectLater(
        repo.exportSharedBytes(splitId: 999, passphrase: _pass),
        throwsA(isA<ShareFileException>()),
      );
    });
  });

  group('Shared-expense settle-up screen', () {
    testWidgets('opens details and settles a member from the checkbox', (
      tester,
    ) async {
      final db = createTestDb();
      final repo = BillSplitRepository(db);
      final id = await repo.create(
        title: 'Dinner',
        dateKey: '2026-12-30',
        totalMinor: 90000,
        payerAccountId: null,
        note: 'Pizza night',
        members: [
          _member('Alice', 30000, paid: true, paidOn: '2026-12-30'),
          _member('Bob', 30000),
          _member('Cara', 30000),
        ],
      );

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dbProvider.overrideWithValue(db),
            prefsProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(home: BillSplitScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dinner'), findsOneWidget);
      expect(find.text('All settled'), findsNothing);
      expect(find.textContaining('Net owed'), findsOneWidget);

      await tester.tap(find.text('Dinner'));
      await tester.pumpAndSettle();

      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('Bob'), findsOneWidget);
      expect(find.text('Cara'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(3));

      // Bob's row is the only unsettled one; tapping the tile toggles him.
      await tester.tap(find.text('Bob'));
      await tester.pumpAndSettle();

      var split = (await repo.byId(id))!;
      expect(split.owedMinor, 30000);
      var bob = (await repo.getMembers(id)).firstWhere((m) => m.name == 'Bob');
      expect(bob.isPaid, isTrue);
      expect(bob.netOwedMinor, 0);

      // Settle all clears Cara too.
      await tester.tap(find.text('Settle all'));
      await tester.pumpAndSettle();
      split = (await repo.byId(id))!;
      expect(split.owedMinor, 0);
      expect(split.isSettled, isTrue);
      expect(find.text('All settled'), findsWidgets);
      // Let the confirmation snack bar timer elapse and unmount the tree so
      // Drift's stream-close micro-timers are flushed before teardown.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      await db.close();
    });
  });
}
