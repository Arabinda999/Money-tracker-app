import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../domain/models/bill_calendar.dart';
import '../../domain/models/enums.dart';

/// Read-only bill calendar stream (roadmap B3): unpaid loan EMIs, unpaid card
/// statement balances and active standalone reminders.
///
/// Reminders linked to a loan or card (`linkType` = `loan` / `card`) are
/// skipped because the EMI / card statement row already covers that due date,
/// matching the safe-to-spend committed-outflow rule. No user data is written;
/// `CardRepository.refreshStatements` only materialises derived statement rows
/// (the same idempotent refresh the Loans & Cards tab runs).
final billCalendarProvider = StreamProvider<BillCalendar>((ref) {
  final db = ref.watch(dbProvider);
  final cardRepo = ref.read(cardRepoProvider);

  Future<BillCalendar> compute() async {
    final entries = <BillEntry>[];

    // Unpaid loan EMIs of non-deleted loans.
    final instRows =
        await (db.select(db.loanInstallments).join([
              innerJoin(
                db.loans,
                db.loans.id.equalsExp(db.loanInstallments.loanId),
              ),
            ])..where(
              db.loans.deletedAt.isNull() &
                  db.loanInstallments.status
                      .equalsValue(InstallmentStatus.paid)
                      .not(),
            ))
            .get();
    for (final row in instRows) {
      final inst = row.readTable(db.loanInstallments);
      final loan = row.readTable(db.loans);
      entries.add(
        BillEntry(
          dateKey: inst.dueDate,
          kind: BillKind.emi,
          title: loan.name,
          amountMinor: inst.emiMinor,
        ),
      );
    }

    // Unpaid card statement balances; refresh first so derived statements
    // exist even if the user has not opened the Loans & Cards tab yet.
    final cards = await cardRepo.cardsOnce();
    for (final card in cards) {
      await cardRepo.refreshStatements(card);
    }
    final stmtRows = await (db.select(db.cardStatements).join([
      innerJoin(
        db.creditCards,
        db.creditCards.id.equalsExp(db.cardStatements.cardId),
      ),
    ])..where(db.cardStatements.isPaid.equals(false))).get();
    for (final row in stmtRows) {
      final stmt = row.readTable(db.cardStatements);
      final card = row.readTable(db.creditCards);
      final dueMinor = stmt.totalDueMinor - stmt.paidAmountMinor;
      if (dueMinor <= 0) continue;
      entries.add(
        BillEntry(
          dateKey: stmt.dueDate,
          kind: BillKind.card,
          title: card.nickname,
          amountMinor: dueMinor,
        ),
      );
    }

    // Active, not-done standalone reminders.
    final reminders = await db.select(db.reminders).get();
    for (final r in reminders) {
      if (!r.isActive || r.isDone) continue;
      if (r.linkType == 'loan' || r.linkType == 'card') continue;
      entries.add(
        BillEntry(
          dateKey: r.dueDate,
          kind: BillKind.reminder,
          title: r.title,
          amountMinor: r.amountMinor,
        ),
      );
    }

    return BillCalendar.from(entries);
  }

  Stream<BillCalendar> stream() async* {
    yield await compute();
    await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({
        db.loans,
        db.loanInstallments,
        db.creditCards,
        db.cardStatements,
        db.reminders,
        db.transactions,
      }),
    )) {
      yield await compute();
    }
  }

  return stream();
});
