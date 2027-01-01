import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';

import '../../core/formatting/app_date.dart';
import '../db/app_database.dart';
import '../../domain/models/card_math.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/loan_math.dart';
import '../../domain/models/reminder_math.dart';
import 'transaction_repository.dart';

class ProfileRepository {
  final AppDatabase db;
  ProfileRepository(this.db);

  Future<Profile?> current() =>
      (db.select(db.profiles)..limit(1)).getSingleOrNull();

  Stream<Profile?> watch() =>
      (db.select(db.profiles)..limit(1)).watchSingleOrNull();

  Future<Profile> create({
    required String name,
    required int monthlyIncomeMinor,
    required int incomeDay,
    required String currency,
  }) {
    return db
        .into(db.profiles)
        .insertReturning(
          ProfilesCompanion.insert(
            name: name,
            monthlyIncomeMinor: Value(monthlyIncomeMinor),
            incomeDay: Value(incomeDay),
            currency: currency,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
  }

  Future<int> update({
    required int id,
    String? name,
    int? monthlyIncomeMinor,
    int? incomeDay,
    String? currency,
  }) {
    return (db.update(db.profiles)..where((p) => p.id.equals(id))).write(
      ProfilesCompanion(
        name: name == null ? const Value.absent() : Value(name),
        monthlyIncomeMinor: monthlyIncomeMinor == null
            ? const Value.absent()
            : Value(monthlyIncomeMinor),
        incomeDay: incomeDay == null ? const Value.absent() : Value(incomeDay),
        currency: currency == null ? const Value.absent() : Value(currency),
      ),
    );
  }

  /// Persist every editable profile field at once (Profile page save).
  Future<int> save(Profile profile) async {
    final updated = await db.update(db.profiles).replace(profile);
    return updated ? 1 : 0;
  }

  /// Create the single profile row if onboarding skipped it.
  Future<Profile> ensure(String name) async {
    final existing = await current();
    if (existing != null) return existing;
    return create(
      name: name,
      monthlyIncomeMinor: 0,
      incomeDay: 1,
      currency: 'INR',
    );
  }
}

class AccountRepository {
  final AppDatabase db;
  AccountRepository(this.db);

  Stream<List<Account>> watchAll() =>
      (db.select(db.accounts)..where((a) => a.isArchived.equals(false)))
          .watch();

  /// One-shot snapshot — used by editors (loan/expense sheets) that only
  /// need what exists right now, without a live subscription.
  Future<List<Account>> accountsOnce() =>
      (db.select(db.accounts)
            ..where((a) => a.isArchived.equals(false))
            ..orderBy([(a) => OrderingTerm.asc(a.sortOrder)]))
          .get();

  Future<int> count() async {
    final c = db.accounts.id.count();
    final q = db.selectOnly(db.accounts)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }

  Future<int> create(AccountsCompanion entry) =>
      db.into(db.accounts).insert(entry);

  /// Everything, including archived rows — for the Manage accounts screen.
  Future<List<Account>> allIncludingArchived() => (db.select(db.accounts)
        ..orderBy([
          (a) => OrderingTerm.asc(a.isArchived),
          (a) => OrderingTerm.asc(a.sortOrder),
          (a) => OrderingTerm.asc(a.id),
        ]))
      .get();

  Stream<List<Account>> watchAllIncludingArchived() => (db.select(db.accounts)
        ..orderBy([
          (a) => OrderingTerm.asc(a.isArchived),
          (a) => OrderingTerm.asc(a.sortOrder),
          (a) => OrderingTerm.asc(a.id),
        ]))
      .watch();

  /// Edit the user-visible name / icon / tone. Omitted fields stay unchanged.
  Future<int> updateDetails(
    int id, {
    String? name,
    String? emoji,
    int? colorValue,
  }) {
    return (db.update(db.accounts)..where((a) => a.id.equals(id))).write(
      AccountsCompanion(
        name: name == null ? const Value.absent() : Value(name),
        emoji: emoji == null ? const Value.absent() : Value(emoji),
        colorValue: colorValue == null ? const Value.absent() : Value(colorValue),
      ),
    );
  }

  /// Archive hides an account from entry pickers while keeping its history.
  /// Unarchive brings it back.
  Future<int> setArchived(int id, bool archived) =>
      (db.update(db.accounts)..where((a) => a.id.equals(id)))
          .write(AccountsCompanion(isArchived: Value(archived)));

  /// Hard-deletes an account only when nothing references it. Used to undo a
  /// "create card + new card account" in one step without touching history.
  Future<bool> deleteIfUnused(int id) async {
    final txCount = db.transactions.id.count();
    final txQ = db.selectOnly(db.transactions)..addColumns([txCount]);
    txQ.where(
      db.transactions.accountId.equals(id) |
          db.transactions.toAccountId.equals(id),
    );
    if (((await txQ.getSingle()).read(txCount) ?? 0) > 0) return false;

    final cardCount = db.creditCards.id.count();
    final cardQ = db.selectOnly(db.creditCards)..addColumns([cardCount]);
    cardQ.where(db.creditCards.accountId.equals(id));
    if (((await cardQ.getSingle()).read(cardCount) ?? 0) > 0) return false;

    final loanCount = db.loans.id.count();
    final loanQ = db.selectOnly(db.loans)..addColumns([loanCount]);
    loanQ.where(db.loans.accountId.equals(id));
    if (((await loanQ.getSingle()).read(loanCount) ?? 0) > 0) return false;

    final ruleCount = db.recurringRules.id.count();
    final ruleQ = db.selectOnly(db.recurringRules)..addColumns([ruleCount]);
    ruleQ.where(db.recurringRules.accountId.equals(id));
    if (((await ruleQ.getSingle()).read(ruleCount) ?? 0) > 0) return false;

    await (db.delete(db.accounts)..where((a) => a.id.equals(id))).go();
    return true;
  }
}

class CategoryRepository {
  final AppDatabase db;
  CategoryRepository(this.db);

  Stream<List<Category>> watchAll({
    CategoryKind? kind,
    bool includeArchived = false,
  }) {
    final q = db.select(db.categories)
      ..orderBy([
        (c) => OrderingTerm.asc(c.sortOrder),
        (c) => OrderingTerm.asc(c.id),
      ]);
    if (!includeArchived) q.where((c) => c.isArchived.equals(false));
    if (kind != null) q.where((c) => c.kind.equalsValue(kind));
    return q.watch();
  }

  /// Snapshot including archived rows — for the Manage categories screen.
  Future<List<Category>> allIncludingArchived({CategoryKind? kind}) async {
    final q = db.select(db.categories)
      ..orderBy([
        (c) => OrderingTerm.asc(c.isArchived),
        (c) => OrderingTerm.asc(c.sortOrder),
        (c) => OrderingTerm.asc(c.id),
      ]);
    if (kind != null) q.where((c) => c.kind.equalsValue(kind));
    return q.get();
  }

  /// One-shot snapshot — used by voice/quick entry fallback when a
  /// live stream would churn.
  Future<List<Category>> categoriesOnce({CategoryKind? kind}) async {
    final q = db.select(db.categories)
      ..where((c) => c.isArchived.equals(false))
      ..orderBy([(c) => OrderingTerm.asc(c.sortOrder)]);
    if (kind != null) q.where((c) => c.kind.equalsValue(kind));
    return q.get();
  }

  /// One-shot variant of [watchAll] — used by the envelope picker, which
  /// only needs a snapshot when the editor opens (and must not leave a live
  /// stream subscription behind).
  Future<List<Category>> expenseCategoriesOnce({CategoryKind? kind}) async {
    return categoriesOnce(kind: kind);
  }

  Future<int> count() async {
    final c = db.categories.id.count();
    final q = db.selectOnly(db.categories)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }

  Future<int> create(CategoriesCompanion entry) =>
      db.into(db.categories).insert(entry);

  /// Edit the user-visible name / icon / tone. Omitted fields stay unchanged.
  Future<int> updateDetails(
    int id, {
    String? name,
    String? emoji,
    int? colorValue,
  }) {
    return (db.update(db.categories)..where((c) => c.id.equals(id))).write(
      CategoriesCompanion(
        name: name == null ? const Value.absent() : Value(name),
        emoji: emoji == null ? const Value.absent() : Value(emoji),
        colorValue: colorValue == null ? const Value.absent() : Value(colorValue),
      ),
    );
  }

  /// Archive hides a category from entry pickers and budget envelopes while
  /// keeping every past transaction intact. Unarchive restores it.
  Future<int> setArchived(int id, bool archived) =>
      (db.update(db.categories)..where((c) => c.id.equals(id)))
          .write(CategoriesCompanion(isArchived: Value(archived)));
}

class BudgetRepository {
  final AppDatabase db;
  BudgetRepository(this.db);

  Future<Budget?> overallActive() {
    final q = db.select(db.budgets)
      ..where((b) => b.isActive.equals(true) & b.categoryId.isNull())
      ..limit(1);
    return q.getSingleOrNull();
  }

  Stream<List<Budget>> watchAll() =>
      (db.select(db.budgets)..where((b) => b.isActive.equals(true))).watch();

  /// Active budgets joined with their category (null for the overall row),
  /// overall first, then envelopes in category sort order.
  ///
  /// A one-shot fetch: the budgets master stream re-runs this on every
  /// `tableUpdates` tick, so a live `watch()` query here would just churn
  /// extra stream subscriptions (and stalls under FakeAsync in widget tests).
  Future<List<(Budget, Category?)>> activeWithCategoriesOnce() async {
    final q = db.select(db.budgets).join([
      leftOuterJoin(
          db.categories, db.categories.id.equalsExp(db.budgets.categoryId)),
    ]);
    q.where(db.budgets.isActive.equals(true));
    q.orderBy([
      OrderingTerm.desc(db.budgets.categoryId.isNull()),
      OrderingTerm.asc(db.categories.sortOrder),
      OrderingTerm.asc(db.budgets.id),
    ]);
    final rows = await q.get();
    return [
      for (final r in rows)
        (r.readTable(db.budgets), r.readTableOrNull(db.categories)),
    ];
  }

  /// Sum of active per-category envelopes — the Home headline falls back to
  /// this when no overall budget is set.
  Future<int> sumActiveEnvelopes() async {
    final sum = db.budgets.amountMinor.sum();
    final q = db.selectOnly(db.budgets)..addColumns([sum]);
    q.where(
        db.budgets.isActive.equals(true) & db.budgets.categoryId.isNotNull());
    return (await q.getSingle()).read(sum) ?? 0;
  }

  /// Creates the budget for [categoryId] (null = overall) or updates the
  /// existing active one — one budget per target, never duplicates.
  Future<void> upsert({
    required int? categoryId,
    required int amountMinor,
    required bool rollover,
  }) async {
    final existing = await (db.select(db.budgets)
          ..where((b) =>
              b.isActive.equals(true) &
              (categoryId == null
                  ? b.categoryId.isNull()
                  : b.categoryId.equals(categoryId))))
        .get();
    if (existing.isNotEmpty) {
      await (db.update(db.budgets)..where((b) => b.id.equals(existing.first.id)))
          .write(BudgetsCompanion(
        amountMinor: Value(amountMinor),
        rollover: Value(rollover),
      ));
      return;
    }
    await db.into(db.budgets).insert(BudgetsCompanion.insert(
          categoryId: Value(categoryId),
          amountMinor: amountMinor,
          rollover: Value(rollover),
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ));
  }

  /// Hard delete — budgets are tiny config rows and no transaction ever
  /// references them, so undo simply re-inserts the same payload.
  Future<void> deleteById(int id) =>
      (db.delete(db.budgets)..where((b) => b.id.equals(id))).go();

  /// Undo for [deleteById]: re-inserts a previously deleted row (new id).
  Future<void> restoreRow(Budget b) =>
      db.into(db.budgets).insert(b.toCompanion(true));
}

/// True when a loan cannot be rendered as a reliable amortization plan:
/// no schedule, or missing tenure / principal / first-EMI date.
///
/// Broken loans must still be viewable, fixable (edit regenerates the
/// schedule) and deletable — never hidden or silently treated as paid.
bool loanIsIncomplete(Loan loan, List<LoanInstallment> rows) {
  if (rows.isEmpty) return true;
  if (loan.principalMinor <= 0 || loan.tenureMonths <= 0) return true;
  if (loan.startDate.trim().isEmpty ||
      DateTime.tryParse(loan.startDate) == null) {
    return true;
  }
  if (loan.dueDay < 1 || loan.dueDay > 31) return true;
  if (rows.first.dueDate.trim().isEmpty ||
      DateTime.tryParse(rows.first.dueDate) == null) {
    return true;
  }
  return false;
}

/// Loan view of one loan + its derived numbers (computed, not stored).
class LoanSummary {
  final Loan loan;

  /// Principal still owed = original − settled principal parts (incl. extra).
  final int outstandingMinor;

  final int paidCount;
  final int totalCount;
  final int paidAmountMinor; // EMI parts + extras actually paid
  final LoanInstallment? nextInstallment; // first unpaid, by seq

  /// No usable schedule, or core terms missing. Never show "All EMIs paid".
  final bool incomplete;

  const LoanSummary({
    required this.loan,
    required this.outstandingMinor,
    required this.paidCount,
    required this.totalCount,
    required this.paidAmountMinor,
    required this.nextInstallment,
    this.incomplete = false,
  });

  double get progressFraction =>
      totalCount == 0 ? 0 : paidCount / totalCount;

  bool get allPaid => !incomplete && totalCount > 0 && paidCount == totalCount;
}

/// Everything needed to undo a soft delete. Captured inside the delete
/// transaction so a failure rolls back with no partial state.
class LoanDeletePayload {
  final Loan loan;
  final List<LoanInstallment> installments;
  final List<LoanPrepayment> prepayments;
  final List<Attachment> attachments;
  final List<Reminder> reminders;
  final List<Transaction> transactions;

  /// True when linked transactions were also removed (soft-deleted).
  final bool transactionsDeleted;
  final int deletedAtMs;

  const LoanDeletePayload({
    required this.loan,
    required this.installments,
    required this.prepayments,
    required this.attachments,
    required this.reminders,
    required this.transactions,
    required this.transactionsDeleted,
    required this.deletedAtMs,
  });

  int get reminderCount => reminders.length;
  int get attachmentCount => attachments.length;
  int get chargeRecordCount => prepayments.length;
  int get transactionCount => transactions.length;
  int get installmentCount => installments.length;
}

class LoanRepository {
  final AppDatabase db;
  LoanRepository(this.db);

  // ---------- reads ----------

  /// All active (non-deleted) loans, newest first.
  Stream<List<Loan>> watchLoans() => (db.select(db.loans)
        ..where((l) => l.deletedAt.isNull())
        ..orderBy([(l) => OrderingTerm.desc(l.createdAt)]))
      .watch();

  /// One-shot fetch for compute cycles (mirrors the budget repository rule:
  /// no live `watch()` queries opened per cycle — `tableUpdates` re-runs it).
  Future<List<Loan>> loansOnce() => (db.select(db.loans)
        ..where((l) => l.deletedAt.isNull())
        ..orderBy([(l) => OrderingTerm.desc(l.createdAt)]))
      .get();

  /// Visible loan by id (null for deleted / missing).
  Future<Loan?> loanById(int id) => (db.select(db.loans)
        ..where((l) => l.id.equals(id) & l.deletedAt.isNull()))
      .getSingleOrNull();

  /// Soft-deleted tombstone lookup (used by purge / diagnostics).
  Future<Loan?> deletedLoanById(int id) => (db.select(db.loans)
        ..where((l) => l.id.equals(id) & l.deletedAt.isNotNull()))
      .getSingleOrNull();

  /// One-shot: a loan's installments in schedule order.
  Future<List<LoanInstallment>> installmentsOnce(int loanId) =>
      (db.select(db.loanInstallments)
            ..where((i) => i.loanId.equals(loanId))
            ..orderBy([(i) => OrderingTerm.asc(i.seq)]))
          .get();

  /// One-shot: prepayment / part-payment history, newest first.
  Future<List<LoanPrepayment>> prepaymentsOnce(int loanId) =>
      (db.select(db.loanPrepayments)
            ..where((p) => p.loanId.equals(loanId))
            ..orderBy([(p) => OrderingTerm.desc(p.createdAt)]))
          .get();

  /// Derived numbers for every loan in one pass (one query per table).
  Future<List<LoanSummary>> summariesOnce(List<Loan> loans) async {
    final out = <LoanSummary>[];
    for (final loan in loans) {
      out.add(await summaryOnce(loan));
    }
    return out;
  }

  Future<LoanSummary> summaryOnce(Loan loan) async {
    final rows = await installmentsOnce(loan.id);
    final paid = [for (final r in rows) if (r.status == InstallmentStatus.paid) r];
    final unpaid = [for (final r in rows) if (r.status != InstallmentStatus.paid) r];
    final settledPrincipal =
        paid.fold<int>(0, (s, r) => s + r.principalPartMinor + r.extraPaidMinor);
    final paidAmount =
        paid.fold<int>(0, (s, r) => s + r.emiMinor + r.extraPaidMinor);
    return LoanSummary(
      loan: loan,
      outstandingMinor: loan.principalMinor - settledPrincipal,
      paidCount: paid.length,
      totalCount: rows.length,
      paidAmountMinor: paidAmount,
      nextInstallment: unpaid.isEmpty ? null : unpaid.first,
      incomplete: loanIsIncomplete(loan, rows),
    );
  }

  // ---------- writes ----------

  /// Creates a loan, auto-computes the EMI and writes the full schedule.
  /// Returns the loan id.
  Future<int> createLoan({
    required String name,
    required LoanType type,
    required int principalMinor,
    required double annualRatePct,
    required RateKind rateKind,
    required int tenureMonths,
    required DateTime startDate,
    required int dueDay,
    int? accountId,
    String? notes,
    bool isDemo = false,
    int upfrontChargesMinor = 0,
    int upfrontGstMinor = 0,
    double foreclosureChargesPct = 0,
    int minPrepayMinor = 0,
  }) async {
    final emi = LoanMath.emiMinor(
      principalMinor: principalMinor,
      annualRatePct: annualRatePct,
      kind: rateKind,
      tenureMonths: tenureMonths,
    );
    final id = await db.into(db.loans).insert(LoansCompanion.insert(
          name: name,
          type: type,
          principalMinor: principalMinor,
          annualRatePct: Value(annualRatePct),
          rateKind: Value(rateKind),
          tenureMonths: tenureMonths,
          emiMinor: Value(emi),
          startDate: AppDateKeys.of(startDate),
          dueDay: Value(dueDay),
          accountId: Value(accountId),
          notes: Value(notes),
          isDemo: Value(isDemo),
          upfrontChargesMinor: Value(upfrontChargesMinor),
          upfrontGstMinor: Value(upfrontGstMinor),
          foreclosureChargesPct: Value(foreclosureChargesPct),
          minPrepayMinor: Value(minPrepayMinor),
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ));
    final loan = await loanById(id);
    await _writeSchedule(loan!, _firstDue(startDate, dueDay));
    return id;
  }

  /// Edits a loan and regenerates every unpaid installment from the first
  /// unpaid one (settled history is preserved as-is). The EMI is recomputed
  /// from the **outstanding balance over the remaining months**, so the
  /// schedule always lands within tenure. Returns the new EMI.
  Future<int> updateLoan(
    Loan loan, {
    required String name,
    required LoanType type,
    required int principalMinor,
    required double annualRatePct,
    required RateKind rateKind,
    required int tenureMonths,
    required DateTime startDate,
    required int dueDay,
    int? accountId,
    String? notes,
    int? upfrontChargesMinor,
    int? upfrontGstMinor,
    double? foreclosureChargesPct,
    int? minPrepayMinor,
  }) async {
    final rows = await installmentsOnce(loan.id);
    final unpaid = [
      for (final r in rows) if (r.status != InstallmentStatus.paid) r,
    ];
    final broken = rows.isEmpty;
    final paidCount = rows.length - unpaid.length;
    final outstanding = principalMinor - _settledPrincipalMinor(rows);
    final remaining = tenureMonths - paidCount;
    final emi = rows.isNotEmpty && unpaid.isEmpty
        ? loan.emiMinor // everything settled — keep the historical EMI
        : LoanMath.emiMinor(
            principalMinor: outstanding,
            annualRatePct: annualRatePct,
            kind: rateKind,
            tenureMonths: remaining > 0 ? remaining : 1,
          );
    await (db.update(db.loans)..where((l) => l.id.equals(loan.id))).write(
      LoansCompanion(
        name: Value(name),
        type: Value(type),
        principalMinor: Value(principalMinor),
        annualRatePct: Value(annualRatePct),
        rateKind: Value(rateKind),
        tenureMonths: Value(tenureMonths),
        emiMinor: Value(emi),
        startDate: Value(AppDateKeys.of(startDate)),
        dueDay: Value(dueDay),
        accountId: Value(accountId),
        notes: Value(notes),
        upfrontChargesMinor: upfrontChargesMinor != null
            ? Value(upfrontChargesMinor)
            : const Value.absent(),
        upfrontGstMinor: upfrontGstMinor != null
            ? Value(upfrontGstMinor)
            : const Value.absent(),
        foreclosureChargesPct: foreclosureChargesPct != null
            ? Value(foreclosureChargesPct)
            : const Value.absent(),
        minPrepayMinor: minPrepayMinor != null
            ? Value(minPrepayMinor)
            : const Value.absent(),
      ),
    );
    if (unpaid.isEmpty && !broken) return emi; // fully paid, nothing to regen

    final updated = (await loanById(loan.id))!;
    if (broken) {
      // Repair path: a loan with no schedule at all (e.g. a broken import).
      // Rebuild the whole plan from the freshly saved terms.
      if (outstanding <= 0) {
        await _closeIfSettled(updated);
        return emi;
      }
      await _writeSchedule(updated, _firstDue(startDate, dueDay),
          startSeq: 1, balanceMinor: outstanding);
      return emi;
    }
    final first = unpaid.first;
    // Drop the whole unpaid tail (including any planned prepayment on the
    // first unpaid row) and rebuild it from the new terms.
    await (db.delete(db.loanInstallments)
          ..where((i) =>
              i.loanId.equals(loan.id) & i.seq.isBiggerOrEqualValue(first.seq)))
        .go();
    if (outstanding <= 0) {
      await _closeIfSettled(updated);
      return emi;
    }
    final firstDue = first.seq == 1
        ? _firstDue(startDate, dueDay)
        : _nextDue(DateTime.parse(first.dueDate), dueDay);
    await _writeSchedule(updated, firstDue,
        startSeq: first.seq,
        balanceMinor: outstanding,
        flatPrincipalMinor: outstanding,
        flatTenureMonths: remaining > 0 ? remaining : 1);
    return emi;
  }

  /// Marks an installment paid (today), optionally with an extra prepayment
  /// on top of the EMI, and records an expense transaction when the loan has
  /// an account. The unpaid tail is regenerated so the schedule stays exact.
  Future<void> markPaid(
    int loanId,
    int seq, {
    int extraMinor = 0,
    bool isDemo = false,
  }) async {
    final loan = await loanById(loanId);
    if (loan == null) return;
    final rows = await installmentsOnce(loanId);
    final row = rows.where((r) => r.seq == seq).firstOrNull;
    if (row == null || row.status == InstallmentStatus.paid) return;
    final now = DateTime.now();

    await (db.update(db.loanInstallments)
          ..where((i) => i.id.equals(row.id)))
        .write(LoanInstallmentsCompanion(
      status: Value(InstallmentStatus.paid),
      paidOn: Value(AppDateKeys.of(now)),
      extraPaidMinor: Value(row.extraPaidMinor + extraMinor),
    ));

    // The expense side of the EMI — only when the loan is tied to an account
    // (a friend loan tracked informally has none). Any prepayment already
    // sitting on this row was expensed when it was applied, so it is not
    // charged again here; only a directly-supplied extra is added.
    if (loan.accountId != null) {
      final amount = row.emiMinor + extraMinor;
      final categoryId = await _emiCategoryId();
      final txRepo = TransactionRepository(db);
      await txRepo.insert(TransactionsCompanion.insert(
        kind: TxKind.expense,
        amountMinor: amount,
        categoryId: Value(categoryId),
        accountId: loan.accountId!,
        dateKey: AppDateKeys.of(now),
        occurredAt: now.millisecondsSinceEpoch,
        note: Value('${loan.name} EMI #$seq'),
        currency: 'INR',
        loanId: Value(loan.id),
        isDemo: Value(isDemo),
        createdAt: now.millisecondsSinceEpoch,
        updatedAt: now.millisecondsSinceEpoch,
      ));
    }

    // Rebuild the tail beyond this row so the balance still lands on zero.
    final settled = _settledPrincipalMinor(rows) +
        row.principalPartMinor +
        row.extraPaidMinor +
        extraMinor;
    final outstanding = loan.principalMinor - settled;
    await (db.delete(db.loanInstallments)
          ..where((i) =>
              i.loanId.equals(loanId) & i.seq.isBiggerThanValue(seq)))
        .go();
    if (outstanding > 0) {
      await _writeSchedule(
        loan,
        _nextDue(DateTime.parse(row.dueDate), loan.dueDay),
        startSeq: seq + 1,
        balanceMinor: outstanding,
      );
    } else {
      await (db.update(db.loans)..where((l) => l.id.equals(loanId)))
          .write(LoansCompanion(status: Value(LoanStatus.closed)));
    }
  }

  /// Commits a prepayment against the **next unpaid** installment without
  /// settling it. Writes a prepayment record, regenerates the tail and (when
  /// the loan is tied to an account) books an expense for the extra + charges.
  ///
  /// [mode] is [PrepayMode.reduceTenure] by default (EMI unchanged, loan ends
  /// sooner); [PrepayMode.reduceEmi] keeps the tenure and lowers the EMI.
  Future<void> applyPrepay(
    int loanId,
    int extraMinor, {
    PrepayMode mode = PrepayMode.reduceTenure,
    double chargesPct = 0,
    double gstPct = 18,
    int minPrepayMinor = 0,
    String? note,
    bool isDemo = false,
  }) async {
    if (extraMinor <= 0 || extraMinor < minPrepayMinor) return;
    final loan = await loanById(loanId);
    if (loan == null) return;
    final rows = await installmentsOnce(loanId);
    final unpaid = [
      for (final r in rows) if (r.status != InstallmentStatus.paid) r,
    ];
    if (unpaid.isEmpty) return;
    final next = unpaid.first;
    final outstanding = loan.principalMinor - _settledPrincipalMinor(rows);
    final preview = LoanMath.prepay(
      balanceMinor: outstanding,
      annualRatePct: loan.annualRatePct,
      kind: loan.rateKind,
      emiMinor: loan.emiMinor,
      firstDue: DateTime.parse(next.dueDate),
      extraMinor: extraMinor,
      flatPrincipalMinor: loan.principalMinor,
      tenureMonths: loan.tenureMonths,
      dueDay: loan.dueDay,
      mode: mode,
      chargesPct: chargesPct,
      gstPct: gstPct,
      minPrepayMinor: minPrepayMinor,
    );
    final now = DateTime.now();
    final newBalance = preview.newOutstandingMinor;

    // Record the extra on the current row and (for reduce-EMI) the new EMI.
    await (db.update(db.loanInstallments)..where((i) => i.id.equals(next.id)))
        .write(LoanInstallmentsCompanion(
      extraPaidMinor: Value(next.extraPaidMinor + extraMinor),
    ));
    if (mode == PrepayMode.reduceEmi) {
      await (db.update(db.loans)..where((l) => l.id.equals(loanId)))
          .write(LoansCompanion(emiMinor: Value(preview.newEmiMinor)));
    }

    // Regenerate the tail from the reduced balance.
    await (db.delete(db.loanInstallments)
          ..where((i) =>
              i.loanId.equals(loanId) & i.seq.isBiggerThanValue(next.seq)))
        .go();
    if (newBalance > 0) {
      final updated = (await loanById(loanId))!;
      await _writeSchedule(
        updated,
        _nextDue(DateTime.parse(next.dueDate), loan.dueDay),
        startSeq: next.seq + 1,
        balanceMinor: newBalance,
        flatPrincipalMinor: loan.principalMinor,
        flatTenureMonths: loan.tenureMonths,
      );
    }

    // Audit trail + the cash leaving the bank today.
    await db.into(db.loanPrepayments).insert(
          LoanPrepaymentsCompanion.insert(
            loanId: loanId,
            dateKey: AppDateKeys.of(now),
            amountMinor: extraMinor,
            chargesMinor: Value(preview.chargesMinor),
            gstMinor: Value(preview.gstMinor),
            mode: mode,
            note: Value(note),
            isDemo: Value(isDemo),
            createdAt: now.millisecondsSinceEpoch,
          ),
        );
    if (loan.accountId != null) {
      final categoryId = await _emiCategoryId();
      final amount = extraMinor + preview.chargesMinor + preview.gstMinor;
      await TransactionRepository(db).insert(TransactionsCompanion.insert(
        kind: TxKind.expense,
        amountMinor: amount,
        categoryId: Value(categoryId),
        accountId: loan.accountId!,
        dateKey: AppDateKeys.of(now),
        occurredAt: now.millisecondsSinceEpoch,
        note: Value('${loan.name} prepayment'),
        currency: 'INR',
        loanId: Value(loan.id),
        isDemo: Value(isDemo),
        createdAt: now.millisecondsSinceEpoch,
        updatedAt: now.millisecondsSinceEpoch,
      ));
    }
  }

  /// Reverses [markPaid]: deletes the EMI's expense, marks the row unpaid and
  /// rebuilds the tail from the outstanding balance before that payment.
  Future<void> undoMarkPaid(int loanId, int seq) async {
    final loan = await loanById(loanId);
    if (loan == null) return;
    final rows = await installmentsOnce(loanId);
    final row = rows.where((r) => r.seq == seq).firstOrNull;
    if (row == null || row.status != InstallmentStatus.paid) return;

    await (db.delete(db.transactions)
          ..where((t) =>
              t.loanId.equals(loanId) &
              t.note.equals('${loan.name} EMI #$seq')))
        .go();
    await (db.update(db.loanInstallments)..where((i) => i.id.equals(row.id)))
        .write(const LoanInstallmentsCompanion(
      status: Value(InstallmentStatus.upcoming),
      paidOn: Value(null),
    ));

    final settled = _settledPrincipalMinor(
      [for (final r in rows) if (r.seq != seq) r],
    );
    // The tail starts *after* this row: subtract the row's own principal (and
    // any extra already recorded on it) from the balance before the payment.
    final outstanding = loan.principalMinor -
        settled -
        row.principalPartMinor -
        row.extraPaidMinor;
    await (db.delete(db.loanInstallments)
          ..where((i) =>
              i.loanId.equals(loanId) & i.seq.isBiggerThanValue(seq)))
        .go();
    if (outstanding > 0) {
      await _writeSchedule(
        loan,
        _nextDue(DateTime.parse(row.dueDate), loan.dueDay),
        startSeq: seq + 1,
        balanceMinor: outstanding,
      );
    }
    await (db.update(db.loans)..where((l) => l.id.equals(loanId)))
        .write(const LoansCompanion(status: Value(LoanStatus.active)));
  }

  /// Soft-deletes a loan and cascades inside ONE database transaction.
  ///
  /// Removes the schedule, prepayment/charge records, encrypted document
  /// rows and reminders linked to this loan. Linked transactions are either
  /// kept in history (their `loanId` stamp is cleared, default) or
  /// soft-deleted too. The loan row itself stays as a `deleted_at` tombstone
  /// so Undo can restore it (and sync can carry the tombstone).
  ///
  /// Any failure rolls the whole transaction back — never a half-deleted
  /// loan. Attachment files are handled by the caller after this commits.
  Future<LoanDeletePayload?> deleteLoan(
    int id, {
    bool deleteLinkedTransactions = false,
    DateTime? now,
  }) {
    final deletedAt = (now ?? DateTime.now()).millisecondsSinceEpoch;
    return db.transaction(() async {
      final loan = await loanById(id);
      if (loan == null) return null;

      final installments = await installmentsOnce(id);
      final prepayments = await prepaymentsOnce(id);
      final attachments = await (db.select(db.attachments)
            ..where((a) => a.loanId.equals(id)))
          .get();
      final reminders = await (db.select(db.reminders)
            ..where((r) => r.linkType.equals('loan') & r.linkId.equals(id)))
          .get();
      final txs = await (db.select(db.transactions)
            ..where((t) => t.loanId.equals(id) & t.deletedAt.isNull()))
          .get();

      // Keep the file paths in Prefs so a crash before the trash-file rename
      // (or before purge) can still clean up every encrypted blob.
      await db.into(db.prefs).insertOnConflictUpdate(
            PrefsCompanion.insert(
              key: 'loan_trash_$id',
              value: jsonEncode({
                'deletedAt': deletedAt,
                'files': [for (final a in attachments) a.filePath],
              }),
            ),
          );

      // Tombstone the loan first: every read filters deleted_at IS NULL.
      await (db.update(db.loans)..where((l) => l.id.equals(id))).write(
        LoansCompanion(deletedAt: Value(deletedAt)),
      );

      await (db.delete(db.loanInstallments)
            ..where((i) => i.loanId.equals(id)))
          .go();
      await (db.delete(db.loanPrepayments)
            ..where((p) => p.loanId.equals(id)))
          .go();
      await (db.delete(db.attachments)..where((a) => a.loanId.equals(id)))
          .go();
      await (db.delete(db.reminders)
            ..where((r) => r.linkType.equals('loan') & r.linkId.equals(id)))
          .go();

      if (deleteLinkedTransactions) {
        await (db.update(db.transactions)
              ..where((t) => t.loanId.equals(id) & t.deletedAt.isNull()))
            .write(TransactionsCompanion(
          deletedAt: Value(deletedAt),
          updatedAt: Value(deletedAt),
        ));
      } else {
        await (db.update(db.transactions)
              ..where((t) => t.loanId.equals(id) & t.deletedAt.isNull()))
            .write(TransactionsCompanion(
          loanId: const Value(null),
          updatedAt: Value(deletedAt),
        ));
      }

      return LoanDeletePayload(
        loan: loan,
        installments: installments,
        prepayments: prepayments,
        attachments: attachments,
        reminders: reminders,
        transactions: txs,
        transactionsDeleted: deleteLinkedTransactions,
        deletedAtMs: deletedAt,
      );
    });
  }

  /// Undo for [deleteLoan]. Restores the same loan row (clears the
  /// tombstone), then puts every child row and transaction link back inside
  /// one transaction. Safe to call only while the tombstone still exists.
  Future<bool> restoreLoan(LoanDeletePayload payload) {
    return db.transaction(() async {
      final loan = payload.loan;
      final tombstone = await deletedLoanById(loan.id);
      if (tombstone == null) return false;

      await (db.update(db.loans)..where((l) => l.id.equals(loan.id))).write(
        const LoansCompanion(deletedAt: Value(null)),
      );
      // Nothing below should exist after a clean delete; clear defensively so
      // a retried undo cannot create duplicate schedule rows.
      await (db.delete(db.loanInstallments)
            ..where((i) => i.loanId.equals(loan.id)))
          .go();
      await (db.delete(db.loanPrepayments)
            ..where((p) => p.loanId.equals(loan.id)))
          .go();

      for (final r in payload.installments) {
        await db.into(db.loanInstallments).insert(
              LoanInstallmentsCompanion.insert(
                loanId: loan.id,
                seq: r.seq,
                dueDate: r.dueDate,
                emiMinor: r.emiMinor,
                principalPartMinor: r.principalPartMinor,
                interestPartMinor: r.interestPartMinor,
                extraPaidMinor: Value(r.extraPaidMinor),
                status: Value(r.status),
                paidOn: Value(r.paidOn),
                isDemo: Value(r.isDemo),
              ),
            );
      }
      for (final p in payload.prepayments) {
        await db.into(db.loanPrepayments).insert(
              LoanPrepaymentsCompanion.insert(
                loanId: loan.id,
                dateKey: p.dateKey,
                amountMinor: p.amountMinor,
                chargesMinor: Value(p.chargesMinor),
                gstMinor: Value(p.gstMinor),
                mode: p.mode,
                note: Value(p.note),
                isDemo: Value(p.isDemo),
                createdAt: p.createdAt,
              ),
            );
      }
      for (final a in payload.attachments) {
        await db.into(db.attachments).insert(
              AttachmentsCompanion.insert(
                transactionId: Value(a.transactionId),
                loanId: Value(loan.id),
                goalId: Value(a.goalId),
                assetId: Value(a.assetId),
                filePath: a.filePath,
                kind: Value(a.kind),
                label: Value(a.label),
                mimeType: Value(a.mimeType),
                byteSize: Value(a.byteSize),
                createdAt: a.createdAt,
              ),
            );
      }
      for (final r in payload.reminders) {
        await db
            .into(db.reminders)
            .insert(r.toCompanion(true), mode: InsertMode.insertOrReplace);
      }
      for (final t in payload.transactions) {
        await (db.update(db.transactions)..where((x) => x.id.equals(t.id)))
            .write(TransactionsCompanion(
          loanId: Value(loan.id),
          deletedAt: const Value(null),
          updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
        ));
      }
      await (db.delete(db.prefs)..where((p) => p.key.equals('loan_trash_${loan.id}')))
          .go();
      return true;
    });
  }

  /// Permanently removes one soft-deleted tombstone (after the 8-second undo
  /// window closes or the user dismisses the snackbar). Returns true when a
  /// row was purged. Never touches a visible loan.
  Future<bool> purgeDeletedLoan(int id) async {
    final n = await (db.delete(db.loans)
          ..where((l) => l.id.equals(id) & l.deletedAt.isNotNull()))
        .go();
    return n > 0;
  }

  /// Purges tombstones older than [olderThan] (default 30 days) and returns
  /// their ids so the caller can remove any quarantined attachment files.
  Future<List<int>> purgeDeletedLoans({
    Duration olderThan = const Duration(days: 30),
    DateTime? now,
  }) {
    return db.transaction(() async {
      final cutoff =
          (now ?? DateTime.now()).subtract(olderThan).millisecondsSinceEpoch;
      final old = await (db.select(db.loans)
            ..where((l) => l.deletedAt.isNotNull() & l.deletedAt.isSmallerOrEqualValue(cutoff)))
          .get();
      final ids = <int>[];
      for (final l in old) {
        final n = await (db.delete(db.loans)
              ..where((x) => x.id.equals(l.id) & x.deletedAt.isNotNull()))
            .go();
        if (n > 0) ids.add(l.id);
      }
      return ids;
    });
  }

  /// Reads the trash manifest stored at delete time (paths of encrypted
  /// attachment files that were moved aside).
  Future<List<String>> trashedFilesFor(int loanId) async {
    final row = await (db.select(db.prefs)
          ..where((p) => p.key.equals('loan_trash_$loanId')))
        .getSingleOrNull();
    if (row == null) return const [];
    try {
      final map = jsonDecode(row.value) as Map<String, dynamic>;
      return [for (final f in (map['files'] as List? ?? const [])) '$f'];
    } catch (_) {
      return const [];
    }
  }

  /// Removes a trash manifest once its files are gone.
  Future<void> clearTrashManifest(int loanId) =>
      (db.delete(db.prefs)..where((p) => p.key.equals('loan_trash_$loanId')))
          .go();

  // ---------- internals ----------

  int _settledPrincipalMinor(List<LoanInstallment> rows) =>
      rows
          .where((r) => r.status == InstallmentStatus.paid)
          .fold<int>(0, (s, r) => s + r.principalPartMinor + r.extraPaidMinor);

  /// The due date of the first EMI: the [dueDay] of the month **after** the
  /// loan start month (a loan taken mid-month bills next month).
  DateTime _firstDue(DateTime startDate, int dueDay) {
    final next = AppDate.addMonths(
        DateTime(startDate.year, startDate.month, 1), 1);
    return DateTime(
        next.year, next.month, dueDay.clamp(1, AppDate.daysInMonth(next.year, next.month)));
  }

  /// The next due date keeping the loan's [dueDay], clamped to short months.
  DateTime _nextDue(DateTime current, int dueDay) {
    final next = AppDate.addMonths(DateTime(current.year, current.month, 1), 1);
    return DateTime(
        next.year, next.month, dueDay.clamp(1, AppDate.daysInMonth(next.year, next.month)));
  }

  /// Writes the amortization rows starting at [startSeq] for [balanceMinor].
  /// For flat loans the monthly interest comes from [flatPrincipalMinor] over
  /// [flatTenureMonths] (defaults to the loan's own terms — a prepayment
  /// shortens the tail without re-charging interest; a term edit re-computes).
  Future<void> _writeSchedule(
    Loan loan,
    DateTime firstDue, {
    int startSeq = 1,
    int? balanceMinor,
    int? flatPrincipalMinor,
    int? flatTenureMonths,
  }) async {
    final rows = LoanMath.schedule(
      balanceMinor: balanceMinor ?? loan.principalMinor,
      annualRatePct: loan.annualRatePct,
      kind: loan.rateKind,
      emiMinor: loan.emiMinor,
      firstDue: firstDue,
      flatPrincipalMinor: flatPrincipalMinor ?? loan.principalMinor,
      tenureMonths: flatTenureMonths ?? loan.tenureMonths,
      dueDay: loan.dueDay,
      // Force the final row to zero the balance at the advertised tenure
      // (counted from the start of this tail, not the original loan).
      finalSeq: (loan.tenureMonths - (startSeq - 1)).clamp(1, 600),
    );
    var seq = startSeq;
    for (final r in rows) {
      await db.into(db.loanInstallments).insert(
            LoanInstallmentsCompanion.insert(
              loanId: loan.id,
              seq: seq,
              dueDate: AppDateKeys.of(r.due),
              emiMinor: r.emiMinor,
              principalPartMinor: r.principalPartMinor,
              interestPartMinor: r.interestPartMinor,
              isDemo: Value(loan.isDemo),
            ),
          );
      seq++;
    }
  }

  Future<void> _closeIfSettled(Loan loan) async {
    final rows = await installmentsOnce(loan.id);
    if (rows.isNotEmpty &&
        rows.every((r) => r.status == InstallmentStatus.paid)) {
      await (db.update(db.loans)..where((l) => l.id.equals(loan.id)))
          .write(LoansCompanion(status: Value(LoanStatus.closed)));
    }
  }

  /// The expense category for EMI payments ("EMI & Loans"), or null when the
  /// user deleted it (transaction lands uncategorised instead).
  Future<int?> _emiCategoryId() async {
    final q = db.select(db.categories)
      ..where((c) =>
          c.name.equals('EMI & Loans') &
          c.kind.equalsValue(CategoryKind.expense) &
          c.isArchived.equals(false))
      ..limit(1);
    return (await q.getSingleOrNull())?.id;
  }
}

/// Derived, never-stored numbers for one credit card.
class CardSummary {
  final CreditCard card;

  /// Amount owed = card-account expenses − (income + bill payments in).
  final int owedMinor;

  final int limitMinor;

  /// Spends in the open cycle (since the last statement date).
  final int currentCycleSpendMinor;

  /// Open cycle: the day after the last statement, through the next one.
  final String cycleStartKey;
  final String nextStatementKey;

  /// Oldest unsettled statement (the bill to pay), or null when up to date.
  final CardStatement? openBill;

  /// Most recent materialized statement, or null on a brand-new card.
  final CardStatement? lastStatement;

  const CardSummary({
    required this.card,
    required this.owedMinor,
    required this.limitMinor,
    required this.currentCycleSpendMinor,
    required this.cycleStartKey,
    required this.nextStatementKey,
    required this.openBill,
    required this.lastStatement,
  });

  double get utilization =>
      limitMinor <= 0 ? 0 : (owedMinor / limitMinor).clamp(0.0, 1.0);
}

class CardRepository {
  final AppDatabase db;
  CardRepository(this.db);

  // ---------- reads ----------

  Future<List<CreditCard>> cardsOnce() =>
      (db.select(db.creditCards)
            ..where((c) => c.isArchived.equals(false))
            ..orderBy([(c) => OrderingTerm.desc(c.createdAt)]))
          .get();

  Future<CreditCard?> cardById(int id) =>
      (db.select(db.creditCards)..where((c) => c.id.equals(id)))
          .getSingleOrNull();

  /// A card's statements oldest-first (one-shot, mirrors the loan rule).
  Future<List<CardStatement>> statementsOnce(int cardId) =>
      (db.select(db.cardStatements)
            ..where((s) => s.cardId.equals(cardId))
            ..orderBy([(s) => OrderingTerm.asc(s.cycleStart)]))
          .get();

  /// Amount owed on a card account: expenses increase it, income (refunds)
  /// and transfers *into* the card (bill payments) reduce it. Transfers
  /// out of the card (rare) increase it.
  Future<int> owedOnce(int accountId) async {
    final rows = await (db.select(db.transactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              (t.accountId.equals(accountId) |
                  t.toAccountId.equals(accountId))))
        .get();
    var owed = 0;
    for (final t in rows) {
      switch (t.kind) {
        case TxKind.expense:
          if (t.accountId == accountId) owed += t.amountMinor;
        case TxKind.income:
          if (t.accountId == accountId) owed -= t.amountMinor;
        case TxKind.transfer:
          if (t.toAccountId == accountId) {
            owed -= t.amountMinor; // bill payment in
          } else if (t.accountId == accountId) {
            owed += t.amountMinor; // money out of the card
          }
      }
    }
    return owed;
  }

  /// Σ expenses on an account in [startKey, endKey).
  Future<int> spentInWindowOnce(
      int accountId, String startKey, String endKey) async {
    final sum = db.transactions.amountMinor.sum();
    final q = db.selectOnly(db.transactions)..addColumns([sum]);
    q.where(db.transactions.deletedAt.isNull() &
        db.transactions.kind.equalsValue(TxKind.expense) &
        db.transactions.accountId.equals(accountId) &
        db.transactions.dateKey.isBiggerOrEqualValue(startKey) &
        db.transactions.dateKey.isSmallerThanValue(endKey));
    return (await q.getSingle()).read(sum) ?? 0;
  }

  /// Σ income (refunds/cashback) on an account in [startKey, endKey).
  Future<int> incomeInWindowOnce(
      int accountId, String startKey, String endKey) async {
    final sum = db.transactions.amountMinor.sum();
    final q = db.selectOnly(db.transactions)..addColumns([sum]);
    q.where(db.transactions.deletedAt.isNull() &
        db.transactions.kind.equalsValue(TxKind.income) &
        db.transactions.accountId.equals(accountId) &
        db.transactions.dateKey.isBiggerOrEqualValue(startKey) &
        db.transactions.dateKey.isSmallerThanValue(endKey));
    return (await q.getSingle()).read(sum) ?? 0;
  }

  /// Σ bill payments (transfers into the card) from [startKey] onwards —
  /// the window stays open so late payments still settle the bill.
  Future<List<Transaction>> paymentsSinceOnce(
      int accountId, String startKey) async {
    return (db.select(db.transactions)
          ..where((t) =>
              t.deletedAt.isNull() &
              t.kind.equalsValue(TxKind.transfer) &
              t.toAccountId.equals(accountId) &
              t.dateKey.isBiggerOrEqualValue(startKey))
          ..orderBy([(t) => OrderingTerm.asc(t.dateKey)]))
        .get();
  }

  /// Transactions on the card account within [startKey, endKey), newest
  /// first, with their category — the detail screen's cycle list.
  Future<List<(Transaction, Category?)>> txnsInWindowOnce(
      int accountId, String startKey, String endKey) async {
    final q = db.select(db.transactions).join([
      leftOuterJoin(
          db.categories, db.categories.id.equalsExp(db.transactions.categoryId)),
    ]);
    q.where(db.transactions.deletedAt.isNull() &
        db.transactions.dateKey.isBiggerOrEqualValue(startKey) &
        db.transactions.dateKey.isSmallerThanValue(endKey) &
        (db.transactions.accountId.equals(accountId) |
            db.transactions.toAccountId.equals(accountId)));
    q.orderBy([OrderingTerm.desc(db.transactions.occurredAt)]);
    final rows = await q.get();
    return [
      for (final r in rows)
        (r.readTable(db.transactions), r.readTableOrNull(db.categories)),
    ];
  }

  /// Derived numbers for one card (statements must be refreshed first).
  Future<CardSummary> summaryOnce(CreditCard card) async {
    final now = AppDate.civil(DateTime.now());
    final lastStmt =
        CardMath.lastStatementDate(now, card.statementDay);
    final cycleStart = lastStmt.add(const Duration(days: 1));
    final nextStmt = CardMath.nextStatementDate(now, card.statementDay);
    final owed = await owedOnce(card.accountId);
    final spend = await spentInWindowOnce(
        card.accountId, AppDateKeys.of(cycleStart), AppDateKeys.of(nextStmt));
    final rows = await statementsOnce(card.id);
    final unpaid = [for (final r in rows) if (!r.isPaid) r];
    return CardSummary(
      card: card,
      owedMinor: owed,
      limitMinor: card.limitMinor,
      currentCycleSpendMinor: spend,
      cycleStartKey: AppDateKeys.of(cycleStart),
      nextStatementKey: AppDateKeys.of(nextStmt),
      openBill: unpaid.isEmpty ? null : unpaid.first,
      lastStatement: rows.isEmpty ? null : rows.last,
    );
  }

  // ---------- writes ----------

  /// Creates a card. [createdAt] lets the demo dataset backdate the row so
  /// statement history exists on first open.
  Future<int> createCard({
    required String nickname,
    required String bank,
    required String last4,
    required int limitMinor,
    required int statementDay,
    required int dueDay,
    required int accountId,
    int annualFeeMinor = 0,
    String? feeRenewalDate,
    bool isDemo = false,
    DateTime? createdAt,
  }) {
    return db.into(db.creditCards).insert(CreditCardsCompanion.insert(
          nickname: nickname,
          bank: bank,
          last4: last4,
          limitMinor: Value(limitMinor),
          statementDay: statementDay.clamp(1, 28),
          dueDay: dueDay.clamp(1, 28),
          accountId: accountId,
          annualFeeMinor: Value(annualFeeMinor),
          feeRenewalDate: feeRenewalDate != null ? Value(feeRenewalDate) : const Value.absent(),
          isDemo: Value(isDemo),
          createdAt: (createdAt ?? DateTime.now()).millisecondsSinceEpoch,
        ));
  }

  Future<void> updateCard(
    CreditCard card, {
    required String nickname,
    required String bank,
    required String last4,
    required int limitMinor,
    required int statementDay,
    required int dueDay,
    required int accountId,
    int annualFeeMinor = 0,
    String? feeRenewalDate,
  }) async {
    await (db.update(db.creditCards)..where((c) => c.id.equals(card.id)))
        .write(CreditCardsCompanion(
      nickname: Value(nickname),
      bank: Value(bank),
      last4: Value(last4),
      limitMinor: Value(limitMinor),
      statementDay: Value(statementDay.clamp(1, 28)),
      dueDay: Value(dueDay.clamp(1, 28)),
      accountId: Value(accountId),
      annualFeeMinor: Value(annualFeeMinor),
      feeRenewalDate: feeRenewalDate != null ? Value(feeRenewalDate) : const Value.absent(),
    ));
    // A cycle-scheme change invalidates existing statements (their windows
    // and due dates were derived from the old days) — drop them and let
    // [refreshStatements] re-derive history from the ledger. Payments are
    // re-applied oldest-bill-first, so settled bills come back consistent.
    if (statementDay.clamp(1, 28) != card.statementDay ||
        dueDay.clamp(1, 28) != card.dueDay) {
      await (db.delete(db.cardStatements)..where((s) => s.cardId.equals(card.id)))
          .go();
    }
    // Day changes can create or drop statements — regenerate.
    final updated = await cardById(card.id);
    if (updated != null) await refreshStatements(updated);
  }

  /// Hard delete with cascade; undo re-inserts card + statements (fresh
  /// ids). Transactions stay (they are ledger history) — only their cardId
  /// stamp is cleared so the foreign key lets the card go.
  Future<void> deleteCard(int id) async {
    await (db.update(db.transactions)..where((t) => t.cardId.equals(id)))
        .write(const TransactionsCompanion(cardId: Value(null)));
    await (db.delete(db.cardStatements)..where((s) => s.cardId.equals(id)))
        .go();
    await (db.delete(db.creditCards)..where((c) => c.id.equals(id))).go();
  }

  Future<void> restoreCard(
      CreditCard card, List<CardStatement> statements) async {
    final newId = await db.into(db.creditCards).insert(
          CreditCardsCompanion.insert(
            nickname: card.nickname,
            bank: card.bank,
            last4: card.last4,
            limitMinor: Value(card.limitMinor),
            statementDay: card.statementDay,
            dueDay: card.dueDay,
            accountId: card.accountId,
            annualFeeMinor: Value(card.annualFeeMinor),
            feeRenewalDate: card.feeRenewalDate != null ? Value(card.feeRenewalDate!) : const Value.absent(),
            colorValue: Value(card.colorValue),
            notes: Value(card.notes),
            isDemo: Value(card.isDemo),
            createdAt: card.createdAt,
          ),
        );
    for (final s in statements) {
      await db.into(db.cardStatements).insert(
            CardStatementsCompanion.insert(
              cardId: newId,
              cycleStart: s.cycleStart,
              cycleEnd: s.cycleEnd,
              statementDate: s.statementDate,
              dueDate: s.dueDate,
              totalDueMinor: Value(s.totalDueMinor),
              minDueMinor: Value(s.minDueMinor),
              isPaid: Value(s.isPaid),
              paidAmountMinor: Value(s.paidAmountMinor),
              paidOn: Value(s.paidOn),
              isDemo: Value(s.isDemo),
            ),
          );
    }
  }

  /// Records a bill payment as a transfer into the card account and lets
  /// [_settlePayments] apply it to the oldest unsettled statement.
  Future<void> payBill(
    CreditCard card,
    int amountMinor,
    int fromAccountId, {
    bool isDemo = false,
  }) async {
    if (amountMinor <= 0) return;
    final now = DateTime.now();
    final txRepo = TransactionRepository(db);
    await txRepo.insert(TransactionsCompanion.insert(
      kind: TxKind.transfer,
      amountMinor: amountMinor,
      accountId: fromAccountId,
      toAccountId: Value(card.accountId),
      dateKey: AppDateKeys.of(now),
      occurredAt: now.millisecondsSinceEpoch,
      note: Value('${card.bank} bill payment'),
      currency: 'INR',
      cardId: Value(card.id),
      isDemo: Value(isDemo),
      createdAt: now.millisecondsSinceEpoch,
      updatedAt: now.millisecondsSinceEpoch,
    ));
    await _settlePayments(card);
  }

  // ---------- statement generation ----------

  /// Materializes missing statements back to the card's creation and
  /// re-settles open bills against payments. Idempotent: it only writes
  /// when something is actually missing or changed, so the master stream
  /// can call it every cycle without a feedback loop.
  Future<void> refreshStatements(CreditCard card) async {
    final now = AppDate.civil(DateTime.now());
    final todayKey = AppDateKeys.of(now);
    final created =
        AppDate.civil(DateTime.fromMillisecondsSinceEpoch(card.createdAt));
    var stmt = CardMath.lastStatementDate(now, card.statementDay);
    final firstStmt = CardMath.lastStatementDate(created, card.statementDay);
    final existing = {
      for (final s in await statementsOnce(card.id)) s.cycleStart: s,
    };

    // 1) Open bills (unpaid, due not passed) re-total — backdated entries
    //    can still land in their cycle; once paid a statement is frozen.
    for (final s in existing.values) {
      if (s.isPaid || s.dueDate.compareTo(todayKey) < 0) continue;
      final total = await _cycleTotal(card, s.cycleStart, s.cycleEnd);
      final minDue = CardMath.minDueMinor(total);
      if (total != s.totalDueMinor || minDue != s.minDueMinor) {
        await (db.update(db.cardStatements)..where((x) => x.id.equals(s.id)))
            .write(CardStatementsCompanion(
          totalDueMinor: Value(total),
          minDueMinor: Value(minDue),
        ));
      }
    }

    // 2) Materialize every missing statement since the card was created —
    //    cycles with no activity are skipped entirely.
    while (!stmt.isBefore(firstStmt)) {
      final cycle =
          CardMath.cycleForStatement(stmt, card.statementDay, card.dueDay);
      final startKey = AppDateKeys.of(cycle.cycleStart);
      final endKey = AppDateKeys.of(cycle.statementDate);
      final row = existing[startKey];
      if (row == null) {
        final total = await _cycleTotal(card, startKey, endKey);
        if (total > 0) {
          final minDue = CardMath.minDueMinor(total);
          await db.into(db.cardStatements).insert(
                CardStatementsCompanion.insert(
                  cardId: card.id,
                  cycleStart: startKey,
                  cycleEnd: endKey,
                  statementDate: endKey,
                  dueDate: AppDateKeys.of(cycle.dueDate),
                  totalDueMinor: Value(total),
                  minDueMinor: Value(minDue),
                  isDemo: Value(card.isDemo),
                ),
                mode: InsertMode.insertOrIgnore,
              );
        }
      }
      stmt = CardMath.previousStatementDate(stmt, card.statementDay);
    }

    // 3) Apply every payment since the oldest statement, oldest bill
    //    first — the same path [payBill] takes.
    await _settlePayments(card);
  }

  /// totalDue = cycle spends − refunds, floored at zero. Bill payments do
  /// NOT reduce a cycle's total (they settle bills instead).
  Future<int> _cycleTotal(
      CreditCard card, String startKey, String endKey) async {
    // endKey is inclusive → window end is the next day.
    final endExclusive = AppDateKeys.of(
        AppDate.parseKey(endKey).add(const Duration(days: 1)));
    final spend = await spentInWindowOnce(card.accountId, startKey, endExclusive);
    final refunds =
        await incomeInWindowOnce(card.accountId, startKey, endExclusive);
    final total = spend - refunds;
    return total > 0 ? total : 0;
  }

  /// Re-derives every statement's payment allocation **from zero**: all
  /// payments (transfers into the card) since the oldest statement's date
  /// are consumed oldest-bill-first, and one payment may spill across
  /// several bills. Recomputing from scratch makes the result deterministic
  /// and idempotent — repeated refreshes never double-count, and deleting
  /// a payment self-heals the bills it used to settle.
  Future<void> _settlePayments(CreditCard card) async {
    final rows = await statementsOnce(card.id);
    if (rows.isEmpty) return;
    final payments =
        await paymentsSinceOnce(card.accountId, rows.first.statementDate);
    var pi = 0; // pool cursor
    var carry = 0; // p.amountMinor − amount of payments[pi] already used
    for (final s in rows) {
      if (s.totalDueMinor <= 0) {
        // Nothing was due (e.g. every spend refunded) — nothing to settle.
        if (!s.isPaid || s.paidAmountMinor != 0) {
          await (db.update(db.cardStatements)..where((x) => x.id.equals(s.id)))
              .write(const CardStatementsCompanion(
            paidAmountMinor: Value(0),
            isPaid: Value(true),
            paidOn: Value(null),
          ));
        }
        continue;
      }
      if (pi >= payments.length) break;
      var paid = 0;
      String? paidOn;
      var need = s.totalDueMinor;
      while (need > 0 && pi < payments.length) {
        final p = payments[pi];
        final remaining = p.amountMinor - carry;
        if (remaining <= 0) {
          pi++; // defensive: skip exhausted entries
          carry = 0;
          continue;
        }
        final take = math.min(need, remaining);
        paid += take;
        need -= take;
        paidOn = p.dateKey; // the completing payment marks the day
        if (take == remaining) {
          pi++; // payment fully consumed — the next bill starts on the next one
          carry = 0;
        } else {
          carry += take; // bill satisfied mid-payment; the rest carries over
        }
      }
      final isPaid = need <= 0;
      if (isPaid != s.isPaid || paid != s.paidAmountMinor) {
        await (db.update(db.cardStatements)..where((x) => x.id.equals(s.id)))
            .write(CardStatementsCompanion(
          paidAmountMinor: Value(paid),
          isPaid: Value(isPaid),
          paidOn: isPaid ? Value(paidOn ?? s.paidOn) : const Value(null),
        ));
      }
      if (need > 0) break; // pool exhausted — later bills stay open
    }
  }
}

/// Reminders: CRUD plus the two state transitions the UI needs — mark
/// handled (advance a repeating cycle or finish a one-off) and snooze.
class ReminderRepository {
  final AppDatabase db;
  ReminderRepository(this.db);

  // ---------- reads ----------

  Stream<List<Reminder>> watchAll() => (db.select(db.reminders)
        ..orderBy([
          (r) => OrderingTerm.asc(r.dueDate),
          (r) => OrderingTerm.asc(r.id),
        ]))
      .watch();

  Future<List<Reminder>> allOnce() => (db.select(db.reminders)
        ..orderBy([
          (r) => OrderingTerm.asc(r.dueDate),
          (r) => OrderingTerm.asc(r.id),
        ]))
      .get();

  Future<Reminder?> byId(int id) =>
      (db.select(db.reminders)..where((r) => r.id.equals(id)))
          .getSingleOrNull();

  // ---------- writes ----------

  Future<int> create({
    required String title,
    required ReminderKind kind,
    required DateTime dueDate,
    int amountMinor = 0,
    String dueTime = '09:00',
    List<int> leads = const [1, 0],
    RepeatKind repeat = RepeatKind.once,
    String? linkType,
    int? linkId,
    bool isDemo = false,
  }) async {
    final row = await db.into(db.reminders).insertReturning(
          RemindersCompanion.insert(
            title: title.trim(),
            kind: kind,
            dueDate: AppDate.dateKey(dueDate),
            amountMinor: Value(amountMinor),
            dueTime: Value(dueTime),
            leads: Value(ReminderMath.encodeLeads(leads)),
            repeat: Value(repeat),
            anchorDay: Value(dueDate.day),
            linkType: Value(linkType),
            linkId: Value(linkId),
            isDemo: Value(isDemo),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    return row.id;
  }

  /// Overwrites every editable field (the editor sheet saves the whole form).
  Future<void> updateFields({
    required int id,
    required String title,
    required ReminderKind kind,
    required DateTime dueDate,
    required int amountMinor,
    required String dueTime,
    required List<int> leads,
    required RepeatKind repeat,
    required bool isActive,
    String? linkType,
    int? linkId,
  }) {
    return (db.update(db.reminders)..where((r) => r.id.equals(id)))
        .write(RemindersCompanion(
      title: Value(title.trim()),
      kind: Value(kind),
      dueDate: Value(AppDate.dateKey(dueDate)),
      amountMinor: Value(amountMinor),
      dueTime: Value(dueTime),
      leads: Value(ReminderMath.encodeLeads(leads)),
      repeat: Value(repeat),
      anchorDay: Value(dueDate.day),
      isActive: Value(isActive),
      linkType: Value(linkType),
      linkId: Value(linkId),
    ));
  }

  /// Marks the current occurrence handled.
  ///
  /// * `once` → done forever (visible in the Done section, reopenable).
  /// * `monthly` / `untilPaid` → advance `dueDate` to the next future cycle,
  ///   keeping the user's anchor day (31 Jan → 28 Feb → 31 Mar).
  Future<void> markHandled(int id, {DateTime? at}) async {
    final r = await byId(id);
    if (r == null) return;
    final now = at ?? DateTime.now();

    if (r.repeat == RepeatKind.once) {
      await (db.update(db.reminders)..where((x) => x.id.equals(id)))
          .write(RemindersCompanion(
        isDone: const Value(true),
        snoozeUntil: const Value(null),
        lastFiredAt: Value(now.millisecondsSinceEpoch),
      ));
      return;
    }

    final anchor = r.anchorDay > 0
        ? r.anchorDay
        : ReminderMath.anchorDayOf(r.dueDate);
    final next = ReminderMath.nextMonthlyAfter(
      due: ReminderMath.parseDateKey(r.dueDate),
      anchorDay: anchor,
      today: now,
    );
    await (db.update(db.reminders)..where((x) => x.id.equals(id)))
        .write(RemindersCompanion(
      dueDate: Value(AppDate.dateKey(next)),
      anchorDay: Value(anchor),
      isDone: const Value(false),
      snoozeUntil: const Value(null),
      lastFiredAt: Value(now.millisecondsSinceEpoch),
    ));
  }

  /// Restores a row exactly as it was (Undo after mark-handled/delete/edit).
  Future<void> restore(Reminder r) {
    return db.into(db.reminders).insert(
          r,
          mode: InsertMode.insertOrReplace,
        );
  }

  Future<void> reopen(int id) {
    return (db.update(db.reminders)..where((r) => r.id.equals(id)))
        .write(const RemindersCompanion(
      isDone: Value(false),
      snoozeUntil: Value(null),
    ));
  }

  Future<DateTime?> snooze(int id, Duration duration) async {
    final until = DateTime.now().add(duration);
    final changed = await (db.update(db.reminders)
          ..where((r) => r.id.equals(id)))
        .write(RemindersCompanion(
      snoozeUntil: Value(until.millisecondsSinceEpoch),
    ));
    return changed == 0 ? null : until;
  }

  Future<void> clearSnooze(int id) {
    return (db.update(db.reminders)..where((r) => r.id.equals(id)))
        .write(const RemindersCompanion(snoozeUntil: Value(null)));
  }

  Future<void> delete(int id) =>
      (db.delete(db.reminders)..where((r) => r.id.equals(id))).go();

  Future<void> deleteDemoRows() =>
      (db.delete(db.reminders)..where((r) => r.isDemo.equals(true))).go();
}
