import 'package:drift/drift.dart';

import '../db/app_database.dart';
import '../../domain/models/enums.dart';

/// A transaction row enriched with its category/account display data.
class TxWithRefs {
  final Transaction tx;
  final Category? category;
  final Account? account;
  const TxWithRefs(this.tx, this.category, this.account);
}

/// How often + how recently a category was used (chip ordering).
class CategoryUsage {
  final int count;
  final int lastUsedAt;
  const CategoryUsage(this.count, this.lastUsedAt);
}

/// A one-tap repeat candidate from recent history.
class QuickRepeat {
  final TxWithRefs source;
  const QuickRepeat(this.source);
}

/// Expense total for one category (or null category = "Uncategorised").
class CategorySpend {
  final Category? category;
  final int totalMinor;
  const CategorySpend(this.category, this.totalMinor);
}

/// Whole-window totals for the active filters (not just the loaded page).
class TxTotals {
  final int count;
  final int incomeMinor;
  final int expenseMinor;
  const TxTotals({
    required this.count,
    required this.incomeMinor,
    required this.expenseMinor,
  });

  static const empty = TxTotals(count: 0, incomeMinor: 0, expenseMinor: 0);
}

/// Diagnostic snapshot of the table, used by the honest empty state:
/// "you have 42 entries in all time, none in this filter".
class TxAudit {
  final int totalRows;
  final int activeRows;
  final String? earliestKey;
  final String? latestKey;
  const TxAudit({
    required this.totalRows,
    required this.activeRows,
    this.earliestKey,
    this.latestKey,
  });

  bool get databaseIsEmpty => totalRows == 0;
}

class TransactionRepository {
  final AppDatabase db;
  TransactionRepository(this.db);

  // ---------- writes ----------

  Future<int> insert(TransactionsCompanion entry) =>
      db.into(db.transactions).insert(entry);

  Future<int> updateById(int id, TransactionsCompanion c) =>
      (db.update(db.transactions)..where((t) => t.id.equals(id))).write(c);

  /// Soft delete — the undo snackbar just calls [restore].
  Future<void> softDelete(int id) async {
    await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
      TransactionsCompanion(
        deletedAt: Value(DateTime.now().millisecondsSinceEpoch),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> restore(int id) async {
    await (db.update(db.transactions)..where((t) => t.id.equals(id))).write(
      const TransactionsCompanion(deletedAt: Value(null)),
    );
  }

  /// Copy of a row with a fresh timestamp — "duplicate" swipe action.
  Future<int> duplicate(int id) async {
    final row = await (db.select(
      db.transactions,
    )..where((t) => t.id.equals(id))).getSingle();
    final now = DateTime.now();
    final clone = TransactionsCompanion.insert(
      kind: row.kind,
      amountMinor: row.amountMinor,
      categoryId: Value(row.categoryId),
      accountId: row.accountId,
      toAccountId: Value(row.toAccountId),
      dateKey: AppDateKeys.of(now),
      occurredAt: now.millisecondsSinceEpoch,
      note: Value(row.note),
      merchant: Value(row.merchant),
      currency: row.currency,
      fxRate: Value(row.fxRate),
      cardId: Value(row.cardId),
      loanId: Value(row.loanId),
      goalId: Value(row.goalId),
      recurringRuleId: Value(row.recurringRuleId),
      source: Value(row.source),
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
    );
    return db.into(db.transactions).insert(clone);
  }

  // ---------- reads ----------

  JoinedSelectStatement _joinStatement() {
    final q = db.select(db.transactions).join([
      leftOuterJoin(
        db.categories,
        db.categories.id.equalsExp(db.transactions.categoryId),
      ),
      leftOuterJoin(
        db.accounts,
        db.accounts.id.equalsExp(db.transactions.accountId),
      ),
    ]);
    q.where(db.transactions.deletedAt.isNull());
    return q;
  }

  TxWithRefs _mapRow(TypedResult row) => TxWithRefs(
    row.readTable(db.transactions),
    row.readTableOrNull(db.categories),
    row.readTableOrNull(db.accounts),
  );

  Stream<List<TxWithRefs>> watchRecent(int limit) {
    final q = _joinStatement();
    q.orderBy([
      OrderingTerm.desc(db.transactions.occurredAt),
      OrderingTerm.desc(db.transactions.id),
    ]);
    q.limit(limit);
    return q.map(_mapRow).watch();
  }

  /// Main list query with structured filters (text search is applied
  /// client-side over the joined rows — personal scale is fine).
  Stream<List<TxWithRefs>> watchFiltered({
    TxKind? kind,
    String? startKey,
    String? endKey,
    Set<int> accountIds = const {},
    int limit = 600,
  }) {
    final q = db.select(db.transactions).join([
      leftOuterJoin(
        db.categories,
        db.categories.id.equalsExp(db.transactions.categoryId),
      ),
      leftOuterJoin(
        db.accounts,
        db.accounts.id.equalsExp(db.transactions.accountId),
      ),
    ]);
    Expression<bool> where = db.transactions.deletedAt.isNull();
    if (kind != null) where = where & db.transactions.kind.equalsValue(kind);
    if (startKey != null) {
      where = where & db.transactions.dateKey.isBiggerOrEqualValue(startKey);
    }
    if (endKey != null) {
      where = where & db.transactions.dateKey.isSmallerThanValue(endKey);
    }
    if (accountIds.isNotEmpty) {
      where = where & db.transactions.accountId.isIn(accountIds.toList());
    }
    q.where(where);
    q.orderBy([
      OrderingTerm.desc(db.transactions.occurredAt),
      OrderingTerm.desc(db.transactions.id),
    ]);
    q.limit(limit);
    return q
        .map(
          (row) => TxWithRefs(
            row.readTable(db.transactions),
            row.readTableOrNull(db.categories),
            row.readTableOrNull(db.accounts),
          ),
        )
        .watch();
  }

  Future<int> sumByKind(TxKind kind, String startKey, String endKey) async {
    final sum = db.transactions.amountMinor.sum();
    final q = db.selectOnly(db.transactions)..addColumns([sum]);
    q.where(
      db.transactions.kind.equalsValue(kind) &
          db.transactions.deletedAt.isNull() &
          db.transactions.dateKey.isBiggerOrEqualValue(startKey) &
          db.transactions.dateKey.isSmallerThanValue(endKey),
    );
    final row = await q.getSingle();
    return row.read(sum) ?? 0;
  }

  Expression<bool> _expenseWindow(String startKey, String endKey) =>
      db.transactions.deletedAt.isNull() &
      db.transactions.kind.equalsValue(TxKind.expense) &
      db.transactions.dateKey.isBiggerOrEqualValue(startKey) &
      db.transactions.dateKey.isSmallerThanValue(endKey);

  /// Expense totals grouped by category (null category = uncategorised),
  /// largest first. Powers the donut + top-5 list.
  Future<List<CategorySpend>> spendByCategory(
    String startKey,
    String endKey,
  ) async {
    final total = db.transactions.amountMinor.sum();
    final q = db.select(db.transactions).join([
      leftOuterJoin(
        db.categories,
        db.categories.id.equalsExp(db.transactions.categoryId),
      ),
    ]);
    q.addColumns([total]);
    q.where(_expenseWindow(startKey, endKey));
    q.groupBy([db.transactions.categoryId]);
    final rows = await q.get();
    final out = [
      for (final r in rows)
        CategorySpend(r.readTableOrNull(db.categories), r.read(total) ?? 0),
    ];
    out.sort((a, b) => b.totalMinor.compareTo(a.totalMinor));
    return out;
  }

  /// Expense totals per day (sparse: only days with spending appear).
  Future<Map<String, int>> spendByDay(String startKey, String endKey) async {
    final total = db.transactions.amountMinor.sum();
    final q = db.selectOnly(db.transactions)
      ..addColumns([db.transactions.dateKey, total]);
    q.where(_expenseWindow(startKey, endKey));
    q.groupBy([db.transactions.dateKey]);
    final rows = await q.get();
    return {
      for (final r in rows)
        ?r.read(db.transactions.dateKey): r.read(total) ?? 0,
    };
  }

  /// The single largest expense in the window (for the insights card).
  Future<TxWithRefs?> biggestExpense(String startKey, String endKey) async {
    final q = _joinStatement();
    q.where(_expenseWindow(startKey, endKey));
    q.orderBy([OrderingTerm.desc(db.transactions.amountMinor)]);
    q.limit(1);
    final rows = await q.map(_mapRow).get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Every non-deleted row in `[startKey, endKey)`, newest first. Reports
  /// fetch a whole range once and aggregate in Dart — personal-scale data, and
  /// it keeps the month/year/search totals perfectly consistent.
  Future<List<TxWithRefs>> inRange(
    String startKey,
    String endKey, {
    int limit = 20000,
  }) {
    final q = _joinStatement()
      ..where(
        db.transactions.dateKey.isBiggerOrEqualValue(startKey) &
            db.transactions.dateKey.isSmallerThanValue(endKey),
      )
      ..orderBy([
        OrderingTerm.desc(db.transactions.occurredAt),
        OrderingTerm.desc(db.transactions.id),
      ])
      ..limit(limit);
    return q.map(_mapRow).get();
  }

  /// Every non-deleted row, newest first. Used by report search and exports.
  Future<List<TxWithRefs>> allRows({int limit = 20000}) {
    final q = _joinStatement()
      ..orderBy([
        OrderingTerm.desc(db.transactions.occurredAt),
        OrderingTerm.desc(db.transactions.id),
      ])
      ..limit(limit);
    return q.map(_mapRow).get();
  }

  Future<Map<int, CategoryUsage>> categoryUsage() async {
    final count = db.transactions.id.count();
    final last = db.transactions.occurredAt.max();
    final q = db.selectOnly(db.transactions)
      ..addColumns([db.transactions.categoryId, count, last]);
    q.where(
      db.transactions.deletedAt.isNull() &
          db.transactions.categoryId.isNotNull(),
    );
    q.groupBy([db.transactions.categoryId]);
    final rows = await q.get();
    final out = <int, CategoryUsage>{};
    for (final r in rows) {
      final cid = r.read(db.transactions.categoryId);
      if (cid == null) continue;
      out[cid] = CategoryUsage(r.read(count) ?? 0, r.read(last) ?? 0);
    }
    return out;
  }

  /// (note, categoryId) pairs for habit-based smart suggestion.
  Future<List<(String, int)>> recentNoteCategoryPairs() async {
    final q = db.select(db.transactions)
      ..where(
        (t) =>
            t.deletedAt.isNull() &
            t.note.isNotNull() &
            t.categoryId.isNotNull(),
      )
      ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
      ..limit(200);
    final rows = await q.get();
    return [
      for (final r in rows)
        if (r.note != null && r.categoryId != null) (r.note!, r.categoryId!),
    ];
  }

  /// Distinct recent (amount, category) entries for one-tap repeat chips.
  Future<List<QuickRepeat>> quickRepeats({int limit = 4, TxKind? kind}) async {
    final q = _joinStatement();
    if (kind != null) {
      q.where(db.transactions.kind.equalsValue(kind));
    }
    q.orderBy([OrderingTerm.desc(db.transactions.occurredAt)]);
    q.limit(150);
    final rows = await q.map(_mapRow).get();
    final seen = <String, QuickRepeat>{};
    for (final r in rows) {
      final key = '${r.tx.amountMinor}|${r.tx.categoryId ?? -1}';
      seen.putIfAbsent(key, () => QuickRepeat(r));
      if (seen.length >= limit) break;
    }
    return seen.values.toList();
  }

  /// Count of transactions matching the same filters as [watchFiltered].
  /// No limit — returns the full count for honest pagination UI.
  Future<int> countFiltered({
    TxKind? kind,
    String? startKey,
    String? endKey,
    Set<int> accountIds = const {},
    String query = '',
  }) async {
    final q = db.select(db.transactions).join([
      leftOuterJoin(
        db.categories,
        db.categories.id.equalsExp(db.transactions.categoryId),
      ),
      leftOuterJoin(
        db.accounts,
        db.accounts.id.equalsExp(db.transactions.accountId),
      ),
    ]);
    final countCol = db.transactions.id.count();
    q.addColumns([countCol]);
    Expression<bool> where = db.transactions.deletedAt.isNull();
    if (kind != null) where = where & db.transactions.kind.equalsValue(kind);
    if (startKey != null) {
      where = where & db.transactions.dateKey.isBiggerOrEqualValue(startKey);
    }
    if (endKey != null) {
      where = where & db.transactions.dateKey.isSmallerThanValue(endKey);
    }
    if (accountIds.isNotEmpty) {
      where = where & db.transactions.accountId.isIn(accountIds.toList());
    }
    if (query.trim().isNotEmpty) where = where & _searchFilter(query);
    q.where(where);
    final row = await q.getSingle();
    return row.read(countCol) ?? 0;
  }

  /// Count + income + expense over the *whole* matching set.
  ///
  /// Grouped by kind in SQL so a 20k-row range still costs one query and never
  /// disagrees with the paginated list.
  Future<TxTotals> totalsFiltered({
    TxKind? kind,
    String? startKey,
    String? endKey,
    Set<int> accountIds = const {},
    String query = '',
  }) async {
    final q = db.select(db.transactions).join([
      leftOuterJoin(
        db.categories,
        db.categories.id.equalsExp(db.transactions.categoryId),
      ),
      leftOuterJoin(
        db.accounts,
        db.accounts.id.equalsExp(db.transactions.accountId),
      ),
    ]);
    final countCol = db.transactions.id.count();
    final sumCol = db.transactions.amountMinor.sum();
    q.addColumns([db.transactions.kind, countCol, sumCol]);
    Expression<bool> where = db.transactions.deletedAt.isNull();
    if (kind != null) where = where & db.transactions.kind.equalsValue(kind);
    if (startKey != null) {
      where = where & db.transactions.dateKey.isBiggerOrEqualValue(startKey);
    }
    if (endKey != null) {
      where = where & db.transactions.dateKey.isSmallerThanValue(endKey);
    }
    if (accountIds.isNotEmpty) {
      where = where & db.transactions.accountId.isIn(accountIds.toList());
    }
    if (query.trim().isNotEmpty) where = where & _searchFilter(query);
    q.where(where);
    q.groupBy([db.transactions.kind]);

    final rows = await q.get();
    var count = 0;
    var income = 0;
    var expense = 0;
    for (final r in rows) {
      final k = r.read(db.transactions.kind);
      count += r.read(countCol) ?? 0;
      final sum = r.read(sumCol) ?? 0;
      if (k == TxKind.income.index) income += sum;
      if (k == TxKind.expense.index) expense += sum;
    }
    return TxTotals(count: count, incomeMinor: income, expenseMinor: expense);
  }

  /// Table-wide diagnostics for the empty state (does the database have data
  /// at all, and what is the newest date key?).
  Future<TxAudit> audit() async {
    final countCol = db.transactions.id.count();
    final minCol = db.transactions.dateKey.min();
    final maxCol = db.transactions.dateKey.max();
    final q = db.selectOnly(db.transactions)
      ..addColumns([countCol, minCol, maxCol]);
    final total = await q.getSingle();

    final active = db.selectOnly(db.transactions)
      ..addColumns([db.transactions.id.count()])
      ..where(db.transactions.deletedAt.isNull());
    final activeRow = await active.getSingle();

    return TxAudit(
      totalRows: total.read(countCol) ?? 0,
      activeRows: activeRow.read(db.transactions.id.count()) ?? 0,
      earliestKey: total.read(minCol),
      latestKey: total.read(maxCol),
    );
  }

  /// Case-insensitive search across note, merchant, category and account.
  Expression<bool> _searchFilter(String query) {
    final needle = '%${query.trim()}%';
    return db.transactions.note.like(needle) |
        db.transactions.merchant.like(needle) |
        db.categories.name.like(needle) |
        db.accounts.name.like(needle);
  }

  /// Paginated variant of [watchFiltered] with offset support.
  /// Call [countFiltered] first to know total, then page with [limit] and [offset].
  Stream<List<TxWithRefs>> watchFilteredPaged({
    TxKind? kind,
    String? startKey,
    String? endKey,
    Set<int> accountIds = const {},
    String query = '',
    int limit = 50,
    int offset = 0,
  }) {
    final q = db.select(db.transactions).join([
      leftOuterJoin(
        db.categories,
        db.categories.id.equalsExp(db.transactions.categoryId),
      ),
      leftOuterJoin(
        db.accounts,
        db.accounts.id.equalsExp(db.transactions.accountId),
      ),
    ]);
    Expression<bool> where = db.transactions.deletedAt.isNull();
    if (kind != null) where = where & db.transactions.kind.equalsValue(kind);
    if (startKey != null) {
      where = where & db.transactions.dateKey.isBiggerOrEqualValue(startKey);
    }
    if (endKey != null) {
      where = where & db.transactions.dateKey.isSmallerThanValue(endKey);
    }
    if (accountIds.isNotEmpty) {
      where = where & db.transactions.accountId.isIn(accountIds.toList());
    }
    if (query.trim().isNotEmpty) where = where & _searchFilter(query);
    q.where(where);
    q.orderBy([
      OrderingTerm.desc(db.transactions.occurredAt),
      OrderingTerm.desc(db.transactions.id),
    ]);
    q.limit(limit, offset: offset);
    return q
        .map(
          (row) => TxWithRefs(
            row.readTable(db.transactions),
            row.readTableOrNull(db.categories),
            row.readTableOrNull(db.accounts),
          ),
        )
        .watch();
  }
}

/// dateKey helper shared by writers.
class AppDateKeys {
  static String of(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static DateTime parse(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }
}
