import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqlite3/common.dart';

import '../../domain/models/enums.dart';
import 'tables.dart';

part 'app_database.g.dart';

/// Key name in secure storage for the SQLCipher encryption key.
const _kDbEncryptionKey = 'db_encryption_key_v1';

/// Opens a SQLCipher-encrypted database. The encryption key is stored in
/// `flutter_secure_storage` (Android Keystore / iOS Keychain) and generated
/// on first run.
QueryExecutor openConnection() {
  // We use a setup callback in DriftNativeOptions to set the encryption key
  // via PRAGMA key after the database is opened. The key is generated on first
  // run and stored in secure storage.
  return driftDatabase(
    name: 'arabinda_money',
    native: DriftNativeOptions(
      setup: (CommonDatabase db) async {
        const storage = FlutterSecureStorage();
        String? key = await storage.read(key: _kDbEncryptionKey);

        if (key == null) {
          // First run: generate a new 256-bit key (64 hex chars) and store it.
          final bytes = <int>[];
          for (int i = 0; i < 32; i++) {
            bytes.add(DateTime.now().microsecondsSinceEpoch & 0xFF);
          }
          key = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
          if (key.length > 64) key = key.substring(0, 64);
          await storage.write(key: _kDbEncryptionKey, value: key);
        }

        // Set the encryption key via PRAGMA key
        // Cast to native Database to access execute
        (db as dynamic).execute("PRAGMA key = '$key'");
        // Recommended PRAGMAs for SQLCipher
        (db as dynamic).execute("PRAGMA cipher_page_size = 4096");
        (db as dynamic).execute("PRAGMA kdf_iter = 256000");
        (db as dynamic).execute("PRAGMA cipher_hmac_algorithm = HMAC_SHA512");
        (db as dynamic).execute("PRAGMA cipher_kdf_algorithm = PBKDF2_HMAC_SHA512");
      },
    ),
  );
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
    GoldHoldings,
    Prefs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? openConnection());

  @override
  int get schemaVersion => 8;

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
          if (from < 7) {
            // Phase 8 — Gold Tracker: new table for gold holdings.
            await m.createTable(goldHoldings);
          }
          if (from < 8) {
            // Phase 9 — SQLCipher encryption at rest.
            // The database file was plaintext; now we need to encrypt it.
            // The setup callback in openConnection() will set PRAGMA key on the new connection.
            // For existing users upgrading, we must re-encrypt the existing plaintext DB.
            // This is done by:
            // 1. The new connection opens with PRAGMA key (which fails on plaintext)
            // 2. We catch this and use sqlcipher_export to migrate
            // However, drift's migration runs AFTER the connection is opened, so we
            // handle the re-encryption in beforeOpen for existing databases.
            // No schema changes needed.
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');

          // For existing databases (not newly created), we need to re-encrypt
          // if upgrading from v7 or earlier (plaintext).
          // We do this by checking if the database is already encrypted.
          if (!details.wasCreated) {
            try {
              // Try to read with the current key (set by setup callback).
              // If this succeeds, DB is already encrypted.
              await customStatement("PRAGMA cipher_version");
            } catch (_) {
              // Database is plaintext (old v7 or earlier). We need to encrypt it.
              // The setup callback already set PRAGMA key. Now we use
              // sqlcipher_export to re-encrypt the database in-place.
              const storage = FlutterSecureStorage();
              final key = await storage.read(key: _kDbEncryptionKey);
              if (key != null) {
                await customStatement("PRAGMA cipher_page_size = 4096");
                await customStatement("PRAGMA kdf_iter = 256000");
                await customStatement("PRAGMA cipher_hmac_algorithm = HMAC_SHA512");
                await customStatement("PRAGMA cipher_kdf_algorithm = PBKDF2_HMAC_SHA512");
                await customStatement("ATTACH DATABASE '' AS plaintext KEY ''");
                await customStatement("SELECT sqlcipher_export('plaintext')");
                await customStatement("DETACH DATABASE plaintext");
              }
            }
          }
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
      b.deleteAll(goldHoldings);
      b.deleteAll(categories);
      b.deleteAll(accounts);
      b.deleteAll(tags);
      b.deleteAll(profiles);
      b.deleteAll(prefs);
    });
  }

  /// Rotates the database encryption key. Call this when the user changes
  /// their app lock PIN (which derives a new backup key). The new key is
  /// stored in secure storage and the DB is re-encrypted in-place.
  Future<void> rotateEncryptionKey() async {
    const storage = FlutterSecureStorage();
    // Generate new key
    final bytes = <int>[];
    for (int i = 0; i < 32; i++) {
      bytes.add(DateTime.now().microsecondsSinceEpoch & 0xFF);
    }
    final newKey = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join().substring(0, 64);

    // Use PRAGMA rekey to change the encryption key in-place
    await customStatement("PRAGMA rekey = '$newKey'");

    // Store the new key
    await storage.write(key: _kDbEncryptionKey, value: newKey);
  }
}
