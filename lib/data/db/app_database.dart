import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../domain/models/enums.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Opens the local database file.
///
/// IMPORTANT — do not touch platform channels from a `DriftNativeOptions.setup`
/// or `MigrationStrategy.beforeOpen` callback.
///
/// `drift_flutter` opens the connection in a **background isolate**
/// (`NativeDatabase.createBackgroundConnection`). In that isolate
/// `BackgroundIsolateBinaryMessenger` is not initialised, so any call into a
/// plugin backed by a `MethodChannel` (for example `flutter_secure_storage`,
/// `path_provider`, `shared_preferences`) throws:
///
///   Bad state: The BackgroundIsolateBinaryMessenger.instance value is invalid
///   until BackgroundIsolateBinaryMessenger.ensureInitialized is executed.
///
/// Because that exception happens while the first query is waiting, the
/// database never opens, `bootstrapProvider` stays in `loading`, and the app
/// stays on its splash forever. Keep this callback (and `beforeOpen`) to plain
/// synchronous SQL only.
QueryExecutor openConnection() {
  return driftDatabase(name: 'arabinda_money');
}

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
    LoanPrepayments,
    CreditCards,
    CardStatements,
    Reminders,
    Assets,
    Goals,
    GoalContributions,
    PersonLedger,
    PersonLedgerEntries,
    BillSplits,
    BillSplitMembers,
    NetWorthSnapshots,
    GoldHoldings,
    UpiMandates,
    Prefs,
    SyncRecords,
    SyncOutbox,
    SyncKv,
    SyncConflicts,
    SyncDevices,
    SyncSnapshots,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? openConnection());

  @override
  int get schemaVersion => 18;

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
          'ON card_statements (card_id, cycle_start)',
        );
      }
      if (from < 6) {
        // Phase 7 — Reminders: demo rows removable by the demo toggle and
        // a stable anchor day so month-end clamping never drifts.
        await m.addColumn(reminders, reminders.isDemo);
        await m.addColumn(reminders, reminders.anchorDay);
        await customStatement(
          'UPDATE reminders SET anchor_day = '
          'CAST(substr(due_date, 9, 2) AS INTEGER)',
        );
      }
      if (from < 7) {
        // Phase 8 — Gold Tracker: new table for gold holdings.
        await m.createTable(goldHoldings);
      }
      if (from < 9) {
        // Sprint 2 — Gold: index the active-holdings query.
        await m.createIndex(idxGoldSoldCreated);
      }
      if (from < 10) {
        // Bug-fix round 2 — loan prepayment audit trail.
        await m.createTable(loanPrepayments);
      }
      if (from < 11) {
        // Item 1 — Loan Charges: upfront fees, foreclosure %, min prepay.
        await m.addColumn(loans, loans.upfrontChargesMinor);
        await m.addColumn(loans, loans.upfrontGstMinor);
        await m.addColumn(loans, loans.foreclosureChargesPct);
        await m.addColumn(loans, loans.minPrepayMinor);
      }
      if (from < 12) {
        // Wealth Hub + Profile: generic assets table, richer goals, money
        // profile. All additive — no existing data is touched.
        await m.createTable(assets);
        await m.addColumn(goals, goals.expectedReturnPct);
        await m.addColumn(goals, goals.inflationPct);
        await m.addColumn(goals, goals.plannedMonthlyMinor);
        await m.addColumn(goals, goals.isPaused);
        await m.addColumn(goals, goals.priority);
        await m.addColumn(goals, goals.achievedAt);
        await m.addColumn(goals, goals.linkedAssetId);
        await m.addColumn(profiles, profiles.nickname);
        await m.addColumn(profiles, profiles.tagline);
        await m.addColumn(profiles, profiles.dob);
        await m.addColumn(profiles, profiles.occupation);
        await m.addColumn(profiles, profiles.city);
        await m.addColumn(profiles, profiles.phone);
        await m.addColumn(profiles, profiles.email);
        await m.addColumn(profiles, profiles.riskProfile);
        await m.addColumn(profiles, profiles.emergencyFundMonths);
        await m.addColumn(profiles, profiles.savingsTargetPct);
        await m.addColumn(profiles, profiles.dependents);
        await m.addColumn(profiles, profiles.businessMode);
        await m.addColumn(profiles, profiles.avatarEmoji);
        await m.addColumn(profiles, profiles.avatarColorValue);
        await m.addColumn(profiles, profiles.updatedAt);
      }
      if (from < 13) {
        // Filter-bar audit: some rows written by older importers carried a
        // non-ISO date_key, which made them invisible to range queries even
        // though they were present. Rebuild the key from the (always valid)
        // epoch timestamp. Additive repair — no row is deleted.
        await customStatement(
          "UPDATE transactions "
          "SET date_key = strftime('%Y-%m-%d', occurred_at / 1000, "
          "'unixepoch', 'localtime') "
          "WHERE date_key IS NULL OR date_key NOT GLOB "
          "'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'",
        );
      }
      if (from < 14) {
        // Document import: attachments can belong to an asset, and carry an
        // explicit label/mime/size for the encrypted-on-disk blob. All
        // additive, so no existing receipt rows change. The column check keeps
        // this idempotent for test snapshots and for backups restored with a
        // lower user_version than their physical schema.
        final columns = await customSelect(
          'PRAGMA table_info(attachments)',
        ).get();
        final names = columns.map((c) => c.data['name']).toSet();
        if (!names.contains('asset_id')) {
          await m.addColumn(attachments, attachments.assetId);
        }
        if (!names.contains('label')) {
          await m.addColumn(attachments, attachments.label);
        }
        if (!names.contains('mime_type')) {
          await m.addColumn(attachments, attachments.mimeType);
        }
        if (!names.contains('byte_size')) {
          await m.addColumn(attachments, attachments.byteSize);
        }
      }
      if (from < 15) {
        // Optional encrypted sync/backup: additive metadata tables only. The
        // money tables keep their integer primary keys and lose no data.
        await m.createTable(syncRecords);
        await m.createTable(syncOutbox);
        await m.createTable(syncKv);
        await m.createTable(syncConflicts);
        await m.createTable(syncDevices);
        await m.createTable(syncSnapshots);
      }
      if (from < 16) {
        // Loan delete/undo: soft-delete tombstone on loans. Additive, so
        // existing loan rows are untouched and remain visible. The column
        // check keeps this idempotent for snapshots/restored backups whose
        // user_version lags behind the physical schema.
        final loanColumns =
            await customSelect('PRAGMA table_info(loans)').get();
        final loanNames =
            loanColumns.map((c) => c.data['name']).toSet();
        if (!loanNames.contains('deleted_at')) {
          await m.addColumn(loans, loans.deletedAt);
        }
      }
      if (from < 17) {
        // UPI autopay / mandate tracker (roadmap B6): a new additive table, no
        // existing rows are touched. The table check keeps this idempotent
        // for restored backups/snapshots whose user_version lags the schema.
        final mandateTables = await customSelect(
          "SELECT name FROM sqlite_master "
          "WHERE type = 'table' AND name = 'upi_mandates'",
        ).get();
        if (mandateTables.isEmpty) {
          await m.createTable(upiMandates);
        }
      }
      if (from < 18) {
        // Phase X B8 — offline shared-expense ledger. Add net-owed and
        // settled flags to bill splits and their members. Additive, so no
        // existing rows are touched. The column checks keep this idempotent
        // for restored backups/snapshots whose user_version lags the schema.
        final splitColumns = await customSelect(
          'PRAGMA table_info(bill_splits)',
        ).get();
        final splitNames = splitColumns.map((c) => c.data['name']).toSet();
        if (!splitNames.contains('owed_minor')) {
          await m.addColumn(billSplits, billSplits.owedMinor);
        }
        if (!splitNames.contains('is_settled')) {
          await m.addColumn(billSplits, billSplits.isSettled);
        }
        final memberColumns = await customSelect(
          'PRAGMA table_info(bill_split_members)',
        ).get();
        final memberNames = memberColumns.map((c) => c.data['name']).toSet();
        if (!memberNames.contains('net_owed_minor')) {
          await m.addColumn(billSplitMembers, billSplitMembers.netOwedMinor);
        }
        if (!memberNames.contains('is_settled')) {
          await m.addColumn(billSplitMembers, billSplitMembers.isSettled);
        }
      }
    },
    beforeOpen: (_) async {
      // Runs on drift's background isolate — SQL statements only, never
      // platform channels (see openConnection above).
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
      b.deleteAll(loanPrepayments);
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
      b.deleteAll(goldHoldings);
      b.deleteAll(upiMandates);
      b.deleteAll(categories);
      b.deleteAll(accounts);
      b.deleteAll(tags);
      b.deleteAll(profiles);
      b.deleteAll(prefs);
      b.deleteAll(syncConflicts);
      b.deleteAll(syncOutbox);
      b.deleteAll(syncRecords);
      b.deleteAll(syncDevices);
      b.deleteAll(syncKv);
      b.deleteAll(syncSnapshots);
    });
  }
}
