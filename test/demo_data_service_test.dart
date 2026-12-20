import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/repositories/demo_data_service.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/data/repositories/seed_service.dart';
import 'package:dhan_diary/domain/models/enums.dart';

import 'db_helper.dart';

void main() {
  late AppDatabase db;
  late DemoDataService svc;

  setUp(() async {
    db = createTestDb();
    await SeedService(db).seedDefaults();
    svc = DemoDataService(db);
  });

  tearDown(() => db.close());

  Future<int> demoCount() async => (await (db.select(
    db.transactions,
  )..where((t) => t.isDemo.equals(true))).get()).length;

  Future<String> prefValue() async =>
      (await (db.select(db.prefs)
                ..where((p) => p.key.equals(DemoDataService.prefKey)))
              .getSingleOrNull())
          ?.value ??
      '';

  Future<int> demoBudgetCount() async => (await (db.select(
    db.budgets,
  )..where((b) => b.isDemo.equals(true))).get()).length;

  Future<List<Loan>> demoLoans() async => (await (db.select(
    db.loans,
  )..where((l) => l.isDemo.equals(true))).get()).toList();

  test(
    'load seeds two demo cards with statement history and payments',
    () async {
      await svc.load();

      final cards = await (db.select(
        db.creditCards,
      )..where((c) => c.isDemo.equals(true))).get();
      expect(cards, hasLength(2));
      final byName = {for (final c in cards) c.nickname: c};
      expect(byName['HDFC Millennia'], isNotNull);
      final axis = byName['Axis Ace']!;
      expect(axis.statementDay, 20);
      expect(byName['HDFC Millennia']!.dueDay, 25);

      // The Axis card rides its own demo account (removable with the toggle).
      final axisAcc = await (db.select(
        db.accounts,
      )..where((a) => a.name.equals('Axis Card'))).getSingle();
      expect(axisAcc.isDemo, isTrue);
      expect(axisAcc.type, AccountType.card);

      // Both cards carry materialized statement history from the ledger.
      for (final c in cards) {
        final stmts =
            await (db.select(db.cardStatements)
                  ..where((s) => s.cardId.equals(c.id))
                  ..orderBy([(s) => OrderingTerm.asc(s.cycleStart)]))
                .get();
        expect(stmts, isNotEmpty);
        for (final s in stmts) {
          expect(s.totalDueMinor, greaterThan(0));
          expect(s.minDueMinor, greaterThan(0));
        }
      }

      // Bill payments exist as transfers into the card accounts.
      final payments = await (db.select(
        db.transactions,
      )..where((t) => t.isDemo.equals(true) & t.cardId.isNotNull())).get();
      final notes = payments.map((t) => t.note).toSet();
      expect(
        notes,
        containsAll(['HDFC Millennia bill payment', 'Axis Ace bill payment']),
      );
      for (final p in payments.where((t) => t.kind == TxKind.transfer)) {
        expect(p.toAccountId, isNotNull);
      }

      // Reloading never duplicates cards or statements.
      await svc.load();
      expect(
        await (db.select(
          db.creditCards,
        )..where((c) => c.isDemo.equals(true))).get(),
        hasLength(2),
      );

      // Removing the toggle also clears cards, statements and the demo
      // account — but keeps the seeded default 'Credit Card'.
      await svc.remove();
      expect(
        await (db.select(
          db.creditCards,
        )..where((c) => c.isDemo.equals(true))).get(),
        isEmpty,
      );
      expect(
        await (db.select(
          db.cardStatements,
        )..where((s) => s.isDemo.equals(true))).get(),
        isEmpty,
      );
      expect(
        await (db.select(
          db.accounts,
        )..where((a) => a.isDemo.equals(true))).get(),
        isEmpty,
      );
      expect(
        await (db.select(
          db.accounts,
        )..where((a) => a.name.equals('Credit Card'))).get(),
        hasLength(1),
      );
    },
  );

  test('load seeds two demo loans with schedules and past-paid EMIs', () async {
    await svc.load();

    final loans = await demoLoans();
    expect(loans, hasLength(2));
    final byName = {for (final l in loans) l.name: l};
    expect(byName['HDFC Personal Loan'], isNotNull);
    expect(byName['SBI Car Loan'], isNotNull);

    for (final loan in loans) {
      expect(loan.emiMinor, greaterThan(0));
      final rows =
          await (db.select(db.loanInstallments)
                ..where((i) => i.loanId.equals(loan.id))
                ..orderBy([(i) => OrderingTerm.asc(i.seq)]))
              .get();
      expect(rows.length, loan.tenureMonths); // full schedule written
      final paid = [
        for (final r in rows)
          if (r.status == InstallmentStatus.paid) r,
      ];
      // Some history and at least 4 upcoming EMIs to play with.
      expect(paid.length, greaterThan(0));
      expect(rows.length - paid.length, greaterThanOrEqualTo(4));
      for (final p in paid) {
        // ISO keys compare lexically against today's key.
        expect(
          p.paidOn!.compareTo(AppDate.dateKey(DateTime.now())),
          lessThanOrEqualTo(0),
        );
      }
      // No demo expense transactions were created for the silent payments.
      final emiTxs = await (db.select(
        db.transactions,
      )..where((t) => t.loanId.equals(loan.id))).get();
      expect(emiTxs, isEmpty);
    }

    // Idempotent reload never duplicates loans.
    await svc.load();
    expect(await demoLoans(), hasLength(2));

    await svc.remove();
    expect(await demoLoans(), isEmpty);
    expect(
      await (db.select(
        db.loanInstallments,
      )..where((i) => i.isDemo.equals(true))).get(),
      isEmpty,
    );
  });

  test('load inserts a large isDemo dataset and marks the pref', () async {
    await svc.load();

    final rows = await (db.select(
      db.transactions,
    )..where((t) => t.isDemo.equals(true))).get();
    expect(rows.length, greaterThan(40));
    for (final r in rows) {
      expect(r.currency, 'INR');
      expect(r.source, DataSource.manual);
      expect(r.isDemo, isTrue);
    }
    expect(await prefValue(), '1');
    expect(await svc.isActive(), isTrue);
  });

  test('load is idempotent — reloading never duplicates', () async {
    await svc.load();
    final first = await demoCount();
    expect(first, greaterThan(40));
    await svc.load();
    expect(await demoCount(), first);
  });

  test('remove clears demo rows and the pref, keeps real data', () async {
    await svc.load();
    final realId = await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 999,
      accountId: 1,
    );

    await svc.remove();

    expect(await demoCount(), 0);
    expect(await demoBudgetCount(), 0);
    expect(await prefValue(), '0');
    expect(await svc.isActive(), isFalse);
    final real = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(realId))).getSingle();
    expect(real.isDemo, isFalse);
  });

  test(
    'load seeds an overall budget + category envelopes, remove clears them',
    () async {
      await svc.load();

      final budgets = await (db.select(
        db.budgets,
      )..where((b) => b.isDemo.equals(true))).get();
      // 1 overall + up to 5 envelopes (category names must exist to count).
      expect(budgets.length, inInclusiveRange(2, 6));
      expect(budgets.where((b) => b.categoryId == null), hasLength(1));
      for (final b in budgets) {
        expect(b.amountMinor, greaterThan(0));
        expect(b.isActive, isTrue);
      }

      // Idempotent reload never duplicates budgets either.
      await svc.load();
      expect(await demoBudgetCount(), budgets.length);

      await svc.remove();
      expect(await demoBudgetCount(), 0);
    },
  );

  test(
    'demo budgets never duplicate a real overall budget or real envelope',
    () async {
      final repo = BudgetRepository(db);
      await repo.upsert(
        categoryId: null,
        amountMinor: 2500000,
        rollover: false,
      );
      final food = await idOfCategory(db, 'Food & Dining');
      await repo.upsert(categoryId: food, amountMinor: 500000, rollover: false);

      await svc.load();

      // The user's overall budget stays the only active overall budget.
      final overalls = await (db.select(
        db.budgets,
      )..where((b) => b.isActive.equals(true) & b.categoryId.isNull())).get();
      expect(overalls, hasLength(1));
      expect(overalls.single.isDemo, isFalse);
      expect(overalls.single.amountMinor, 2500000);

      // The real Food envelope likewise stays alone; other demo envelopes
      // are still seeded.
      final foodBudgets =
          await (db.select(db.budgets)..where(
                (b) => b.isActive.equals(true) & b.categoryId.equals(food),
              ))
              .get();
      expect(foodBudgets, hasLength(1));
      expect(foodBudgets.single.isDemo, isFalse);
      expect(foodBudgets.single.amountMinor, 500000);

      final demoBudgets = await (db.select(
        db.budgets,
      )..where((b) => b.isDemo.equals(true))).get();
      expect(demoBudgets, isNotEmpty);
      expect(demoBudgets.any((b) => b.categoryId == null), isFalse);
      expect(demoBudgets.any((b) => b.categoryId == food), isFalse);

      // Turning demo off removes only the demo budgets; the real ones remain.
      await svc.remove();
      final remaining = await (db.select(
        db.budgets,
      )..where((b) => b.isActive.equals(true))).get();
      expect(remaining, hasLength(2));
      expect(remaining.every((b) => !b.isDemo), isTrue);
    },
  );

  test(
    'load seeds demo reminders; reload is idempotent, remove clears them',
    () async {
      await svc.load();

      Future<List<Reminder>> demoReminders() =>
          (db.select(db.reminders)..where((r) => r.isDemo.equals(true))).get();

      final rows = await demoReminders();
      expect(rows, hasLength(5));
      expect(
        rows.map((r) => r.title),
        containsAll([
          'LIC premium',
          'HDFC Millennia bill',
          'Electricity bill',
          'House rent',
          'Nifty 50 SIP',
        ]),
      );
      for (final r in rows) {
        expect(r.amountMinor, greaterThan(0));
        expect(r.isActive, isTrue);
        expect(r.anchorDay, inInclusiveRange(1, 31));
        expect(r.leads, isNotEmpty);
      }

      await svc.load();
      expect(await demoReminders(), hasLength(5));

      await svc.remove();
      expect(await demoReminders(), isEmpty);
    },
  );

  test('remove detaches real history and statements from demo cards', () async {
    await svc.load();
    final demoCard = (await (db.select(
      db.creditCards,
    )..where((c) => c.isDemo.equals(true))).get()).first;
    final cash = await idOfAccount(db, 'Cash');

    // Simulates a real payment recorded against a sample card during a demo,
    // plus a legacy statement row that predates the demo flag.
    final txId = await addTx(
      db,
      kind: TxKind.transfer,
      amountMinor: 100000,
      accountId: cash,
      cardId: demoCard.id,
      note: 'Real payment',
    );
    await db
        .into(db.cardStatements)
        .insert(
          CardStatementsCompanion.insert(
            cardId: demoCard.id,
            cycleStart: '2026-10-01',
            cycleEnd: '2026-10-31',
            statementDate: '2026-10-31',
            dueDate: '2026-11-20',
            totalDueMinor: const Value(500000),
            minDueMinor: const Value(25000),
          ),
        );

    await svc.remove();

    expect(
      await (db.select(
        db.creditCards,
      )..where((c) => c.id.equals(demoCard.id))).getSingleOrNull(),
      isNull,
    );
    expect(
      await (db.select(
        db.cardStatements,
      )..where((s) => s.cardId.equals(demoCard.id))).get(),
      isEmpty,
    );
    final tx = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(txId))).getSingle();
    expect(tx.note, 'Real payment');
    expect(tx.cardId, isNull);
  });

  test(
    'rows are stamped in the past; window anchors land on the window',
    () async {
      await svc.load();

      final now = DateTime.now();
      final rows = await (db.select(
        db.transactions,
      )..where((t) => t.isDemo.equals(true))).get();
      for (final r in rows) {
        expect(r.occurredAt, lessThanOrEqualTo(now.millisecondsSinceEpoch + 1));
      }

      // No profile row → incomeDay defaults to 1 → calendar month window.
      final window = MonthWindow.fromCustomStart(1, now);
      final today = AppDate.civil(now);

      // Entries anchored near the window start are clamped to today when the
      // window is only just underway.
      String clampKey(DateTime planned) => AppDate.dateKey(
        AppDate.civil(planned).isAfter(today) ? today : AppDate.civil(planned),
      );

      final salary = rows.singleWhere((r) => r.note == 'Monthly salary');
      expect(salary.kind, TxKind.income);
      expect(salary.dateKey, window.startKey);

      final rent = rows.singleWhere((r) => r.note == 'House rent');
      expect(rent.dateKey, clampKey(window.start.add(const Duration(days: 2))));

      final sip = rows.singleWhere((r) => r.note == 'Monthly SIP');
      expect(sip.dateKey, clampKey(window.start.add(const Duration(days: 3))));

      final transfers = rows.where((r) => r.kind == TxKind.transfer).toList();
      // Cash↔Wallet/ATM moves plus two card bill payments (HDFC + Axis).
      expect(transfers, hasLength(4));
      for (final t in transfers) {
        expect(t.toAccountId, isNotNull);
        expect(t.categoryId, isNull);
      }
    },
  );

  test(
    'load seeds demo gold; reload is idempotent, remove clears it',
    () async {
      await svc.load();

      Future<List<GoldHolding>> demoGold() => (db.select(
        db.goldHoldings,
      )..where((g) => g.isDemo.equals(true))).get();

      final rows = await demoGold();
      expect(rows, hasLength(3));
      expect(rows.where((g) => g.isSold), hasLength(1));
      expect(rows.where((g) => !g.isSold), hasLength(2));
      expect(rows.map((g) => g.purity).toSet(), {
        GoldPurity.k18,
        GoldPurity.k22,
        GoldPurity.k24,
      });

      // Every row points at a real account (no hardcoded ids).
      final accountIds = {
        for (final a in await db.select(db.accounts).get()) a.id,
      };
      for (final g in rows) {
        expect(accountIds, contains(g.accountId));
        expect(g.grams, greaterThan(0));
        expect(g.purchasePricePerGramMinor, greaterThan(0));
      }

      await svc.load();
      expect(await demoGold(), hasLength(3));

      await svc.remove();
      expect(await demoGold(), isEmpty);
    },
  );
}
