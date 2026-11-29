import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/home_summary.dart';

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
    final profile = await profileRepo.current();
    final startDay = profile?.incomeDay ?? 1;
    final window = MonthWindow.fromCustomStart(startDay, DateTime.now());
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
    return HomeSummary.compute(
      incomeMinor: income,
      expenseMinor: expense,
      overallBudgetMinor: budgetMinor,
      window: window,
      now: DateTime.now(),
    );
  }

  yield await compute();
  await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.transactions, db.budgets}))) {
    yield await compute();
  }
}

/// Last 5 entries for the home screen preview.
final recentTxProvider = StreamProvider<List<TxWithRefs>>(
  (ref) => ref.watch(transactionRepoProvider).watchRecent(5),
);
