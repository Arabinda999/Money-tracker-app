import 'package:drift/drift.dart';

import '../../domain/models/enums.dart';

/// Full offline-first schema, v1.
///
/// Conventions:
/// * Money = int minor units (paise). Never double.
/// * Dates = text key "yyyy-MM-dd" (device-local/IST) for grouping & ranges.
/// * Timestamps = epoch millis (UTC instant).
/// * Deletes are soft (`deletedAt`) for transactions so undo is instant.

@TableIndex(name: 'idx_tx_date', columns: {#dateKey})
@TableIndex(name: 'idx_tx_account', columns: {#accountId})
@TableIndex(name: 'idx_tx_category', columns: {#categoryId})
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get kind => intEnum<TxKind>()();
  IntColumn get amountMinor => integer()();
  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id)();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get toAccountId => integer().nullable().references(Accounts, #id)();
  TextColumn get dateKey => text()();
  IntColumn get occurredAt => integer()();
  TextColumn get note => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get currency => text().withLength(min: 3, max: 3)();
  RealColumn get fxRate => real().withDefault(const Constant(1.0))();
  IntColumn get cardId => integer().nullable().references(CreditCards, #id)();
  IntColumn get loanId => integer().nullable().references(Loans, #id)();
  IntColumn get goalId => integer().nullable().references(Goals, #id)();
  IntColumn get recurringRuleId =>
      integer().nullable().references(RecurringRules, #id)();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get source =>
      intEnum<DataSource>().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get deletedAt => integer().nullable()();
}

class Accounts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get type => intEnum<AccountType>()();
  IntColumn get openingBalanceMinor =>
      integer().withDefault(const Constant(0))();
  TextColumn get emoji => text().withLength(min: 1, max: 8)();
  IntColumn get colorValue => integer()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
}

class Categories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get kind => intEnum<CategoryKind>()();
  TextColumn get emoji => text().withLength(min: 1, max: 8)();
  IntColumn get colorValue => integer()();
  IntColumn get parentId => integer().nullable().references(Categories, #id)();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get keywords => text().withDefault(const Constant(''))();
}

class Tags extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique()();
  IntColumn get colorValue =>
      integer().withDefault(const Constant(0xFF90A4AE))();
}

@DataClassName('TransactionTagLink')
class TransactionTags extends Table {
  IntColumn get transactionId => integer().references(Transactions, #id)();
  IntColumn get tagId => integer().references(Tags, #id)();
  @override
  Set<Column> get primaryKey => {transactionId, tagId};
}

class Attachments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get transactionId =>
      integer().nullable().references(Transactions, #id)();
  IntColumn get loanId => integer().nullable().references(Loans, #id)();
  IntColumn get goalId => integer().nullable().references(Goals, #id)();
  IntColumn get assetId => integer().nullable().references(Assets, #id)();

  /// Path to the encrypted blob on disk. The plaintext original is never kept
  /// unless the user explicitly asks to store it.
  TextColumn get filePath => text()();
  // 0 = receipt, 1 = bill, 2 = photo, 3 = scanned document
  IntColumn get kind => integer().withDefault(const Constant(0))();
  TextColumn get label => text().nullable()();
  TextColumn get mimeType => text().nullable()();
  IntColumn get byteSize => integer().withDefault(const Constant(0))();
  IntColumn get createdAt => integer()();
}

class Budgets extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// Null = overall monthly budget, else per-category envelope.
  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id)();
  IntColumn get amountMinor => integer()();
  BoolColumn get rollover => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
}

class RecurringRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get kind => intEnum<TxKind>()();
  IntColumn get amountMinor => integer()();
  IntColumn get categoryId =>
      integer().nullable().references(Categories, #id)();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get toAccountId => integer().nullable().references(Accounts, #id)();
  TextColumn get note => text().nullable()();
  TextColumn get merchant => text().nullable()();
  IntColumn get freq => intEnum<Frequency>()();
  IntColumn get intervalN => integer().withDefault(const Constant(1))();
  IntColumn get weekday => integer().nullable()(); // 1=Mon..7=Sun
  IntColumn get dayOfMonth => integer().nullable()();
  TextColumn get startDate => text()();
  TextColumn get endDate => text().nullable()();
  TextColumn get nextRun => text().nullable()();
  TextColumn get lastRun => text().nullable()();
  BoolColumn get autoPost => boolean().withDefault(const Constant(true))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  IntColumn get createdAt => integer()();
}

class Loans extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()(); // lender name
  IntColumn get type => intEnum<LoanType>()();
  IntColumn get principalMinor => integer()();
  RealColumn get annualRatePct => real().withDefault(const Constant(0))();
  IntColumn get rateKind =>
      intEnum<RateKind>().withDefault(const Constant(0))();
  IntColumn get tenureMonths => integer()();
  IntColumn get emiMinor => integer().withDefault(const Constant(0))();
  TextColumn get startDate => text()();
  IntColumn get dueDay => integer().withDefault(const Constant(1))();
  IntColumn get accountId => integer().nullable().references(Accounts, #id)();
  IntColumn get status =>
      intEnum<LoanStatus>().withDefault(const Constant(0))();
  TextColumn get notes => text().nullable()();

  /// Upfront charges (processing fee, insurance, etc.) paid at disbursement.
  IntColumn get upfrontChargesMinor =>
      integer().withDefault(const Constant(0))();

  /// GST on upfront charges.
  IntColumn get upfrontGstMinor => integer().withDefault(const Constant(0))();

  /// Foreclosure / prepayment charge as a percentage of the prepaid amount.
  RealColumn get foreclosureChargesPct =>
      real().withDefault(const Constant(0))();

  /// Minimum prepayment amount (in minor units) below which charges apply.
  IntColumn get minPrepayMinor => integer().withDefault(const Constant(0))();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();

  /// Soft-delete tombstone. Non-null = removed from every view; purged after
  /// the undo window (or at most 30 days). Kept for cloud-sync compatibility.
  IntColumn get deletedAt => integer().nullable()();
}

class LoanInstallments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get loanId => integer().references(Loans, #id)();
  IntColumn get seq => integer()();
  TextColumn get dueDate => text()();
  IntColumn get emiMinor => integer()();
  IntColumn get principalPartMinor => integer()();
  IntColumn get interestPartMinor => integer()();
  IntColumn get extraPaidMinor => integer().withDefault(const Constant(0))();
  IntColumn get status =>
      intEnum<InstallmentStatus>().withDefault(const Constant(0))();
  TextColumn get paidOn => text().nullable()();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
}

/// Immutable history of prepayments / part-payments made against a loan.
/// The schedule itself is regenerated; this table is the audit trail the
/// detail screen lists so the user can see every extra rupee they paid.
class LoanPrepayments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get loanId => integer().references(Loans, #id)();
  TextColumn get dateKey => text()();

  /// Extra principal paid on top of the EMI.
  IntColumn get amountMinor => integer()();

  /// Foreclosure / processing charge and the GST on it.
  IntColumn get chargesMinor => integer().withDefault(const Constant(0))();
  IntColumn get gstMinor => integer().withDefault(const Constant(0))();
  IntColumn get mode => intEnum<PrepayMode>()();
  TextColumn get note => text().nullable()();
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
}

class CreditCards extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get nickname => text()();
  TextColumn get bank => text()();

  /// Only ever the last 4 digits. Full numbers/CVV are never stored.
  TextColumn get last4 => text().withLength(min: 4, max: 4)();
  IntColumn get limitMinor => integer().withDefault(const Constant(0))();
  IntColumn get statementDay => integer()();
  IntColumn get dueDay => integer()();
  RealColumn get annualRatePct => real().withDefault(const Constant(0))();
  IntColumn get annualFeeMinor => integer().withDefault(const Constant(0))();
  TextColumn get feeRenewalDate => text().nullable()();
  IntColumn get accountId => integer().references(Accounts, #id)();
  IntColumn get colorValue =>
      integer().withDefault(const Constant(0xFF5B63F3))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();
  TextColumn get notes => text().nullable()();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
}

/// One statement row per (card, cycle) — generated from the card account's
/// transactions and settled by bill payments. The unique index makes the
/// materializer idempotent even when two streams refresh concurrently.
@TableIndex(
  name: 'idx_cardstmt_cycle',
  columns: {#cardId, #cycleStart},
  unique: true,
)
class CardStatements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get cardId => integer().references(CreditCards, #id)();
  TextColumn get cycleStart => text()();
  TextColumn get cycleEnd => text()();
  TextColumn get statementDate => text()();
  TextColumn get dueDate => text()();
  IntColumn get totalDueMinor => integer().withDefault(const Constant(0))();
  IntColumn get minDueMinor => integer().withDefault(const Constant(0))();
  BoolColumn get isPaid => boolean().withDefault(const Constant(false))();
  IntColumn get paidAmountMinor => integer().withDefault(const Constant(0))();
  TextColumn get paidOn => text().nullable()();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
}

class Reminders extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  IntColumn get kind => intEnum<ReminderKind>()();
  TextColumn get linkType => text().nullable()(); // 'loan' | 'card' | ...
  IntColumn get linkId => integer().nullable()();
  IntColumn get amountMinor => integer().withDefault(const Constant(0))();
  TextColumn get dueDate => text()();

  /// Local "HH:mm" fire time.
  TextColumn get dueTime => text().withDefault(const Constant('09:00'))();

  /// CSV of lead days before due date, e.g. "7,3,1,0".
  TextColumn get leads => text().withDefault(const Constant('1,0'))();
  IntColumn get repeat =>
      intEnum<RepeatKind>().withDefault(const Constant(2))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  BoolColumn get isDone => boolean().withDefault(const Constant(false))();
  IntColumn get lastFiredAt => integer().nullable()();
  IntColumn get snoozeUntil => integer().nullable()();
  IntColumn get createdAt => integer()();

  /// Day-of-month the user picked (1–31). Kept separate from [dueDate] so a
  /// February clamp (31 → 28) never permanently shifts a monthly bill.
  IntColumn get anchorDay => integer().withDefault(const Constant(1))();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
}

class Goals extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get targetMinor => integer()();
  TextColumn get deadline => text().nullable()();
  TextColumn get emoji => text().withDefault(const Constant('🎯'))();
  IntColumn get colorValue =>
      integer().withDefault(const Constant(0xFF2E9E6B))();
  IntColumn get status =>
      intEnum<GoalStatus>().withDefault(const Constant(0))();
  TextColumn get note => text().nullable()();

  /// Expected annual return used to plan the required monthly contribution.
  RealColumn get expectedReturnPct => real().withDefault(const Constant(0))();

  /// Inflation used to gross up the target.
  RealColumn get inflationPct => real().withDefault(const Constant(6))();

  /// What the user currently puts aside each month (for status/ETA).
  IntColumn get plannedMonthlyMinor =>
      integer().withDefault(const Constant(0))();
  BoolColumn get isPaused => boolean().withDefault(const Constant(false))();
  IntColumn get priority => integer().withDefault(const Constant(0))();
  TextColumn get achievedAt => text().nullable()();

  /// Optional asset whose value funds this goal — excluded from net worth to
  /// avoid counting the same money twice.
  IntColumn get linkedAssetId => integer().nullable().references(Assets, #id)();

  IntColumn get createdAt => integer()();
}

class GoalContributions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get goalId => integer().references(Goals, #id)();
  IntColumn get amountMinor => integer()();
  TextColumn get dateKey => text()();
  TextColumn get note => text().nullable()();
  IntColumn get transactionId =>
      integer().nullable().references(Transactions, #id)();
  IntColumn get createdAt => integer()();
}

/// "Money I lent / borrowed" person ledger.
class PersonLedger extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get personName => text()();
  IntColumn get direction => intEnum<LedgerDirection>()();
  IntColumn get amountMinor => integer()();
  TextColumn get dateKey => text()();
  TextColumn get dueDate => text().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
}

@DataClassName('PersonLedgerEntry')
class PersonLedgerEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get ledgerId => integer().references(PersonLedger, #id)();
  IntColumn get amountMinor => integer()();
  TextColumn get dateKey => text()();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();
}

class BillSplits extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();
  TextColumn get dateKey => text()();
  IntColumn get totalMinor => integer()();
  IntColumn get payerAccountId =>
      integer().nullable().references(Accounts, #id)();
  TextColumn get note => text().nullable()();
  IntColumn get createdAt => integer()();
  /// Net amount each contributor is owed (negative = they owe the group).
  /// Indexed per (splitId, name) so we can look up a member's balance quickly.
  IntColumn get owedMinor => integer().withDefault(const Constant(0))();
  /// True when the member's balance has been zeroed via settle-up.
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
}

@DataClassName('BillSplitMember')
class BillSplitMembers extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get splitId => integer().references(BillSplits, #id)();
  TextColumn get name => text()();
  IntColumn get shareMinor => integer()();
  BoolColumn get isPaid => boolean().withDefault(const Constant(false))();
  TextColumn get paidOn => text().nullable()();
  /// Net amount this member is owed by the group (negative = they owe).
  IntColumn get netOwedMinor => integer().withDefault(const Constant(0))();
  /// True when the member has settled (balance zeroed).
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
}

/// Monthly net-worth snapshots for the trend chart.
class NetWorthSnapshots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get dateKey => text().unique()();
  IntColumn get assetsMinor => integer().withDefault(const Constant(0))();
  IntColumn get liabilitiesMinor => integer().withDefault(const Constant(0))();
}

/// Gold holdings — physical gold (jewellery, coins, bars).
/// Valuation = grams * current_rate(purity) - making_charges (if sold).
///
/// `watchActive()` filters on `is_sold` and orders by `created_at`; the
/// composite index keeps that query cheap as the portfolio grows.
@TableIndex(name: 'idx_gold_sold_created', columns: {#isSold, #createdAt})
class GoldHoldings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get dateKey => text()(); // purchase date
  IntColumn get purity => intEnum<GoldPurity>()();
  RealColumn get grams => real()(); // can be fractional
  IntColumn get purchasePricePerGramMinor => integer()(); // price paid per gram
  IntColumn get makingChargesMinor =>
      integer().withDefault(const Constant(0))(); // making/wastage charges
  IntColumn get accountId =>
      integer().references(Accounts, #id)(); // source account
  TextColumn get vendor => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isSold => boolean().withDefault(const Constant(false))();
  TextColumn get soldDateKey => text().nullable()();
  IntColumn get soldPricePerGramMinor => integer().nullable()();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

/// Generic asset row for the Wealth Hub: one table covers every non-gold
/// holding (FD/RD, stocks, mutual funds, small savings, property, vehicles,
/// crypto, insurance, money lent, cash/bank). Type-specific fields are
/// nullable so a single form can serve every category.
class Assets extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  IntColumn get type => intEnum<AssetType>()();

  /// Cost / principal put in.
  IntColumn get investedMinor => integer().withDefault(const Constant(0))();

  /// What it is worth today (auto-suggested from the calc preview).
  IntColumn get currentValueMinor => integer().withDefault(const Constant(0))();

  TextColumn get startDateKey => text()();
  TextColumn get maturityDateKey => text().nullable()();

  /// Deposit / expected return rate (% p.a.).
  RealColumn get annualRatePct => real().withDefault(const Constant(0))();
  IntColumn get compounding =>
      intEnum<DepositCompounding>().withDefault(const Constant(1))();
  IntColumn get payout =>
      intEnum<DepositPayout>().withDefault(const Constant(0))();

  /// RD monthly instalment (minor units).
  IntColumn get monthlyInstallmentMinor =>
      integer().withDefault(const Constant(0))();
  IntColumn get tenureMonths => integer().nullable()();

  /// Units for market-linked assets (shares, MF units, crypto).
  RealColumn get units => real().nullable()();

  TextColumn get notes => text().nullable()();
  TextColumn get photoPath => text().nullable()();
  IntColumn get accountId => integer().nullable().references(Accounts, #id)();

  BoolColumn get reminderEnabled =>
      boolean().withDefault(const Constant(false))();
  BoolColumn get includeInNetWorth =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

/// UPI autopay / mandate tracker rows (schema v17, roadmap B6).
///
/// Separate from recurring/subscription detection: a row exists only because
/// the user added it manually or confirmed an explicit autopay marker from an
/// imported statement narration. No bank credentials or UPI IDs are stored.
class UpiMandates extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get merchant => text()();
  IntColumn get amountMinor => integer().withDefault(const Constant(0))();
  IntColumn get frequency =>
      intEnum<MandateFrequency>().withDefault(const Constant(0))();

  /// Reference debit date (`yyyy-MM-dd`). Its day-of-month is the anchor and
  /// is clamped for shorter months, so 31 Jan - 28/29 Feb - 31 Mar.
  TextColumn get anchorDateKey => text()();
  TextColumn get note => text().nullable()();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();

  /// True when tracked from an imported-statement suggestion.
  BoolColumn get isFromStatement =>
      boolean().withDefault(const Constant(false))();

  /// True for sample rows inserted by the demo-data toggle (removable).
  BoolColumn get isDemo => boolean().withDefault(const Constant(false))();
  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer()();
}

/// Generic key-value prefs (things that live with the data, not the device).
class Prefs extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  @override
  Set<Column> get primaryKey => {key};
}

/// Single-user profile row (id = 1).
class Profiles extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get photoPath => text().nullable()();
  IntColumn get monthlyIncomeMinor =>
      integer().withDefault(const Constant(0))();

  /// Day the financial month starts (salary day), 1–31.
  IntColumn get incomeDay => integer().withDefault(const Constant(1))();
  TextColumn get currency => text().withLength(min: 3, max: 3)();

  // ---- Profile page fields (all optional, local-only) ----
  TextColumn get nickname => text().nullable()();
  TextColumn get tagline => text().nullable()();
  TextColumn get dob => text().nullable()();
  TextColumn get occupation => text().nullable()();
  TextColumn get city => text().nullable()();

  /// Stored locally only; never uploaded anywhere.
  TextColumn get phone => text().nullable()();
  TextColumn get email => text().nullable()();

  IntColumn get riskProfile =>
      intEnum<RiskProfile>().withDefault(const Constant(1))();
  IntColumn get emergencyFundMonths =>
      integer().withDefault(const Constant(6))();

  /// Share of income the user wants to save, in percent.
  IntColumn get savingsTargetPct => integer().withDefault(const Constant(20))();
  IntColumn get dependents => integer().withDefault(const Constant(0))();
  BoolColumn get businessMode => boolean().withDefault(const Constant(false))();

  /// Avatar fallback when no photo: emoji + a palette colour index.
  TextColumn get avatarEmoji => text().nullable()();
  IntColumn get avatarColorValue => integer().nullable()();

  IntColumn get createdAt => integer()();
  IntColumn get updatedAt => integer().nullable()();
}

/// ---------------------------------------------------------------------------
/// Sync / backup metadata (schema v15). These tables are additive and never
/// replace the integer primary keys of the money tables.
/// ---------------------------------------------------------------------------

/// One row per synced entity record. The UUID is the portable identity; the
/// local integer id stays local. `hash` is the current payload fingerprint and
/// `syncedHash` is the last fingerprint both sides agreed on, which is how the
/// engine detects local edits without touching every repository.
class SyncRecords extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entity => text()();
  IntColumn get localId => integer()();
  TextColumn get uuid => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  IntColumn get updatedAtUs => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  TextColumn get deviceId => text()();
  TextColumn get hash => text()();
  TextColumn get syncedHash => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {entity, localId},
    {uuid},
  ];
}

/// Durable upload queue. Each row is one encrypted op; retries use exponential
/// backoff and every op carries a UUIDv7 so a duplicate upload is harmless.
class SyncOutbox extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get opId => text().unique()();
  TextColumn get entity => text()();
  TextColumn get recordUuid => text()();
  TextColumn get payload => text()();
  IntColumn get payloadVersion => integer()();
  IntColumn get recordUpdatedAtUs => integer()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get nextAttemptAtMs => integer()();
  IntColumn get createdAtMs => integer()();
  TextColumn get lastError => text().nullable()();
}

/// Small key/value store for cursors, status and the last sync summary.
class SyncKv extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Conflicts are shown to the user instead of being silently overwritten.
class SyncConflicts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get entity => text()();
  TextColumn get recordUuid => text()();
  TextColumn get localPayload => text()();
  TextColumn get remotePayload => text()();
  TextColumn get remoteDevice => text()();
  IntColumn get remoteVersion => integer()();
  IntColumn get remoteUpdatedAtUs => integer()();
  TextColumn get status => text().withDefault(const Constant('pending'))();
  IntColumn get createdAtMs => integer()();
}

/// Devices that have appeared in the sync stream. Revoking a device stops its
/// ops from being applied and deletes its remote log.
class SyncDevices extends Table {
  TextColumn get deviceId => text()();
  TextColumn get name => text()();
  TextColumn get platform => text()();
  IntColumn get lastSeenAtMs => integer()();
  BoolColumn get isThisDevice => boolean().withDefault(const Constant(false))();
  BoolColumn get revoked => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {deviceId};
}

/// Encrypted snapshot catalogue. Files live outside the database, sealed with
/// the same vault data key; this table only stores metadata and integrity.
class SyncSnapshots extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get kind => text()(); // daily | weekly | monthly | manual
  TextColumn get fileName => text()();
  TextColumn get aad => text()();
  IntColumn get createdAtMs => integer()();
  IntColumn get byteSize => integer()();
  TextColumn get sha256 => text()();
  IntColumn get schemaVersion => integer()();
  IntColumn get formatVersion => integer()();
  IntColumn get transactionCount => integer().withDefault(const Constant(0))();
  TextColumn get label => text().nullable()();
}
