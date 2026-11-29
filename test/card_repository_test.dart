import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/repositories.dart';
import 'package:arabinda_money/domain/models/card_math.dart';
import 'package:arabinda_money/domain/models/enums.dart';

import 'db_helper.dart';

/// Phase 6: credit-card repository — owed arithmetic, statement
/// materialization, payment settlement (oldest-bill-first, spill-safe,
/// idempotent) and the card lifecycle.
void main() {
  late AppDatabase db;
  late CardRepository repo;

  setUp(() async {
    db = createTestDb();
    await seedBasic(db);
    repo = CardRepository(db);
  });

  tearDown(() => db.close());

  /// ₹1.5 L limit on the Cash account, statement on the 5th, due on the
  /// 25th, created far enough back that history cycles exist.
  Future<int> seedCard({int statementDay = 5, int dueDay = 25}) =>
      repo.createCard(
        nickname: 'HDFC Millennia',
        bank: 'HDFC Bank',
        last4: '4821',
        limitMinor: 15000000,
        statementDay: statementDay,
        dueDay: dueDay,
        accountId: 1,
        createdAt: DateTime.now().subtract(const Duration(days: 400)),
      );

  /// The two most recent closed statement dates for a statement day.
  (DateTime, DateTime) recentStatements(int statementDay) {
    final now = AppDate.civil(DateTime.now());
    final last = CardMath.lastStatementDate(now, statementDay);
    final prev = CardMath.previousStatementDate(last, statementDay);
    return (prev, last);
  }

  test('createCard clamps statement and due days to 1–28', () async {
    final id = await repo.createCard(
      nickname: 'X',
      bank: 'Y',
      last4: '1234',
      limitMinor: 10000000,
      statementDay: 31,
      dueDay: 0,
      accountId: 1,
    );
    final card = (await repo.cardById(id))!;
    expect(card.statementDay, 28);
    expect(card.dueDay, 1);
  });

  test('owed = expenses − income − transfers in + transfers out', () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    await addTx(db, kind: TxKind.expense, amountMinor: 500000, accountId: 1);
    await addTx(db, kind: TxKind.income, amountMinor: 100000, accountId: 1);
    await addTx(db,
        kind: TxKind.transfer,
        amountMinor: 200000,
        accountId: 2,
        toAccountId: 1);
    await addTx(db,
        kind: TxKind.transfer,
        amountMinor: 50000,
        accountId: 1,
        toAccountId: 2);

    expect(await repo.owedOnce(card.accountId), 250000); // ₹2,500
  });

  test('refreshStatements materializes closed cycles with activity', () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (prev, last) = recentStatements(5);

    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 386900,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 230000,
        accountId: 1,
        dateKey: AppDate.dateKey(prev));

    await repo.refreshStatements(card);
    final rows = await repo.statementsOnce(id);
    expect(rows, hasLength(2));

    final byStart = {for (final r in rows) r.cycleStart: r};
    final expectedLast =
        CardMath.cycleForStatement(last, 5, 25);
    final stmt = byStart[AppDate.dateKey(expectedLast.cycleStart)]!;
    expect(stmt.totalDueMinor, 386900);
    expect(stmt.minDueMinor, CardMath.minDueMinor(386900)); // ₹200 floor
    expect(stmt.isPaid, isFalse);
    expect(stmt.dueDate, AppDate.dateKey(expectedLast.dueDate));
    expect(stmt.cycleEnd, AppDate.dateKey(expectedLast.statementDate));
    expect(stmt.statementDate, AppDate.dateKey(expectedLast.statementDate));
  });

  test('zero-activity cycles are skipped', () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (prev, _) = recentStatements(5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 100000,
        accountId: 1,
        dateKey: AppDate.dateKey(prev));

    await repo.refreshStatements(card);
    expect(await repo.statementsOnce(id), hasLength(1));
  });

  test('refreshStatements is idempotent — nothing changes on re-run',
      () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (prev, last) = recentStatements(5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 300000,
        accountId: 1,
        dateKey: AppDate.dateKey(prev));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 500000,
        accountId: 1,
        dateKey: AppDate.dateKey(last));

    await repo.refreshStatements(card);
    final before = await repo.statementsOnce(id);
    await repo.refreshStatements(card);
    await repo.refreshStatements(card);
    final after = await repo.statementsOnce(id);

    expect(after, hasLength(before.length));
    for (var i = 0; i < after.length; i++) {
      expect(after[i].id, before[i].id); // no rows rewritten with new ids
      expect(after[i].totalDueMinor, before[i].totalDueMinor);
      expect(after[i].isPaid, before[i].isPaid);
      expect(after[i].paidAmountMinor, before[i].paidAmountMinor);
    }
  });

  test('payments settle oldest bill first and spill across bills', () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (prev, last) = recentStatements(5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 300000,
        accountId: 1,
        dateKey: AppDate.dateKey(prev));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 500000,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    // One ₹4,000 payment after the newest statement: ₹3,000 clears the old
    // bill, ₹1,000 carries into the newer one.
    await addTx(db,
        kind: TxKind.transfer,
        amountMinor: 400000,
        accountId: 2,
        toAccountId: 1,
        dateKey: AppDate.dateKey(
            AppDate.parseKey(AppDate.dateKey(last))
                .add(const Duration(days: 3))));

    await repo.refreshStatements(card);
    final rows = await repo.statementsOnce(id);
    expect(rows[0].isPaid, isTrue);
    expect(rows[0].paidAmountMinor, 300000);
    expect(rows[1].isPaid, isFalse);
    expect(rows[1].paidAmountMinor, 100000);

    // A second payment clears the remainder — from-scratch re-derivation
    // must not double-count the first payment.
    await addTx(db,
        kind: TxKind.transfer,
        amountMinor: 400000,
        accountId: 2,
        toAccountId: 1,
        dateKey: AppDate.dateKey(
            AppDate.parseKey(AppDate.dateKey(last))
                .add(const Duration(days: 4))));
    await repo.refreshStatements(card);
    await repo.refreshStatements(card); // idempotent re-run
    final rows2 = await repo.statementsOnce(id);
    expect(rows2[0].isPaid, isTrue);
    expect(rows2[0].paidAmountMinor, 300000);
    expect(rows2[1].isPaid, isTrue);
    expect(rows2[1].paidAmountMinor, 500000);
  });

  test('a payment before the oldest statement never settles a bill',
      () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (prev, last) = recentStatements(5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 300000,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    // Dated before the statement closed — reduces owed, settles nothing.
    await addTx(db,
        kind: TxKind.transfer,
        amountMinor: 300000,
        accountId: 2,
        toAccountId: 1,
        dateKey: AppDate.dateKey(prev.add(const Duration(days: -2))));

    await repo.refreshStatements(card);
    final rows = await repo.statementsOnce(id);
    expect(rows.single.isPaid, isFalse);
    expect(rows.single.paidAmountMinor, 0);
  });

  test('payBill records a transfer and settles the open bill', () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (_, last) = recentStatements(5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 386900,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    await repo.refreshStatements(card);

    await repo.payBill(card, 386900, 2); // paid from HDFC account
    final rows = await repo.statementsOnce(id);
    expect(rows.single.isPaid, isTrue);
    expect(rows.single.paidOn, AppDate.dateKey(AppDate.civil(DateTime.now())));

    final payments = await (db.select(db.transactions)
          ..where((t) => t.kind.equalsValue(TxKind.transfer)))
        .get();
    expect(payments, hasLength(1));
    expect(payments.single.toAccountId, card.accountId);
    expect(payments.single.cardId, id);
    expect(payments.single.note, 'HDFC Bank bill payment');
  });

  test('backdated spends re-total an unpaid statement', () async {
    // Pin the statement window so the bill's due date is always still ahead:
    // a statement whose due date has passed is intentionally frozen, which
    // would make this test depend on the day it runs.
    final statementDay = DateTime.now().day.clamp(1, 28);
    final id = await seedCard(statementDay: statementDay, dueDay: 28);
    final card = (await repo.cardById(id))!;
    final (_, last) = recentStatements(statementDay);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 300000,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    await repo.refreshStatements(card);

    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 86900,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    await repo.refreshStatements(card);

    final rows = await repo.statementsOnce(id);
    expect(rows.single.totalDueMinor, 386900);
    expect(rows.single.minDueMinor, 20000); // ₹200 floor
  });

  test('summaryOnce reports owed, open cycle spend and the open bill',
      () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (_, last) = recentStatements(5);

    // Closed cycle: ₹3,869 — becomes the open bill.
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 386900,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    // Open cycle (starts the day after the statement): ₹2,379.
    final openStart = last.add(const Duration(days: 1));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 129900,
        accountId: 1,
        dateKey: AppDate.dateKey(openStart));
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 108000,
        accountId: 1,
        dateKey: AppDate.dateKey(openStart));

    await repo.refreshStatements(card);
    final summary = await repo.summaryOnce(card);
    expect(summary.owedMinor, 624800);
    expect(summary.currentCycleSpendMinor, 237900);
    expect(summary.cycleStartKey, AppDate.dateKey(openStart));
    expect(summary.nextStatementKey,
        AppDate.dateKey(CardMath.nextStatementDate(
            AppDate.civil(DateTime.now()), 5)));
    expect(summary.openBill, isNotNull);
    expect(summary.openBill!.totalDueMinor, 386900);
    expect(summary.lastStatement, isNotNull);
  });

  test('deleteCard + restoreCard round-trips with fresh ids', () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (_, last) = recentStatements(5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 300000,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    await repo.refreshStatements(card);
    final statements = await repo.statementsOnce(id);
    expect(statements, isNotEmpty);

    await repo.deleteCard(id);
    expect(await repo.cardById(id), isNull);
    expect(await repo.statementsOnce(id), isEmpty);

    await repo.restoreCard(card, statements);
    final cards = await repo.cardsOnce();
    expect(cards, hasLength(1));
    final restored = cards.single;
    expect(restored.id, isNot(id));
    expect(restored.nickname, 'HDFC Millennia');
    final restoredStmts = await repo.statementsOnce(restored.id);
    expect(restoredStmts, hasLength(statements.length));
    expect(restoredStmts.first.cycleStart, statements.first.cycleStart);
  });

  test('updateCard regenerates statements under the new cycle scheme',
      () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (_, last) = recentStatements(5);
    await addTx(db,
        kind: TxKind.expense,
        amountMinor: 300000,
        accountId: 1,
        dateKey: AppDate.dateKey(last));
    await repo.refreshStatements(card);
    expect(await repo.statementsOnce(id), hasLength(1));

    await repo.updateCard(
      card,
      nickname: card.nickname,
      bank: card.bank,
      last4: card.last4,
      limitMinor: card.limitMinor,
      statementDay: 20,
      dueDay: 5,
      accountId: card.accountId,
    );

    final rows = await repo.statementsOnce(id);
    for (final r in rows) {
      // Day-20 statements: cycle starts on the 21st, statement on the 20th.
      expect(AppDate.parseKey(r.cycleStart).day, 21);
      expect(AppDate.parseKey(r.statementDate).day, 20);
    }
    final updated = (await repo.cardById(id))!;
    expect(updated.statementDay, 20);
    expect(updated.dueDay, 5);
  });

  test('txnsInWindowOnce joins categories, newest first', () async {
    final id = await seedCard();
    final card = (await repo.cardById(id))!;
    final (_, last) = recentStatements(5);
    final food = await idOfCategory(db, 'Food');
    final openStart = last.add(const Duration(days: 1));

    final older = await addTx(db,
        kind: TxKind.expense,
        amountMinor: 100000,
        accountId: 1,
        dateKey: AppDate.dateKey(openStart),
        at: openStart.add(const Duration(hours: 9)));
    final newer = await addTx(db,
        kind: TxKind.expense,
        amountMinor: 200000,
        accountId: 1,
        categoryId: food,
        dateKey: AppDate.dateKey(openStart),
        at: openStart.add(const Duration(hours: 18)));

    final rows = await repo.txnsInWindowOnce(card.accountId,
        AppDate.dateKey(openStart), AppDate.dateKey(last.add(const Duration(days: 31))));
    expect(rows, hasLength(2));
    expect(rows.first.$1.id, newer); // newest first
    expect(rows.first.$2?.name, 'Food'); // joined category
    expect(rows.last.$1.id, older);
    expect(rows.last.$2, isNull); // uncategorised
  });

  test('cardsOnce lists newest first and hides archived cards', () async {
    final a = await seedCard();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final b = await seedCard();
    await (db.update(db.creditCards)..where((c) => c.id.equals(b)))
        .write(CreditCardsCompanion(isArchived: const Value(true)));

    final cards = await repo.cardsOnce();
    expect(cards.map((c) => c.id), [a]);
    expect((await repo.cardById(b))!.isArchived, isTrue);
  });
}
