/// Domain enums. Stored in the DB as their index (stable order — never
/// reorder existing values, only append).
library;

enum TxKind { expense, income, transfer }

enum AccountType { cash, bank, upi, wallet, card, other }

enum CategoryKind { expense, income }

enum DataSource { manual, recurring, sms, import, split, voice }

enum Frequency { daily, weekly, monthly, yearly }

enum LoanType { home, personal, vehicle, education, gold, friend, other }

enum RateKind { reducing, flat }

enum LoanStatus { active, closed }

enum InstallmentStatus { upcoming, due, paid, partial, skipped }

/// What happens to a loan's schedule when a prepayment lands.
enum PrepayMode { reduceTenure, reduceEmi }

enum ReminderKind { loanEmi, cardDue, cardStatement, rent, bill, subscription, insurance, sip, custom }

enum RepeatKind { once, monthly, untilPaid }

enum GoalStatus { active, achieved, archived }

enum LedgerDirection { lent, borrowed }

enum GoldPurity { k18, k22, k24 }

/// Every asset category the Wealth Hub can hold. Stored by index — append
/// only, never reorder.
enum AssetType {
  goldSilver,
  fixedDeposit,
  recurringDeposit,
  stocks,
  mutualFund,
  ppf,
  epf,
  nps,
  ssy,
  nsc,
  kvp,
  postOffice,
  bonds,
  sgb,
  realEstate,
  vehicle,
  crypto,
  insurance,
  moneyLent,
  cashBank,
  other;

  AssetGroup get group => switch (this) {
        AssetType.goldSilver || AssetType.sgb => AssetGroup.goldSilver,
        AssetType.fixedDeposit || AssetType.recurringDeposit =>
          AssetGroup.deposits,
        AssetType.stocks || AssetType.mutualFund => AssetGroup.market,
        AssetType.ppf ||
        AssetType.epf ||
        AssetType.nps ||
        AssetType.ssy ||
        AssetType.nsc ||
        AssetType.kvp ||
        AssetType.postOffice ||
        AssetType.bonds =>
          AssetGroup.smallSavings,
        AssetType.realEstate ||
        AssetType.vehicle ||
        AssetType.crypto ||
        AssetType.insurance ||
        AssetType.moneyLent =>
          AssetGroup.other,
        AssetType.cashBank || AssetType.other => AssetGroup.cashOther,
      };

  String get label => switch (this) {
        AssetType.goldSilver => 'Gold & Silver',
        AssetType.fixedDeposit => 'Fixed Deposit',
        AssetType.recurringDeposit => 'Recurring Deposit',
        AssetType.stocks => 'Stocks',
        AssetType.mutualFund => 'Mutual Funds',
        AssetType.ppf => 'PPF',
        AssetType.epf => 'EPF',
        AssetType.nps => 'NPS',
        AssetType.ssy => 'Sukanya Samriddhi',
        AssetType.nsc => 'NSC',
        AssetType.kvp => 'KVP',
        AssetType.postOffice => 'Post Office',
        AssetType.bonds => 'Bonds',
        AssetType.sgb => 'Sovereign Gold Bond',
        AssetType.realEstate => 'Real Estate',
        AssetType.vehicle => 'Vehicle',
        AssetType.crypto => 'Crypto',
        AssetType.insurance => 'Insurance',
        AssetType.moneyLent => 'Money Lent',
        AssetType.cashBank => 'Cash & Bank',
        AssetType.other => 'Other',
      };

  String get emoji => switch (this) {
        AssetType.goldSilver || AssetType.sgb => '🥇',
        AssetType.fixedDeposit => '🏦',
        AssetType.recurringDeposit => '🔁',
        AssetType.stocks => '📈',
        AssetType.mutualFund => '📊',
        AssetType.ppf || AssetType.epf || AssetType.nps => '🛡️',
        AssetType.ssy || AssetType.nsc || AssetType.kvp || AssetType.postOffice =>
          '🏤',
        AssetType.bonds => '📜',
        AssetType.realEstate => '🏠',
        AssetType.vehicle => '🚗',
        AssetType.crypto => '₿',
        AssetType.insurance => '☂️',
        AssetType.moneyLent => '🤝',
        AssetType.cashBank => '💵',
        AssetType.other => '📦',
      };
}

enum AssetGroup { goldSilver, deposits, market, smallSavings, other, cashOther }

/// Risk appetite captured in the money profile.
enum RiskProfile { conservative, balanced, aggressive }

/// FD/RD payout style.
enum DepositPayout { cumulative, payout }

/// Compounding frequency stored with a deposit asset.
enum DepositCompounding { monthly, quarterly, halfYearly, yearly, atMaturity }


/// How often a UPI autopay mandate debits. Stored by index - append only.
enum MandateFrequency { monthly, quarterly, halfYearly, yearly }

extension TxKindX on TxKind {
  bool get isExpense => this == TxKind.expense;
  bool get isIncome => this == TxKind.income;
  bool get isTransfer => this == TxKind.transfer;
}
