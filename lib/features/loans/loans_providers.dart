import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../../data/repositories/repositories.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';

/// One loan as the Loans tab renders it.
class LoanCardData {
  final LoanSummary summary;

  /// Progress 0..1 by installments settled.
  double get progress => summary.progressFraction;

  LoanCardData(this.summary);

  Loan get loan => summary.loan;
  int get outstandingMinor => summary.outstandingMinor;
}

/// Everything the Loans tab renders.
class LoansViewData {
  final List<LoanCardData> loans;

  /// Total still owed across active loans.
  final int totalOutstandingMinor;

  /// Sum of the next EMIs across active loans. A broken loan with no
  /// schedule contributes its stored `emiMinor` (never silently zero).
  final int monthlyEmiMinor;

  /// Active loans missing a usable schedule / core terms.
  final int incompleteCount;

  const LoansViewData({
    required this.loans,
    required this.totalOutstandingMinor,
    required this.monthlyEmiMinor,
    this.incompleteCount = 0,
  });

  bool get isEmpty => loans.isEmpty;
}

/// Master stream: recomputes whenever loans, installments or transactions
/// change. One-shot fetches only — `tableUpdates` is the reactivity channel.
final loansViewProvider = StreamProvider<LoansViewData>((ref) {
  final db = ref.watch(dbProvider);
  // Captured before the first await: never touch `ref` after an await —
  // invalidation can dispose the provider mid-flight.
  final loanRepo = ref.read(loanRepoProvider);
  return _loansStream(db, loanRepo);
});

Stream<LoansViewData> _loansStream(
  AppDatabase db,
  LoanRepository loanRepo,
) async* {
  Future<LoansViewData> compute() async {
    final loans = await loanRepo.loansOnce();
    final summaries = await loanRepo.summariesOnce(loans);
    final cards = [for (final s in summaries) LoanCardData(s)];
    final outstanding =
        cards.fold<int>(0, (sum, c) => sum + c.outstandingMinor);
    final active = [
      for (final c in cards)
        if (c.loan.status == LoanStatus.active) c,
    ];
    // Next unpaid EMI; when the schedule is missing (broken loan) fall back
    // to the stored EMI so the monthly outflow never under-reports.
    final monthlyEmi = active.fold<int>(
      0,
      (sum, c) => sum + (c.summary.nextInstallment?.emiMinor ?? c.loan.emiMinor),
    );
    final incomplete = cards.where((c) => c.summary.incomplete).length;
    return LoansViewData(
      loans: cards,
      totalOutstandingMinor: outstanding,
      monthlyEmiMinor: monthlyEmi,
      incompleteCount: incomplete,
    );
  }

  yield await compute();
  await for (final _ in db.tableUpdates(
      TableUpdateQuery.onAllTables({db.loans, db.loanInstallments, db.transactions}))) {
    yield await compute();
  }
}

/// Money lent / borrowed entries, newest first.
final personLedgerProvider = StreamProvider<List<PersonLedgerData>>((ref) {
  final db = ref.watch(dbProvider);
  final query = db.select(db.personLedger)
    ..orderBy([
      (t) => OrderingTerm(expression: t.dateKey, mode: OrderingMode.desc),
    ]);
  return query.watch();
});

/// Everything the loan detail screen renders.
class LoanDetailData {
  final Loan loan;
  final List<LoanInstallment> rows;
  final List<LoanPrepayment> prepayments;
  final int outstandingMinor;
  final int paidCount;
  final int totalCount;

  /// First unpaid row, or null when the loan is fully paid / has no schedule.
  final LoanInstallment? nextInstallment;

  /// No usable schedule or missing core terms. UI must never call this
  /// "All EMIs paid"; it gets the incomplete banner + Fix action instead.
  final bool incomplete;

  const LoanDetailData({
    required this.loan,
    required this.rows,
    required this.prepayments,
    required this.outstandingMinor,
    required this.paidCount,
    required this.totalCount,
    required this.nextInstallment,
    this.incomplete = false,
  });

  double get progress => totalCount == 0 ? 0 : paidCount / totalCount;

  bool get allPaid => !incomplete && totalCount > 0 && paidCount == totalCount;

  /// Principal already settled (EMI principal parts + prepayments).
  int get principalPaidMinor => rows
      .where((r) => r.status == InstallmentStatus.paid)
      .fold<int>(0, (s, r) => s + r.principalPartMinor + r.extraPaidMinor);

  /// Interest already paid across settled EMIs.
  int get interestPaidMinor => rows
      .where((r) => r.status == InstallmentStatus.paid)
      .fold<int>(0, (s, r) => s + r.interestPartMinor);

  /// Interest still scheduled on the remaining plan.
  int get interestRemainingMinor => rows
      .where((r) => r.status != InstallmentStatus.paid)
      .fold<int>(0, (s, r) => s + r.interestPartMinor);

  /// Total interest over the whole life of the loan.
  int get interestTotalMinor => interestPaidMinor + interestRemainingMinor;

  /// What it costs to close today: outstanding principal + one month's
  /// accrued interest + foreclosure charges + GST. Built from the same
  /// breakdown the Payoff-today line itemises.
  PayoffBreakdown get payoffBreakdown => LoanMath.foreclosureBreakdown(
        balanceMinor: outstandingMinor,
        annualRatePct: loan.annualRatePct,
        chargesPct: loan.foreclosureChargesPct,
      );

  int get payoffMinor => payoffBreakdown.totalMinor;

  /// Effective rate for flat loans (the honest reducing-equivalent).
  double get effectiveRatePct => LoanMath.effectiveAnnualRatePct(
        principalMinor: loan.principalMinor,
        annualRatePct: loan.annualRatePct,
        kind: loan.rateKind,
        tenureMonths: loan.tenureMonths,
      );
}

/// Detail stream for one loan — same one-shot pattern as the master stream.
final loanDetailProvider = StreamProvider.autoDispose
    .family<LoanDetailData?, int>((ref, loanId) {
  final db = ref.watch(dbProvider);
  final loanRepo = ref.read(loanRepoProvider);
  return _loanDetailStream(db, loanRepo, loanId);
});

Stream<LoanDetailData?> _loanDetailStream(
  AppDatabase db,
  LoanRepository loanRepo,
  int loanId,
) async* {
  Future<LoanDetailData?> compute() async {
    final loan = await loanRepo.loanById(loanId);
    if (loan == null) return null;
    final rows = await loanRepo.installmentsOnce(loanId);
    final prepayments = await loanRepo.prepaymentsOnce(loanId);
    final paid = [
      for (final r in rows) if (r.status == InstallmentStatus.paid) r,
    ];
    final unpaid = [
      for (final r in rows) if (r.status != InstallmentStatus.paid) r,
    ];
    final settled =
        paid.fold<int>(0, (s, r) => s + r.principalPartMinor + r.extraPaidMinor);
    return LoanDetailData(
      loan: loan,
      rows: rows,
      prepayments: prepayments,
      outstandingMinor: loan.principalMinor - settled,
      paidCount: paid.length,
      totalCount: rows.length,
      nextInstallment: unpaid.isEmpty ? null : unpaid.first,
      incomplete: loanIsIncomplete(loan, rows),
    );
  }

  yield await compute();
  await for (final _ in db.tableUpdates(TableUpdateQuery.onAllTables(
      {db.loans, db.loanInstallments, db.loanPrepayments, db.transactions}))) {
    yield await compute();
  }
}
