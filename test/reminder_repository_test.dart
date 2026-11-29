import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/data/repositories/repositories.dart';
import 'package:arabinda_money/domain/models/enums.dart';

import 'db_helper.dart';

void main() {
  late ReminderRepository repo;

  setUp(() async {
    final db = createTestDb();
    repo = ReminderRepository(db);
  });

  test('create + ordered reads', () async {
    await repo.create(
      title: 'Rent',
      kind: ReminderKind.rent,
      dueDate: DateTime(2026, 12, 1),
      amountMinor: 2500000,
      leads: const [3, 0],
      repeat: RepeatKind.monthly,
    );
    await repo.create(
      title: 'Insurance',
      kind: ReminderKind.insurance,
      dueDate: DateTime(2026, 11, 25),
      amountMinor: 800000,
      dueTime: '10:30',
    );

    final rows = await repo.allOnce();
    expect(rows.map((r) => r.title), ['Insurance', 'Rent']);
    expect(rows.first.leads, '1,0');
    expect(rows.first.dueTime, '10:30');
    expect(rows.last.leads, '3,0');
    expect(rows.last.repeat, RepeatKind.monthly);
    expect(rows.last.anchorDay, 1);
    expect(rows.last.isActive, isTrue);
    expect(rows.last.isDone, isFalse);
  });

  test('maxFires/defaults and privacy are repository-level constants', () async {
    final id = await repo.create(
      title: 'Internet',
      kind: ReminderKind.bill,
      dueDate: DateTime(2026, 11, 21),
    );
    final r = (await repo.byId(id))!;
    expect(r.amountMinor, 0);
    expect(r.leads, '1,0');
    expect(r.repeat, RepeatKind.once);
    expect(r.dueTime, '09:00');
    expect(r.isDemo, isFalse);
  });

  test('marking a once reminder done and reopening it', () async {
    final id = await repo.create(
      title: 'Passport fee',
      kind: ReminderKind.custom,
      dueDate: DateTime(2026, 11, 20),
    );
    await repo.markHandled(id, at: DateTime(2026, 11, 20));
    var r = (await repo.byId(id))!;
    expect(r.isDone, isTrue);
    expect(r.dueDate, '2026-11-20'); // once rows never move

    await repo.reopen(id);
    r = (await repo.byId(id))!;
    expect(r.isDone, isFalse);
  });

  test('monthly markHandled advances and keeps the anchor day', () async {
    final id = await repo.create(
      title: 'HDFC card bill',
      kind: ReminderKind.cardDue,
      dueDate: DateTime(2026, 1, 31),
      repeat: RepeatKind.monthly,
    );

    await repo.markHandled(id, at: DateTime(2026, 1, 31));
    var r = (await repo.byId(id))!;
    expect(r.dueDate, '2026-02-28');
    expect(r.anchorDay, 31);
    expect(r.isDone, isFalse);

    await repo.markHandled(id, at: DateTime(2026, 2, 28));
    r = (await repo.byId(id))!;
    expect(r.dueDate, '2026-03-31');
  });

  test('paying a stale reminder jumps to the next future cycle', () async {
    final id = await repo.create(
      title: 'Rent',
      kind: ReminderKind.rent,
      dueDate: DateTime(2026, 9, 21),
      repeat: RepeatKind.monthly,
    );
    await repo.markHandled(id, at: DateTime(2026, 11, 19));
    expect((await repo.byId(id))!.dueDate, '2026-11-21');
  });

  test('snooze sets a timestamp and clearSnooze removes it', () async {
    final id = await repo.create(
      title: 'SIP',
      kind: ReminderKind.sip,
      dueDate: DateTime(2026, 11, 25),
    );
    final before = DateTime.now();
    final until = await repo.snooze(id, const Duration(hours: 1));
    expect(until, isNotNull);
    expect(until!.isAfter(before), isTrue);

    var r = (await repo.byId(id))!;
    expect(r.snoozeUntil, isNotNull);
    expect(r.snoozeUntil, until.millisecondsSinceEpoch);

    await repo.clearSnooze(id);
    r = (await repo.byId(id))!;
    expect(r.snoozeUntil, isNull);
  });

  test('delete + restore preserves the same id and all fields', () async {
    final id = await repo.create(
      title: 'LIC premium',
      kind: ReminderKind.insurance,
      dueDate: DateTime(2026, 12, 5),
      amountMinor: 1525000,
      dueTime: '08:15',
      leads: const [7, 1, 0],
      repeat: RepeatKind.monthly,
    );
    final snapshot = (await repo.byId(id))!;
    await repo.delete(id);
    expect(await repo.byId(id), isNull);

    await repo.restore(snapshot);
    final restored = (await repo.byId(id))!;
    expect(restored.id, id);
    expect(restored.title, 'LIC premium');
    expect(restored.amountMinor, 1525000);
    expect(restored.dueTime, '08:15');
    expect(restored.leads, '7,1,0');
    expect(restored.repeat, RepeatKind.monthly);
    expect(restored.anchorDay, 5);
  });

  test('updateFields edits everything and re-anchors the day', () async {
    final id = await repo.create(
      title: 'Gym',
      kind: ReminderKind.subscription,
      dueDate: DateTime(2026, 11, 1),
    );
    await repo.updateFields(
      id: id,
      title: 'Gym membership',
      kind: ReminderKind.subscription,
      dueDate: DateTime(2026, 12, 15),
      amountMinor: 199900,
      dueTime: '07:30',
      leads: const [7, 3, 1, 0],
      repeat: RepeatKind.monthly,
      isActive: true,
      linkType: 'card',
      linkId: 5,
    );
    final r = (await repo.byId(id))!;
    expect(r.title, 'Gym membership');
    expect(r.dueDate, '2026-12-15');
    expect(r.anchorDay, 15);
    expect(r.amountMinor, 199900);
    expect(r.dueTime, '07:30');
    expect(r.leads, '7,3,1,0');
    expect(r.repeat, RepeatKind.monthly);
    expect(r.linkType, 'card');
    expect(r.linkId, 5);
  });

  test('deleteDemoRows only removes demo rows', () async {
    final real = await repo.create(
      title: 'Real rent',
      kind: ReminderKind.rent,
      dueDate: DateTime(2026, 12, 1),
    );
    final demo = await repo.create(
      title: 'Demo rent',
      kind: ReminderKind.rent,
      dueDate: DateTime(2026, 12, 1),
      isDemo: true,
    );
    await repo.deleteDemoRows();
    expect((await repo.byId(real))!.title, 'Real rent');
    expect(await repo.byId(demo), isNull);
  });
}
