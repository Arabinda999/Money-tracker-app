import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/models/enums.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Profiles,
    Accounts,
    Categories,
    Transactions,
    Tags,
    TransactionTags,
    Attachments,
    Budgets,
    RecurringRules,
    Loans,
    LoanInstallments,
    CreditCards,
    CardStatements,
    Reminders,
    Goals,
    GoalContributions,
    PersonLedger,
    PersonLedgerEntries,
    BillSplits,
    BillSplitMembers,
    NetWorthSnapshots,
    Prefs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? openConnection());

  @override
  int get schemaVersion => 6;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) => m.createAll(),
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(transactions, transactions.isDemo);
          }
          if (from < 3) {
            await m.addColumn(budgets, budgets.isDemo);
          }
          if (from < 4) {
            await m.addColumn(loans, loans.isDemo);
            await m.addColumn(loanInstallments, loanInstallments.isDemo);
          }
          if (from < 5) {
            // Phase 6 — Cards: demo flag on accounts/cards/statements and a
            // unique (card, cycle) index so statement materialization is
            // idempotent even with concurrent stream refreshes.
            await m.addColumn(accounts, accounts.isDemo);
            await m.addColumn(creditCards, creditCards.isDemo);
            await m.addColumn(cardStatements, cardStatements.isDemo);
            await customStatement(
                'CREATE UNIQUE INDEX IF NOT EXISTS idx_cardstmt_cycle '
                'ON card_statements (card_id, cycle_start)');
          }
          if (from < 6) {
            // Phase 7 — Reminders: demo rows removable by the demo toggle and
            // a stable anchor day so month-end clamping never drifts.
            await m.addColumn(reminders, reminders.isDemo);
            await m.addColumn(reminders, reminders.anchorDay);
            await customStatement(
                'UPDATE reminders SET anchor_day = '
                'CAST(substr(due_date, 9, 2) AS INTEGER)');
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// "Delete all my data" is honest and instant — every row in the local
  /// database is erased; no server to call.
  Future<void> wipeAllData() async {
    await batch((b) {
      // Children first (FK safety even with FK pragma off mid-batch).
      b.deleteAll(transactionTags);
      b.deleteAll(attachments);
      b.deleteAll(goalContributions);
      b.deleteAll(personLedgerEntries);
      b.deleteAll(billSplitMembers);
      b.deleteAll(loanInstallments);
      b.deleteAll(cardStatements);
      b.deleteAll(transactions);
      b.deleteAll(budgets);
      b.deleteAll(recurringRules);
      b.deleteAll(loans);
      b.deleteAll(creditCards);
      b.deleteAll(reminders);
      b.deleteAll(goals);
      b.deleteAll(personLedger);
      b.deleteAll(billSplits);
      b.deleteAll(netWorthSnapshots);
      b.deleteAll(categories);
      b.deleteAll(accounts);
      b.deleteAll(tags);
      b.deleteAll(profiles);
      b.deleteAll(prefs);
    });
  }
}

QueryExecutor openConnection() =>
    driftDatabase(name: 'arabinda_money', native: const DriftNativeOptions());
