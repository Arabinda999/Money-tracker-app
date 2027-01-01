import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/home_summary.dart';
import '../../domain/models/month_recap.dart';

/// Reactive month summary: recomputes whenever transactions change.
final homeSummaryProvider = StreamProvider<HomeSummary>((ref) {
  final db = ref.watch(dbProvider);
  return _summaryStream(db, ref);
});

Stream<HomeSummary> _summaryStream(AppDatabase db, Ref ref) async* {
  // Capture repos before the first await — same disposed-Ref safety as the
  // dashboard stream: compute() must never touch `ref` after an await.
  final profileRepo = ref.read(profileRepoProvider);
  final repo = ref.read(transactionRepoProvider);
  final budgetRepo = ref.read(budgetRepoProvider);

  Future<HomeSummary> compute() async {
    final now = DateTime.now();
    final profile = await profileRepo.current();
    final startDay = profile?.incomeDay ?? 1;
    final window = MonthWindow.fromCustomStart(startDay, now);
    final income = await repo.sumByKind(
        TxKind.income, window.startKey, window.endKey);
    final expense = await repo.sumByKind(
        TxKind.expense, window.startKey, window.endKey);
    // Headline budget: the overall row when set, else the sum of the active
    // per-category envelopes — the ring should still mean something.
    final overall = await budgetRepo.overallActive();
    final envelopeSum =
        overall == null ? await budgetRepo.sumActiveEnvelopes() : 0;
    final budgetMinor =
        overall?.amountMinor ?? (envelopeSum > 0 ? envelopeSum : null);
    final committed = await _committedOutflows(db, window, now);
    final openingBalance = await _openingBalance(db);
    final savingsTarget = await _savingsTarget(db, income);
    return HomeSummary.compute(
      incomeMinor: income,
      expenseMinor: expense,
      overallBudgetMinor: budgetMinor,
      window: window,
      now: now,
      committedMinor: committed,
      openingBalanceMinor: openingBalance,
      savingsTargetMinor: savingsTarget,
    );
  }

  yield await compute();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables({
    db.transactions,
    db.budgets,
    db.loanInstallments,
    db.cardStatements,
    db.reminders,
  }))) {
    yield await compute();
  }
}

/// "What changed this month" recap (roadmap B2): compares category spending
/// for the elapsed days of this financial month with the same days of the
/// previous financial month. Null while loading, on error, or when there is
/// not enough like-for-like data to say anything (see [MonthRecap]).
final monthRecapProvider = StreamProvider<MonthRecap?>((ref) {
  final db = ref.watch(dbProvider);
  final profileRepo = ref.read(profileRepoProvider);
  final repo = ref.read(transactionRepoProvider);

  Future<MonthRecap?> compute() async {
    final now = DateTime.now();
    final profile = await profileRepo.current();
    final range = MonthRecapRange.forDate(
      incomeDay: profile?.incomeDay ?? 1,
      now: now,
    );
    if (range == null) return null;
    final current = await repo.spendByCategory(
      range.currentStartKey,
      range.currentEndKey,
    );
    final previous = await repo.spendByCategory(
      range.previousStartKey,
      range.previousEndKey,
    );
    List<CategoryAmount> map(List<CategorySpend> rows) => [
      for (final row in rows)
        CategoryAmount(
          categoryId: row.category?.id,
          name: row.category?.name,
          emoji: row.category?.emoji,
          colorValue: row.category?.colorValue ?? 0,
          totalMinor: row.totalMinor,
        ),
    ];
    return MonthRecap.maybe(
      current: map(current),
      previous: map(previous),
      daysCompared: range.daysCompared,
    );
  }

  Stream<MonthRecap?> stream() async* {
    yield await compute();
    await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.transactions, db.categories}),
    )) {
      yield await compute();
    }
  }

  return stream();
});

/// Sum of opening balances for liquid accounts (cash, bank, upi, wallet).
/// This represents "cash the user started the financial month with".
Future<int> _openingBalance(AppDatabase db) async {
  final rows = await db.customSelect('''
    SELECT COALESCE(SUM(opening_balance_minor), 0) AS total
    FROM accounts
    WHERE is_archived = 0 AND type != 4
  ''').get();
  return rows.first.read<int>('total');
}

/// Savings target from profile (percentage of income converted to absolute amount).
Future<int> _savingsTarget(AppDatabase db, int incomeMinor) async {
  final profile = await (db.select(db.profiles)..limit(1)).getSingleOrNull();
  if (profile == null) return 0;
  return (incomeMinor * profile.savingsTargetPct ~/ 100);
}

/// Committed outflows still due in the remaining part of the financial month:
/// unpaid loan EMIs, unpaid card statements, and standalone reminders. Card-
/// or loan-linked reminders are skipped to avoid double counting.
Future<int> _committedOutflows(
  AppDatabase db,
  MonthWindow window,
  DateTime now,
) async {
  final todayKey = AppDate.dateKey(now);
  final endKey = window.endKey;
  var sum = 0;

  final insts = await (db.select(db.loanInstallments)
        ..where((i) =>
            i.status.equalsValue(InstallmentStatus.paid).not() &
            i.dueDate.isBiggerOrEqualValue(todayKey) &
            i.dueDate.isSmallerThanValue(endKey)))
      .get();
  for (final i in insts) {
    sum += i.emiMinor;
  }

  final stmts = await (db.select(db.cardStatements)
        ..where((s) => s.isPaid.equals(false)))
      .get();
  for (final s in stmts) {
    final due = s.totalDueMinor - s.paidAmountMinor;
    if (due > 0) sum += due;
  }

  final rems = await (db.select(db.reminders)
        ..where((r) =>
            r.isActive.equals(true) &
            r.isDone.equals(false) &
            r.dueDate.isBiggerOrEqualValue(todayKey) &
            r.dueDate.isSmallerThanValue(endKey)))
      .get();
  for (final r in rems) {
    if (r.linkType == 'loan' || r.linkType == 'card') continue;
    sum += r.amountMinor;
  }
  return sum;
}

/// Last 5 entries for the home screen preview.
final recentTxProvider = StreamProvider<List<TxWithRefs>>(
  (ref) => ref.watch(transactionRepoProvider).watchRecent(5),
);
