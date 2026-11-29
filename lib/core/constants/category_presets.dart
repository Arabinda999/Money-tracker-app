import '../../domain/models/enums.dart';

/// Default seed data: sensible Indian household categories and accounts.
class CategoryPreset {
  final String name;
  final String emoji;
  final int color;
  final CategoryKind kind;
  final int sort;
  /// Comma-separated keywords used by the smart category suggester.
  final String keywords;
  const CategoryPreset(
    this.name,
    this.emoji,
    this.color, {
    required this.kind,
    required this.sort,
    this.keywords = '',
  });
}

const defaultExpenseCategories = <CategoryPreset>[
  CategoryPreset('Food & Dining', '🍛', 0xFFF0742A,
      kind: CategoryKind.expense, sort: 0, keywords: 'swiggy,zomato,restaurant,hotel,mess,tea,chai,coffee,lunch,dinner,breakfast,biryani,roll,pizza'),
  CategoryPreset('Groceries', '🛒', 0xFF2E9E6B,
      kind: CategoryKind.expense, sort: 1, keywords: 'grocery,vegetable,sabzi,bigbasket,dmart,blinkit,zepto,instamart,milk,atta,rice,oil'),
  CategoryPreset('Transport', '🛺', 0xFF0E9BD8,
      kind: CategoryKind.expense, sort: 2, keywords: 'auto,ola,uber,rapido,petrol,diesel,fuel,bus,metro,train,parking,toll'),
  CategoryPreset('Rent', '🏠', 0xFF8B5CF6,
      kind: CategoryKind.expense, sort: 3, keywords: 'rent,landlord,room,pg,flat'),
  CategoryPreset('Utilities', '💡', 0xFFF5A524,
      kind: CategoryKind.expense, sort: 4, keywords: 'electricity,bijli,water,gas,cylinder,utility,bill'),
  CategoryPreset('Mobile & Internet', '📱', 0xFF5B63F3,
      kind: CategoryKind.expense, sort: 5, keywords: 'recharge,jio,airtel,vi,bsnl,broadband,wifi,mobile'),
  CategoryPreset('Shopping', '🛍️', 0xFFE05780,
      kind: CategoryKind.expense, sort: 6, keywords: 'amazon,flipkart,myntra,ajio,clothes,shoes,shopping'),
  CategoryPreset('Health', '💊', 0xFFE5484D,
      kind: CategoryKind.expense, sort: 7, keywords: 'medicine,doctor,hospital,pharmacy,apollo,clinic,lab,test'),
  CategoryPreset('Education', '📚', 0xFF2E7DD4,
      kind: CategoryKind.expense, sort: 8, keywords: 'fees,book,course,exam,school,college,tuition,udemy'),
  CategoryPreset('Entertainment', '🎬', 0xFF9C27B0,
      kind: CategoryKind.expense, sort: 9, keywords: 'movie,netflix,prime,hotstar,spotify,game,subscription,bookmyshow'),
  CategoryPreset('Travel', '✈️', 0xFF00897B,
      kind: CategoryKind.expense, sort: 10, keywords: 'flight,train,irctc,ticket,trip,vacation,tour,hotel booking'),
  CategoryPreset('EMI & Loans', '🏦', 0xFF546E7A,
      kind: CategoryKind.expense, sort: 11, keywords: 'emi,loan,interest,bank payment'),
  CategoryPreset('Insurance', '🛡️', 0xFF3F51B5,
      kind: CategoryKind.expense, sort: 12, keywords: 'insurance,lic,policy,premium,term'),
  CategoryPreset('Investments & SIP', '📈', 0xFF00875A,
      kind: CategoryKind.expense, sort: 13, keywords: 'sip,mutual fund,mf,stock,ppf,fd,rd,gold,zerodha,groww'),
  CategoryPreset('Gifts & Donations', '🎁', 0xFFD81B60,
      kind: CategoryKind.expense, sort: 14, keywords: 'gift,donation,temple,charity,dakshina'),
  CategoryPreset('Personal Care', '💇', 0xFFEC407A,
      kind: CategoryKind.expense, sort: 15, keywords: 'salon,haircut,gym,fitness,skincare'),
  CategoryPreset('Fees & Charges', '🧾', 0xFF78909C,
      kind: CategoryKind.expense, sort: 16, keywords: 'atm,charge,fee,penalty,tax,gst,bank charge'),
  CategoryPreset('Other', '✨', 0xFF90A4AE,
      kind: CategoryKind.expense, sort: 17, keywords: ''),
];

const defaultIncomeCategories = <CategoryPreset>[
  CategoryPreset('Salary', '💼', 0xFF2E9E6B,
      kind: CategoryKind.income, sort: 0, keywords: 'salary,payroll,wages'),
  CategoryPreset('Business', '🏪', 0xFF0E9BD8,
      kind: CategoryKind.income, sort: 1, keywords: 'business,sales,shop,profit'),
  CategoryPreset('Freelance', '💻', 0xFF8B5CF6,
      kind: CategoryKind.income, sort: 2, keywords: 'freelance,client,project,consult'),
  CategoryPreset('Interest & Dividends', '🏦', 0xFFF5A524,
      kind: CategoryKind.income, sort: 3, keywords: 'interest,dividend,fd,rd,payout'),
  CategoryPreset('Refunds & Cashback', '🔁', 0xFF2196F3,
      kind: CategoryKind.income, sort: 4, keywords: 'refund,cashback,reward,scratch'),
  CategoryPreset('Gifts Received', '🎁', 0xFFE05780,
      kind: CategoryKind.income, sort: 5, keywords: 'gift,bonus,shagun'),
  CategoryPreset('Other Income', '➕', 0xFF90A4AE,
      kind: CategoryKind.income, sort: 6, keywords: ''),
];

class AccountPreset {
  final String name;
  final String emoji;
  final int color;
  final AccountType type;
  const AccountPreset(this.name, this.emoji, this.color, this.type);
}

const defaultAccounts = <AccountPreset>[
  AccountPreset('Cash', '💵', 0xFF2E9E6B, AccountType.cash),
  AccountPreset('UPI / Bank', '🏦', 0xFF5B63F3, AccountType.upi),
  AccountPreset('Credit Card', '💳', 0xFFE05780, AccountType.card),
  AccountPreset('Wallet', '👛', 0xFFF2994A, AccountType.wallet),
];

const supportedCurrencies = <String>['INR', 'USD', 'EUR', 'GBP', 'AED', 'SGD'];
