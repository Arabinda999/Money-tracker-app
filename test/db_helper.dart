import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/domain/models/enums.dart';

/// Fresh in-memory database — one per test for full isolation.
///
/// (sqlite3 3.x ships SQLite through native-assets hooks; `flutter test`
/// builds/downloads it automatically — no vendored DLL needed.)
AppDatabase createTestDb() {
  // Suppress the Drift warning about multiple AppDatabase instances in tests.
  // Each test creates a fresh in-memory DB; there's no shared executor.
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

/// Standard seed. On a fresh db the ids are deterministic:
/// accounts [Cash=1, HDFC=2], expense categories [Food=1, Transport=2],
/// income [Salary=3]. Tests should look ids up by name anyway.
Future<void> seedBasic(AppDatabase db) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  await db.batch((b) {
    b.insert(db.accounts, AccountsCompanion.insert(
      name: 'Cash', type: AccountType.cash,
      emoji: '💵', colorValue: 0xFF2E9E6B, createdAt: now,
    ));
    b.insert(db.accounts, AccountsCompanion.insert(
      name: 'HDFC', type: AccountType.bank,
      emoji: '🏦', colorValue: 0xFF5B63F3, createdAt: now,
    ));
    b.insert(db.categories, CategoriesCompanion.insert(
      name: 'Food', kind: CategoryKind.expense,
      emoji: '🍔', colorValue: 0xFFE05780,
      keywords: const Value('swiggy,zomato'),
    ));
    b.insert(db.categories, CategoriesCompanion.insert(
      name: 'Transport', kind: CategoryKind.expense,
      emoji: '🚌', colorValue: 0xFF0E9BD8,
    ));
    b.insert(db.categories, CategoriesCompanion.insert(
      name: 'Salary', kind: CategoryKind.income,
      emoji: '💼', colorValue: 0xFF2E9E6B,
    ));
  });
}

Future<int> idOfCategory(AppDatabase db, String name) async =>
    (await (db.select(db.categories)..where((c) => c.name.equals(name)))
            .getSingle())
        .id;

Future<int> idOfAccount(AppDatabase db, String name) async =>
    (await (db.select(db.accounts)..where((a) => a.name.equals(name)))
            .getSingle())
        .id;

/// Insert one transaction row with sensible defaults.
Future<int> addTx(
  AppDatabase db, {
  required TxKind kind,
  required int amountMinor,
  required int accountId,
  int? categoryId,
  int? toAccountId,
  int? cardId,
  String? dateKey,
  String? note,
  DateTime? at,
}) {
  final d = at ?? DateTime.now();
  final key = dateKey ?? AppDate.dateKey(d);
  return db.into(db.transactions).insert(TransactionsCompanion.insert(
        kind: kind,
        amountMinor: amountMinor,
        categoryId: Value(categoryId),
        accountId: accountId,
        toAccountId: Value(toAccountId),
        cardId: Value(cardId),
        dateKey: key,
        occurredAt: d.millisecondsSinceEpoch,
        note: Value(note),
        currency: 'INR',
        createdAt: d.millisecondsSinceEpoch,
        updatedAt: d.millisecondsSinceEpoch,
      ));
}
