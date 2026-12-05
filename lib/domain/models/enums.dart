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

extension TxKindX on TxKind {
  bool get isExpense => this == TxKind.expense;
  bool get isIncome => this == TxKind.income;
  bool get isTransfer => this == TxKind.transfer;
}
