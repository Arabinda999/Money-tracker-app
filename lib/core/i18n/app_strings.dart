import 'package:flutter/material.dart';

/// Localization policy (Sprint 2).
///
/// The Hindi and Odia tables below are complete for the translated shell
/// (navigation, quick entry, app lock, recurring detection), but the rest of
/// the app — reports, editors, Settings — is still hardcoded English. Exposing
/// a language selector today would mix languages mid-app, which the audit
/// judged worse than an honest English-only release.
///
/// Keep this `false` until translated surfaces cover >90% of user-visible
/// strings; then flip it to `true` to re-enable the selector and locales.
const bool kEnablePartialLocalization = false;

/// Languages the app actually offers in its UI.
const List<String> kOfferedLanguageCodes = kEnablePartialLocalization
    ? ['en', 'hi', 'or']
    : ['en'];

/// Hand-written localization for the surfaces that matter most in daily use:
/// navigation, quick entry, the app lock and Settings itself.
class AppStrings {
  static const supportedLanguageCodes = kOfferedLanguageCodes;

  static const supportedLocales = [
    Locale('en'),
    if (kEnablePartialLocalization) ...[Locale('hi'), Locale('or')],
  ];

  static const delegate = _AppStringsDelegate();

  final String languageCode;
  AppStrings(this.languageCode);

  Map<String, String> get _table => switch (languageCode) {
    'hi' => _hindi,
    'or' => _odia,
    _ => _english,
  };

  String _t(String key) => _table[key] ?? _english[key] ?? key;

  /// Static getter to retrieve the localized AppStrings instance.
  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ?? AppStrings('en');

  String get appName => _t('appName');
  String get quickAddTooltip => _t('quickAddTooltip');
  String get navHome => _t('navHome');
  String get navTransactions => _t('navTransactions');
  String get navBudgets => _t('navBudgets');
  String get navLoans => _t('navLoans');
  String get navAssets => _t('navAssets');
  String get navReports => _t('navReports');

  String entryRemoved() => _t('entryRemoved');
  String saved(String amount) => _format(_t('saved'), {'amount': amount});
  String updated(String amount) => _format(_t('updated'), {'amount': amount});

  String get quickAdd => _t('quickAdd');
  String get editEntry => _t('editEntry');
  String get delete => _t('delete');
  String get close => _t('close');
  String get spend => _t('spend');
  String get income => _t('income');
  String get move => _t('move');
  String get account => _t('account');
  String get from => _t('from');
  String get to => _t('to');
  String get noteHint => _t('noteHint');
  String get today => _t('today');
  String get yesterday => _t('yesterday');
  String get save => _t('save');
  String get saveIncome => _t('saveIncome');
  String get saveTransfer => _t('saveTransfer');
  String get saveExpense => _t('saveExpense');
  String get smartMatch => _t('smartMatch');
  String get savedExpense => _t('savedExpense');
  String get settingsTooltip => _t('settingsTooltip');
  String get remindersTooltip => _t('remindersTooltip');
  String get privacyTooltip => _t('privacyTooltip');
  String get recentActivity => _t('recentActivity');
  String get welcomeBack => _t('welcomeBack');
  String get seeAll => _t('seeAll');
  String get noTransactions => _t('noTransactions');
  String get noTransactionsMessage => _t('noTransactionsMessage');
  String get greetingMorning => _t('greetingMorning');
  String get greetingAfternoon => _t('greetingAfternoon');
  String get greetingEvening => _t('greetingEvening');
  String get greetingNight => _t('greetingNight');
  String get recurringDetectionTitle => _t('recurringDetectionTitle');
  String get recurringDetectionEmptyTitle => _t('recurringDetectionEmptyTitle');
  String get recurringDetectionEmptySubtitle => _t('recurringDetectionEmptySubtitle');
  String get recurringDetectionScanNow => _t('recurringDetectionScanNow');
  String get recurringDetectionError => _t('recurringDetectionError');
  String get recurringDetectionCreateReminder => _t('recurringDetectionCreateReminder');
  String get recurringDetectionNextOccurrences => _t('recurringDetectionNextOccurrences');
  String get dismiss => _t('dismiss');
  String get retry => _t('retry');
  String get refresh => _t('refresh');

  // Subscription audit
  String get subscriptionAuditTitle => _t('subscriptionAuditTitle');
  String get subscriptionAuditSummaryTitle => _t('subscriptionAuditSummaryTitle');
  String subscriptionAuditSummarySubtitle(int count) =>
      _format(_t('subscriptionAuditSummarySubtitle'), {'count': '$count'});
  String get subscriptionAuditMonthlyTotal => _t('subscriptionAuditMonthlyTotal');
  String get subscriptionAuditActiveCount => _t('subscriptionAuditActiveCount');
  String subscriptionAuditAlertsFound(int count) =>
      _format(_t('subscriptionAuditAlertsFound'), {'count': '$count'});
  String subscriptionAuditPriceHikes(int count) =>
      _format(_t('subscriptionAuditPriceHikes'), {'count': '$count'});
  String subscriptionAuditAllSubscriptions(int count) =>
      _format(_t('subscriptionAuditAllSubscriptions'), {'count': '$count'});
  String get subscriptionAuditNextCharge => _t('subscriptionAuditNextCharge');
  String get subscriptionAuditWarning => _t('subscriptionAuditWarning');
  String get subscriptionAuditCritical => _t('subscriptionAuditCritical');
  String subscriptionAuditDetectedOn(String date) =>
      _format(_t('subscriptionAuditDetectedOn'), {'date': date});
  String get subscriptionAuditEmptyTitle => _t('subscriptionAuditEmptyTitle');
  String get subscriptionAuditEmptySubtitle => _t('subscriptionAuditEmptySubtitle');
  String get subscriptionAuditScanNow => _t('subscriptionAuditScanNow');
  String get subscriptionAuditError => _t('subscriptionAuditError');

  // Settings & profile
  String get importSubtitle => _t('importSubtitle');
  String get deleteAll => _t('deleteAll');
  String get deleteAllSubtitle => _t('deleteAllSubtitle');
  String get deleteEverythingTitle => _t('deleteEverythingTitle');
  String get deleteEverythingBody => _t('deleteEverythingBody');
  String get cancel => _t('cancel');
  String get deleteEverything => _t('deleteEverything');
  String get editProfile => _t('editProfile');
  String get name => _t('name');
  String get monthlyIncome => _t('monthlyIncome');
  String get monthStarts => _t('monthStarts');
  String get profileIncome => _t('profileIncome');

  String _format(String template, Map<String, String> params) {
    var result = template;
    params.forEach((key, value) {
      result = result.replaceAll('{$key}', value);
    });
    return result;
  }
}

/// AppStrings LocalizationsDelegate for Flutter.
class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppStrings.supportedLanguageCodes.contains(locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) async =>
      AppStrings(locale.languageCode);

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

const _english = <String, String>{
  'appName': 'Arabinda Money',
  'quickAddTooltip': 'Quick add (3 taps, long-press for voice)',
  'navHome': 'Home',
  'navTransactions': 'History',
  'navBudgets': 'Budgets',
  'navLoans': 'Loans',
  'navAssets': 'Assets',
  'navReports': 'Reports',
  'quickAdd': 'Quick add',
  'editEntry': 'Edit entry',
  'delete': 'Delete',
  'close': 'Close',
  'spend': 'Spend',
  'income': 'Income',
  'move': 'Transfer',
  'account': 'Account',
  'from': 'From',
  'to': 'To',
  'noteHint': 'Note — “swiggy lunch” works too',
  'today': 'Today',
  'yesterday': 'Yesterday',
  'save': 'Save',
  'saveIncome': 'Save income • {amount}',
  'saveTransfer': 'Save transfer • {amount}',
  'saveExpense': 'Save expense • {amount}',
  'smartMatch': 'Smart match: {name}',
  'saved': 'Saved {amount}',
  'savedExpense': 'Saved expense',
  'settingsTooltip': 'Settings',
  'remindersTooltip': 'Reminders',
  'privacyTooltip': 'Privacy mode',
  'recentActivity': 'Recent activity',
  'welcomeBack': 'Welcome back',
  'seeAll': 'See all',
  'noTransactions': 'No transactions yet',
  'noTransactionsMessage':
      'Tap + — adding an expense takes 3 taps and under 5 seconds.',
  'greetingMorning': 'Good morning',
  'greetingAfternoon': 'Good afternoon',
  'greetingEvening': 'Good evening',
  'greetingNight': 'Good night',
  // Recurring detection
  'recurringDetectionTitle': 'Recurring bills',
  'recurringDetectionEmptyTitle': 'No recurring patterns found',
  'recurringDetectionEmptySubtitle':
      'We scanned your transactions but found no clear recurring patterns yet. Add more transactions or try again later.',
  'recurringDetectionScanNow': 'Scan again',
  'recurringDetectionError': 'Could not detect patterns',
  'recurringDetectionCreateReminder': 'Create reminder',
  'recurringDetectionNextOccurrences': 'Next predicted dates',
  'dismiss': 'Dismiss',
  'retry': 'Retry',
  'refresh': 'Refresh',
  // Subscription audit
  'subscriptionAuditTitle': 'Subscription auditor',
  'subscriptionAuditSummaryTitle': 'Subscription summary',
  'subscriptionAuditSummarySubtitle': '{count} active subscriptions',
  'subscriptionAuditMonthlyTotal': 'Monthly total',
  'subscriptionAuditActiveCount': 'Active',
  'subscriptionAuditAlertsFound': '{count} price hike{count == 1 ? "" : "s"} detected',
  'subscriptionAuditPriceHikes': 'Price hikes ({count})',
  'subscriptionAuditAllSubscriptions': 'All subscriptions ({count})',
  'subscriptionAuditNextCharge': 'Next charge',
  'subscriptionAuditWarning': 'Warning',
  'subscriptionAuditCritical': 'Critical',
  'subscriptionAuditDetectedOn': 'Detected on {date}',
  'subscriptionAuditEmptyTitle': 'No subscriptions found',
  'subscriptionAuditEmptySubtitle':
      'We scanned for recurring subscriptions but didn\'t find any. Add more transactions or try again later.',
  'subscriptionAuditScanNow': 'Scan again',
  'subscriptionAuditError': 'Could not audit subscriptions',
  // Settings & profile
  'importSubtitle': 'Import from spreadsheet export',
  'deleteAll': 'Delete all my data',
  'deleteAllSubtitle': 'Wipes everything on this device',
  'deleteEverythingTitle': 'Delete all my data?',
  'deleteEverythingBody':
      'Every transaction, account, loan, card and setting on this device will be permanently deleted. This cannot be undone.',
  'cancel': 'Cancel',
  'deleteEverything': 'Delete everything',
  'editProfile': 'Edit profile',
  'name': 'Name',
  'monthlyIncome': 'Monthly income',
  'monthStarts': 'Month starts',
  'profileIncome': 'Income {amount} • month {day}',
};

const _hindi = <String, String>{
  'quickAddTooltip': 'तुरंत जोड़ें (3 टैप, देर तक दबाएँ आवाज़ के लिए)',
  'navHome': 'होम',
  'navTransactions': 'लेनदेन',
  'navBudgets': 'बजट',
  'navLoans': 'लोन',
  'navAssets': 'एसेट्स',
  'navReports': 'रिपोर्ट्स',
  'quickAdd': 'तुरंत जोड़ें',
  'editEntry': 'प्रविष्टि संपादित करें',
  'delete': 'हटाएँ',
  'close': 'बंद करें',
  'spend': 'खर्च',
  'income': 'आय',
  'move': 'ट्रांसफर',
  'account': 'खाता',
  'from': 'से',
  'to': 'में',
  'noteHint': 'नोट — “swiggy lunch” भी चलेगा',
  'today': 'आज',
  'yesterday': 'कल',
  'save': 'सहेजें',
  'saveIncome': 'आय सहेजें • {amount}',
  'saveTransfer': 'ट्रांसफर सहेजें • {amount}',
  'saveExpense': 'खर्च सहेजें • {amount}',
  'smartMatch': 'स्मार्ट मैच: {name}',
  'saved': '{amount} सहेजा गया',
  'savedExpense': 'खर्च सहेजा गया',
  'settingsTooltip': 'सेटिंग्स',
  'remindersTooltip': 'रिमाइंडर',
  'privacyTooltip': 'गोपनीयता मोड',
  'recentActivity': 'हाल की गतिविधि',
  'welcomeBack': 'वापस स्वागत है',
  'seeAll': 'सब देखें',
  'noTransactions': 'अभी कोई लेन-देन नहीं',
  'noTransactionsMessage':
      '+ बटन दबाएँ — खर्च जोड़ने में 3 टैप और 5 सेकंड से कम लगते हैं।',
  'greetingMorning': 'सुप्रभात',
  'greetingAfternoon': 'नमस्कार',
  'greetingEvening': 'शुभ संध्या',
  'greetingNight': 'शुभ रात्रि',
  // Recurring detection
  'recurringDetectionTitle': 'आवर्ती बिल',
  'recurringDetectionEmptyTitle': 'कोई आवर्ती पैटर्न नहीं मिला',
  'recurringDetectionEmptySubtitle':
      'हमने आपके लेन-देन स्कैन किए लेकिन अभी तक कोई स्पष्ट आवर्ती पैटर्न नहीं मिला। और लेन-देन जोड़ें या बाद में फिर से कोशिश करें।',
  'recurringDetectionScanNow': 'फिर से स्कैन करें',
  'recurringDetectionError': 'पैटर्न का पता नहीं लगा सके',
  'recurringDetectionCreateReminder': 'रिमाइंडर बनाएँ',
  'recurringDetectionNextOccurrences': 'अगली अनुमानित तिथियाँ',
  'dismiss': 'खारिज करें',
  'retry': 'पुनः प्रयास करें',
  'refresh': 'ताज़ा करें',
  // Subscription audit
  'subscriptionAuditTitle': 'सब्सक्रिप्शन ऑडिटर',
  'subscriptionAuditSummaryTitle': 'सब्सक्रिप्शन सारांश',
  'subscriptionAuditSummarySubtitle': '{count} सक्रिय सब्सक्रिप्शन',
  'subscriptionAuditMonthlyTotal': 'मासिक कुल',
  'subscriptionAuditActiveCount': 'सक्रिय',
  'subscriptionAuditAlertsFound': '{count} मूल्य वृद्धि का पता चला',
  'subscriptionAuditPriceHikes': 'मूल्य वृद्धि ({count})',
  'subscriptionAuditAllSubscriptions': 'सभी सब्सक्रिप्शन ({count})',
  'subscriptionAuditNextCharge': 'अगला चार्ज',
  'subscriptionAuditWarning': 'चेतावनी',
  'subscriptionAuditCritical': 'गंभीर',
  'subscriptionAuditDetectedOn': '{date} को पता चला',
  'subscriptionAuditEmptyTitle': 'कोई सब्सक्रिप्शन नहीं मिला',
  'subscriptionAuditEmptySubtitle':
      'हमने आवर्ती सब्सक्रिप्शन के लिए स्कैन किया लेकिन कोई नहीं मिला। और लेन-देन जोड़ें या बाद में फिर से कोशिश करें।',
  'subscriptionAuditScanNow': 'फिर से स्कैन करें',
  'subscriptionAuditError': 'सब्सक्रिप्शन ऑडिट नहीं कर सके',
};

const _odia = <String, String>{
  'quickAddTooltip': 'ତୁରନ୍ତ ଯୋଡ଼ନ୍ତୁ (3 ଟ୍ୟାପ୍, ଦୀର୍ଘ ଦବାନ୍ତୁ ଭଏସ୍ ପାଇଁ)',
  'navHome': 'ହୋମ୍',
  'navTransactions': 'ଲେନଦେନ',
  'navBudgets': 'ବଜେଟ୍',
  'navLoans': 'ଋଣ',
  'navAssets': 'ସମ୍ପତ୍ତି',
  'navReports': 'ରିପୋର୍ଟ',
  'quickAdd': 'ତୁରନ୍ତ ଯୋଡ଼ନ୍ତୁ',
  'editEntry': 'ଏଣ୍ଟ୍ରି ସମ୍ପାଦନ',
  'delete': 'ଲିଭାନ୍ତୁ',
  'close': 'ବନ୍ଦ କରନ୍ତୁ',
  'spend': 'ଖର୍ଚ୍ଚ',
  'income': 'ଆୟ',
  'move': 'ସ୍ଥାନାନ୍ତର',
  'account': 'ଖାତା',
  'from': 'ରୁ',
  'to': 'କୁ',
  'noteHint': 'ନୋଟ୍ — “swiggy lunch” ମଧ୍ୟ ଚାଲିବ',
  'today': 'ଆଜି',
  'yesterday': 'ଗତକାଲି',
  'save': 'ସେଭ୍ କରନ୍ତୁ',
  'saveIncome': 'ଆୟ ସେଭ୍ କରନ୍ତୁ • {amount}',
  'saveTransfer': 'ସ୍ଥାନାନ୍ତର ସେଭ୍ କରନ୍ତୁ • {amount}',
  'saveExpense': 'ଖର୍ଚ୍ଚ ସେଭ୍ କରନ୍ତୁ • {amount}',
  'smartMatch': 'ସ୍ମାର୍ଟ ମ୍ୟାଚ୍: {name}',
  'saved': '{amount} ସେଭ୍ ହେଲା',
  'savedExpense': 'ଖର୍ଚ୍ଚ ସେଭ୍ ହେଲା',
  'settingsTooltip': 'ସେଟିଂସ୍',
  'remindersTooltip': 'ରିମାଇଣ୍ଡର',
  'privacyTooltip': 'ଗୋପନୀୟତା ମୋଡ୍',
  'recentActivity': 'ସମ୍ପ୍ରତି କାର୍ଯ୍ୟକଳାପ',
  'welcomeBack': 'ପୁଣି ସ୍ୱାଗତ',
  'seeAll': 'ସବୁ ଦେଖନ୍ତୁ',
  'noTransactions': 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ଲେନଦେନ ନାହିଁ',
  'noTransactionsMessage':
      '+ ବଟନ୍ ଦବାନ୍ତୁ — ଖର୍ଚ୍ଚ ଯୋଡ଼ିବାକୁ ୩ ଟ୍ୟାପ୍ ଓ ୫ ସେକେଣ୍ଡରୁ କମ୍ ଲାଗେ।',
  'greetingMorning': 'ଶୁଭ ସକାଳ',
  'greetingAfternoon': 'ଶୁଭ ଅପରାହ୍ନ',
  'greetingEvening': 'ଶୁଭ ସନ୍ଧ୍ୟା',
  'greetingNight': 'ଶୁଭ ରାତ୍ରି',
  // Recurring detection
  'recurringDetectionTitle': 'ଆବର୍ତ୍ତୀ ବିଲ୍',
  'recurringDetectionEmptyTitle': 'କୌଣସି ଆବର୍ତ୍ତୀ ପ୍ୟାଟର୍ଣ୍ଣ ମିଳିଲା ନାହିଁ',
  'recurringDetectionEmptySubtitle':
      'ଆମେ ଆପଣଙ୍କ ଲେନଦେନ ସ୍କାନ୍ କଲୁ କିନ୍ତୁ ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ସ୍ପଷ୍ଟ ଆବର୍ତ୍ତୀ ପ୍ୟାଟର୍ଣ୍ଣ ମିଳିଲା ନାହିଁ। ଅଧିକ ଲେନଦେନ ଯୋଡ଼ନ୍ତୁ କିମ୍ବା ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  'recurringDetectionScanNow': 'ପୁଣି ସ୍କାନ୍ କରନ୍ତୁ',
  'recurringDetectionError': 'ପ୍ୟାଟର୍ଣ୍ଣ ପତା କରିପାରିଲା ନାହିଁ',
  'recurringDetectionCreateReminder': 'ରିମାଇଣ୍ଡର ତିଆରି କରନ୍ତୁ',
  'recurringDetectionNextOccurrences': 'ପରବର୍ତ୍ତୀ ଆନୁମାନିକ ତାରିଖ',
  'dismiss': 'ଖାରିଜ କରନ୍ତୁ',
  'retry': 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ',
  'refresh': 'ତାଜା କରନ୍ତୁ',
  // Subscription audit
  'subscriptionAuditTitle': 'ସବସ୍କ୍ରିପସନ ଅଡିଟର',
  'subscriptionAuditSummaryTitle': 'ସବସ୍କ୍ରିପସନ ସାରାଂଶ',
  'subscriptionAuditSummarySubtitle': '{count} ସକ୍ରିୟ ସବସ୍କ୍ରିପସନ',
  'subscriptionAuditMonthlyTotal': 'ମାସିକ ମୋଟ',
  'subscriptionAuditActiveCount': 'ସକ୍ରିୟ',
  'subscriptionAuditAlertsFound': '{count} ମୂଲ୍ୟ ବୃଦ୍ଧି ପତା କରାଯାଇଛି',
  'subscriptionAuditPriceHikes': 'ମୂଲ୍ୟ ବୃଦ୍ଧି ({count})',
  'subscriptionAuditAllSubscriptions': 'ସବୁ ସବସ୍କ୍ରିପସନ ({count})',
  'subscriptionAuditNextCharge': 'ପରବର୍ତ୍ତୀ ଚାର୍ଜ',
  'subscriptionAuditWarning': 'ଚେତାବନୀ',
  'subscriptionAuditCritical': 'ଗୁରୁତର',
  'subscriptionAuditDetectedOn': '{date} ରେ ପତା କରାଯାଇଛି',
  'subscriptionAuditEmptyTitle': 'କୌଣସି ସବସ୍କ୍ରିପସନ ମିଳିଲା ନାହିଁ',
  'subscriptionAuditEmptySubtitle':
      'ଆମେ ଆବର୍ତ୍ତି ସବସ୍କ୍ରିପସନ ପାଇଁ ସ୍କାନ୍ କଲାମ କିନ୍ତୁ କୌଣସି ମିଳିଲା ନାହିଁ। ଅଧିକ ଲେନଦେନ ଯୋଡ଼ନ୍ତୁ କିମ୍ବା ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  'subscriptionAuditScanNow': 'ପୁଣି ସ୍କାନ୍ କରନ୍ତୁ',
  'subscriptionAuditError': 'ସବସ୍କ୍ରିପସନ ଅଡିଟ କରିପାରିଲା ନାହିଁ',
};
