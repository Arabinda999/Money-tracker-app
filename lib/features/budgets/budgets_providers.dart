import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../../data/repositories/transaction_repository.dart'
    show CategorySpend, TransactionRepository;
import '../../domain/models/budget_status.dart';
import '../../domain/models/enums.dart';

/// Everything the Budgets screen renders for the current income-day window.
class BudgetsViewData {
  final MonthWindow window;
  final MonthWindow prevWindow;

  /// Overall monthly budget status, or null when none is set.
  final BudgetStatus? overall;

  /// Active per-category envelopes, overall-style statuses included.
  final List<BudgetStatus> envelopes;

  /// Total expenses in the window (includes spend outside envelopes).
  final int spentMinor;

  /// Spend that counts against the headline budget: all spend when an overall
  /// budget exists, otherwise only envelope spend. Keeping this separate from
  /// [spentMinor] stops the ring exceeding 100% while every envelope is fine.
  final int headlineSpentMinor;

  /// Spend in categories that have no envelope (not counted in the ring).
  final int unbudgetedSpentMinor;

  /// Total expenses in the previous window (overall-budget hint chip).
  final int prevSpentMinor;

  /// Headline budget: the overall row when set, else the sum of envelopes.
  /// Uses each row's effective limit (base + rollover) — the same number the
  /// rows and their health labels use.
  final int headlineBudgetMinor;

  /// Rollover carried into this window for the headline budget.
  final int headlineRolloverMinor;

  const BudgetsViewData({
    required this.window,
    required this.prevWindow,
    required this.overall,
    required this.envelopes,
    required this.spentMinor,
    required this.headlineSpentMinor,
    required this.unbudgetedSpentMinor,
    required this.prevSpentMinor,
    required this.headlineBudgetMinor,
    required this.headlineRolloverMinor,
  });

  bool get hasAny => overall != null || envelopes.isNotEmpty;

  /// True when the headline is the sum of envelopes rather than one cap.
  bool get headlineUsesEnvelopes => overall == null && envelopes.isNotEmpty;

  int get overCount =>
      envelopes.where((e) => e.health == BudgetHealth.over).length;

  int get watchCount =>
      envelopes.where((e) => e.health == BudgetHealth.watch).length;

  /// Usage of the headline budget (drives the big ring).
  double get headlineUsage => headlineBudgetMinor > 0
      ? headlineSpentMinor / headlineBudgetMinor
      : 0.0;

  /// Positive when the headline budget has room, negative when overspent.
  int get headlineRemainingMinor => headlineBudgetMinor - headlineSpentMinor;
}

/// Master stream: recomputes whenever transactions or budgets change.
final budgetsViewProvider = StreamProvider<BudgetsViewData>((ref) {
  final db = ref.watch(dbProvider);
  // Captured before the first await: the stream body must never touch `ref`
  // after an await — invalidation can dispose the provider mid-flight.
  final budgetRepo = ref.read(budgetRepoProvider);
  final txRepo = ref.read(transactionRepoProvider);
  final profileRepo = ref.read(profileRepoProvider);
  return _budgetsStream(db, budgetRepo, txRepo, profileRepo);
});

Stream<BudgetsViewData> _budgetsStream(
  AppDatabase db,
  BudgetRepository budgetRepo,
  TransactionRepository txRepo,
  ProfileRepository profileRepo,
) async* {
  Future<BudgetsViewData> compute() async {
    final profile = await profileRepo.current();
    final window =
        MonthWindow.fromCustomStart(profile?.incomeDay ?? 1, DateTime.now());
    final prevWindow = MonthWindow(
      AppDate.addMonths(window.start, -1),
      window.start,
    );

    final rows = await budgetRepo.activeWithCategoriesOnce();
    final spendNow = await txRepo.spendByCategory(window.startKey, window.endKey);
    final spendPrev =
        await txRepo.spendByCategory(prevWindow.startKey, prevWindow.endKey);

    int spentOf(List<CategorySpend> rows, int? catId) {
      if (catId == null) return 0;
      for (final c in rows) {
        if (c.category?.id == catId) return c.totalMinor;
      }
      return 0;
    }

    final windowSpent =
        await txRepo.sumByKind(TxKind.expense, window.startKey, window.endKey);
    final prevSpent = await txRepo.sumByKind(
        TxKind.expense, prevWindow.startKey, prevWindow.endKey);

    BudgetStatus? overall;
    final envelopes = <BudgetStatus>[];
    int envelopeSum = 0;
    int envelopeSpent = 0;
    int envelopeRollover = 0;
    for (final (b, cat) in rows) {
      final isOverall = b.categoryId == null;
      final s = BudgetStatus.compute(
        id: b.id,
        categoryId: b.categoryId,
        categoryName: cat?.name,
        categoryEmoji: cat?.emoji,
        categoryColorValue: cat?.colorValue ?? 0,
        amountMinor: b.amountMinor,
        rolloverEnabled: b.rollover,
        spentMinor: isOverall ? windowSpent : spentOf(spendNow, b.categoryId),
        prevSpentMinor:
            isOverall ? prevSpent : spentOf(spendPrev, b.categoryId),
      );
      if (isOverall) {
        overall = s;
      } else {
        envelopes.add(s);
        envelopeSum += s.effectiveMinor;
        envelopeSpent += s.spentMinor;
        envelopeRollover += s.rolloverMinor;
      }
    }

    return BudgetsViewData(
      window: window,
      prevWindow: prevWindow,
      overall: overall,
      envelopes: envelopes,
      spentMinor: windowSpent,
      headlineSpentMinor: overall != null ? windowSpent : envelopeSpent,
      unbudgetedSpentMinor: math.max(0, windowSpent - envelopeSpent),
      prevSpentMinor: prevSpent,
      headlineBudgetMinor: overall?.effectiveMinor ?? envelopeSum,
      headlineRolloverMinor: overall?.rolloverMinor ?? envelopeRollover,
    );
  }

  yield await compute();
  await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.transactions, db.budgets}))) {
    yield await compute();
  }
}

/// Expense categories snapshot — the envelope picker's options. A one-shot
/// fetch (not a live stream): the editor only needs what exists right now.
final expenseCategoriesProvider = FutureProvider<List<Category>>(
  (ref) => ref
      .watch(categoryRepoProvider)
      .expenseCategoriesOnce(kind: CategoryKind.expense),
);
