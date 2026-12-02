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

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ??
      AppStrings(Localizations.localeOf(context).languageCode);

  Map<String, String> get _table => switch (languageCode) {
    'hi' => _hindi,
    'or' => _odia,
    _ => _english,
  };

  String _t(String key) => _table[key] ?? _english[key] ?? key;

  String get appName => _t('appName');
  String get quickAddTooltip => _t('quickAddTooltip');
  String get navHome => _t('navHome');
  String get navTransactions => _t('navTransactions');
  String get navBudgets => _t('navBudgets');
  String get navLoans => _t('navLoans');
  String get navGold => _t('navGold');
  String get navReports => _t('navReports');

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
  String get undo => _t('undo');

  String saveIncome(String amount) =>
      _t('saveIncome').replaceFirst('{amount}', amount);
  String saveTransfer(String amount) =>
      _t('saveTransfer').replaceFirst('{amount}', amount);
  String saveExpense(String amount) =>
      _t('saveExpense').replaceFirst('{amount}', amount);
  String smartMatch(String name) =>
      _t('smartMatch').replaceFirst('{name}', name);
  String saved(String amount) => _t('saved').replaceFirst('{amount}', amount);
  String updated(String amount) =>
      _t('updated').replaceFirst('{amount}', amount);
  String deleted(String amount) =>
      _t('deleted').replaceFirst('{amount}', amount);
  String repeated(String amount) =>
      _t('repeated').replaceFirst('{amount}', amount);
  String get entryRemoved => _t('entryRemoved');
  String get changeReverted => _t('changeReverted');
  String get restored => _t('restored');

  String get welcomeBack => _t('welcomeBack');
  String get enterPin => _t('enterPin');
  String get forgotPin => _t('forgotPin');
  String get wrongPin => _t('wrongPin');
  String tooManyAttempts(int seconds) =>
      _t('tooManyAttempts').replaceFirst('{seconds}', '$seconds');
  String get biometricIncomplete => _t('biometricIncomplete');
  String get forgotPinTitle => _t('forgotPinTitle');
  String get forgotPinBody => _t('forgotPinBody');
  String get eraseEverything => _t('eraseEverything');
  String get backToPin => _t('backToPin');
  String resetFailed(String error) =>
      _t('resetFailed').replaceFirst('{error}', error);

  String get settings => _t('settings');
  String get appearance => _t('appearance');
  String get privacySecurity => _t('privacySecurity');
  String get data => _t('data');
  String get privacyMode => _t('privacyMode');
  String get privacyModeSubtitle => _t('privacyModeSubtitle');
  String get amoled => _t('amoled');
  String get amoledSubtitle => _t('amoledSubtitle');
  String get accent => _t('accent');
  String get systemTheme => _t('systemTheme');
  String get lightTheme => _t('lightTheme');
  String get darkTheme => _t('darkTheme');
  String get language => _t('language');
  String get languageSubtitle => _t('languageSubtitle');
  String get languageSheetTitle => _t('languageSheetTitle');
  String get languageBetaNote => _t('languageBetaNote');
  String get demoData => _t('demoData');
  String get demoDataSubtitle => _t('demoDataSubtitle');
  String get exportCsvPdf => _t('exportCsvPdf');
  String get exportSubtitle => _t('exportSubtitle');
  String get encryptedBackup => _t('encryptedBackup');
  String get backupSubtitle => _t('backupSubtitle');
  String get importCsv => _t('importCsv');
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
  String profileIncome(String amount, int day) => _t(
    'profileIncome',
  ).replaceFirst('{amount}', amount).replaceFirst('{day}', '$day');
  String get settingsTooltip => _t('settingsTooltip');
  String get remindersTooltip => _t('remindersTooltip');
  String get privacyTooltip => _t('privacyTooltip');

  String get recentActivity => _t('recentActivity');
  String get seeAll => _t('seeAll');
  String get noTransactions => _t('noTransactions');
  String get noTransactionsMessage => _t('noTransactionsMessage');

  // Recurring detection
  String get recurringDetectionTitle => _t('recurringDetectionTitle');
  String get recurringDetectionEmptyTitle => _t('recurringDetectionEmptyTitle');
  String get recurringDetectionEmptySubtitle =>
      _t('recurringDetectionEmptySubtitle');
  String get recurringDetectionScanNow => _t('recurringDetectionScanNow');
  String get recurringDetectionError => _t('recurringDetectionError');
  String get recurringDetectionCreateReminder =>
      _t('recurringDetectionCreateReminder');
  String get recurringDetectionNextOccurrences =>
      _t('recurringDetectionNextOccurrences');
  String get dismiss => _t('dismiss');
  String get retry => _t('retry');
  String get refresh => _t('refresh');

  String greeting(int hour) {
    if (hour >= 5 && hour < 12) return _t('greetingMorning');
    if (hour >= 12 && hour < 17) return _t('greetingAfternoon');
    if (hour >= 17 && hour < 21) return _t('greetingEvening');
    return _t('greetingNight');
  }
}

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
  'navTransactions': 'Txns',
  'navBudgets': 'Budgets',
  'navLoans': 'Loans',
  'navGold': 'Gold',
  'navReports': 'Reports',
  'quickAdd': 'Quick add',
  'editEntry': 'Edit entry',
  'delete': 'Delete',
  'close': 'Close',
  'spend': 'Spend',
  'income': 'Income',
  'move': 'Move',
  'account': 'Account',
  'from': 'From',
  'to': 'To',
  'noteHint': 'Note — “swiggy lunch” works',
  'today': 'Today',
  'yesterday': 'Yesterday',
  'save': 'Save',
  'saveIncome': 'Save income • {amount}',
  'saveTransfer': 'Save transfer • {amount}',
  'saveExpense': 'Save expense • {amount}',
  'smartMatch': 'Smart match: {name}',
  'saved': 'Saved {amount}',
  'updated': 'Updated {amount}',
  'deleted': 'Deleted {amount}',
  'repeated': 'Repeated {amount}',
  'entryRemoved': 'Entry removed',
  'changeReverted': 'Change reverted',
  'restored': 'Restored',
  'undo': 'Undo',
  'welcomeBack': 'Welcome back',
  'enterPin': 'Enter your 4-digit PIN',
  'forgotPin': 'Forgot PIN?',
  'wrongPin': 'Wrong PIN. Try again.',
  'tooManyAttempts': 'Too many attempts. Try again in {seconds}s',
  'biometricIncomplete': 'Biometric unlock did not complete',
  'forgotPinTitle': 'Forgot your PIN?',
  'forgotPinBody':
      'The PIN protects an encryption key held by Android and cannot be '
      'recovered. The only way back in is to erase every transaction, '
      'account and setting on this phone, then start fresh.\n\n'
      'If you made an encrypted backup, you can restore it after setting '
      'up the app again — you will need its passphrase.',
  'eraseEverything': 'Erase everything and reset',
  'backToPin': 'Back to PIN',
  'resetFailed': 'Could not reset: {error}',
  'settings': 'Settings',
  'appearance': 'Appearance',
  'privacySecurity': 'Privacy & security',
  'data': 'Data',
  'privacyMode': 'Privacy mode',
  'privacyModeSubtitle': 'Hide all amounts behind ••••',
  'amoled': 'AMOLED black',
  'amoledSubtitle': 'True black in dark mode',
  'accent': 'Accent',
  'systemTheme': 'System',
  'lightTheme': 'Light',
  'darkTheme': 'Dark',
  'language': 'Language',
  'languageSubtitle': 'English, हिन्दी, ଓଡ଼ିଆ (beta)',
  'languageSheetTitle': 'App language',
  'languageBetaNote':
      'Hindi and Odia currently cover the main navigation, quick entry, the '
      'lock screen and this Settings page. Other screens remain in '
      'English for now.',
  'demoData': 'Demo data',
  'demoDataSubtitle':
      'Adds ₹-realistic sample transactions to try charts & reports',
  'exportCsvPdf': 'Export CSV / PDF',
  'exportSubtitle': 'Monthly, yearly or all-time statement',
  'encryptedBackup': 'Encrypted backup',
  'backupSubtitle': 'Save or restore a passphrase-locked .ambackup file',
  'importCsv': 'Import from CSV',
  'importSubtitle': 'Add transactions from a spreadsheet export',
  'deleteAll': 'Delete all my data',
  'deleteAllSubtitle': 'Erases everything on this device',
  'deleteEverythingTitle': 'Delete all my data?',
  'deleteEverythingBody':
      'Every transaction, account, loan, card and setting on this device will '
      'be erased permanently. This cannot be undone.',
  'cancel': 'Cancel',
  'deleteEverything': 'Delete everything',
  'editProfile': 'Edit profile',
  'name': 'Name',
  'monthlyIncome': 'Monthly income',
  'monthStarts': 'Month starts',
  'profileIncome': 'Income {amount} • month starts {day}',
  'settingsTooltip': 'Settings',
  'remindersTooltip': 'Reminders',
  'privacyTooltip': 'Privacy mode',
  'recentActivity': 'Recent activity',
  'seeAll': 'See all',
  'noTransactions': 'No transactions yet',
  'noTransactionsMessage':
      'Tap the + button — adding an expense takes 3 taps and under 5 seconds.',
  'greetingMorning': 'Good morning',
  'greetingAfternoon': 'Good afternoon',
  'greetingEvening': 'Good evening',
  'greetingNight': 'Good night',
  // Recurring detection
  'recurringDetectionTitle': 'Recurring bills',
  'recurringDetectionEmptyTitle': 'No recurring patterns found',
  'recurringDetectionEmptySubtitle':
      'We scanned your transactions but didn\'t find any clear recurring patterns yet. Add more transactions or try again later.',
  'recurringDetectionScanNow': 'Scan again',
  'recurringDetectionError': 'Could not detect patterns',
  'recurringDetectionCreateReminder': 'Create reminder',
  'recurringDetectionNextOccurrences': 'Next predicted dates',
  'dismiss': 'Dismiss',
  'retry': 'Retry',
  'refresh': 'Refresh',
};

const _hindi = <String, String>{
  'quickAddTooltip': 'तुरंत जोड़ें (3 टैप, देर तक दबाएँ आवाज़ के लिए)',
  'navHome': 'होम',
  'navTransactions': 'लेन-देन',
  'navBudgets': 'बजट',
  'navLoans': 'लोन',
  'navGold': 'सोना',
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
  'saved': 'सहेजा गया {amount}',
  'updated': 'अपडेट किया गया {amount}',
  'deleted': 'हटाया गया {amount}',
  'repeated': 'दोहराया गया {amount}',
  'entryRemoved': 'प्रविष्टि हटाई गई',
  'changeReverted': 'बदलाव वापस लिया गया',
  'restored': 'बहाल किया गया',
  'undo': 'वापस लाएँ',
  'welcomeBack': 'वापस स्वागत है',
  'enterPin': 'अपना 4-अंकों का PIN डालें',
  'forgotPin': 'PIN भूल गए?',
  'wrongPin': 'गलत PIN। फिर से कोशिश करें।',
  'tooManyAttempts': 'बहुत अधिक प्रयास। {seconds} सेकंड बाद कोशिश करें',
  'biometricIncomplete': 'बायोमेट्रिक अनलॉक पूरा नहीं हुआ',
  'forgotPinTitle': 'अपना PIN भूल गए?',
  'forgotPinBody':
      'PIN एक एन्क्रिप्शन कुंजी की सुरक्षा करता है जो Android के पास रहती है '
      'और बहाल नहीं की जा सकती। वापस आने का एकमात्र तरीका इस फ़ोन का हर '
      'लेन-देन, खाता और सेटिंग हमेशा के लिए मिटाकर नई शुरुआत करना है।\n\n'
      'यदि आपने एन्क्रिप्टेड बैकअप बनाया है, तो ऐप फिर से सेट करने के बाद '
      'उसे बहाल कर सकते हैं — उसका पासफ़्रेज़ चाहिए होगा।',
  'eraseEverything': 'सब कुछ मिटाकर रीसेट करें',
  'backToPin': 'PIN पर वापस',
  'resetFailed': 'रीसेट नहीं हो सका: {error}',
  'settings': 'सेटिंग्स',
  'appearance': 'रूप',
  'privacySecurity': 'गोपनीयता और सुरक्षा',
  'data': 'डेटा',
  'privacyMode': 'गोपनीयता मोड',
  'privacyModeSubtitle': 'सभी राशियाँ •••• में छिपाएँ',
  'amoled': 'AMOLED काला',
  'amoledSubtitle': 'डार्क मोड में पूरा काला',
  'accent': 'रंग',
  'systemTheme': 'सिस्टम',
  'lightTheme': 'हल्का',
  'darkTheme': 'गहरा',
  'language': 'भाषा',
  'languageSubtitle': 'English, हिन्दी, ଓଡ଼ିଆ (बीटा)',
  'languageSheetTitle': 'ऐप की भाषा',
  'languageBetaNote':
      'हिन्दी और उड़िया अभी मुख्य नेविगेशन, तुरंत प्रविष्टि, लॉक स्क्रीन और '
      'इस सेटिंग्स पृष्ठ को कवर करते हैं। बाकी स्क्रीन अभी अंग्रेज़ी में हैं।',
  'demoData': 'डेमो डेटा',
  'demoDataSubtitle': 'चार्ट और रिपोर्ट आज़माने के लिए नमूना लेन-देन जोड़ता है',
  'exportCsvPdf': 'CSV / PDF निर्यात करें',
  'exportSubtitle': 'मासिक, वार्षिक या सर्वकालिक विवरण',
  'encryptedBackup': 'एन्क्रिप्टेड बैकअप',
  'backupSubtitle':
      'पासफ़्रेज़ से सुरक्षित .ambackup फ़ाइल सहेजें या बहाल करें',
  'importCsv': 'CSV से आयात करें',
  'importSubtitle': 'स्प्रेडशीट निर्यात से लेन-देन जोड़ें',
  'deleteAll': 'मेरा सारा डेटा हटाएँ',
  'deleteAllSubtitle': 'इस डिवाइस का सब कुछ मिटा देता है',
  'deleteEverythingTitle': 'मेरा सारा डेटा हटाएँ?',
  'deleteEverythingBody':
      'इस डिवाइस का हर लेन-देन, खाता, लोन, कार्ड और सेटिंग हमेशा के लिए मिट '
      'जाएगा। इसे वापस नहीं लाया जा सकता।',
  'cancel': 'रद्द करें',
  'deleteEverything': 'सब कुछ हटाएँ',
  'editProfile': 'प्रोफ़ाइल संपादित करें',
  'name': 'नाम',
  'monthlyIncome': 'मासिक आय',
  'monthStarts': 'महीना शुरू होता है',
  'profileIncome': 'आय {amount} • महीना {day} से',
  'settingsTooltip': 'सेटिंग्स',
  'remindersTooltip': 'रिमाइंडर',
  'privacyTooltip': 'गोपनीयता मोड',
  'recentActivity': 'हाल की गतिविधि',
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
};

const _odia = <String, String>{
  'quickAddTooltip': 'ଶୀଘ୍ର ଯୋଡ଼ନ୍ତୁ (୩ ଟ୍ୟାପ୍, ସ୍ୱର ପାଇଁ ଦୀର୍ଘ ଦବାନ୍ତୁ)',
  'navHome': 'ହୋମ',
  'navTransactions': 'ଲେନଦେନ',
  'navBudgets': 'ବଜେଟ',
  'navLoans': 'ଲୋନ',
  'navGold': 'ସୋନା',
  'navReports': 'ରିପୋର୍ଟ',
  'quickAdd': 'ଶୀଘ୍ର ଯୋଡ଼ନ୍ତୁ',
  'editEntry': 'ଏଣ୍ଟ୍ରି ସମ୍ପାଦନ କରନ୍ତୁ',
  'delete': 'ଡିଲିଟ୍',
  'close': 'ବନ୍ଦ କରନ୍ତୁ',
  'spend': 'ଖର୍ଚ୍ଚ',
  'income': 'ଆୟ',
  'move': 'ସ୍ଥାନାନ୍ତର',
  'account': 'ଖାତା',
  'from': 'ଠାରୁ',
  'to': 'କୁ',
  'noteHint': 'ନୋଟ୍ — “swiggy lunch” ମଧ୍ୟ ଚଲିବ',
  'today': 'ଆଜି',
  'yesterday': 'ଗତକାଲି',
  'save': 'ସେଭ୍ କରନ୍ତୁ',
  'saveIncome': 'ଆୟ ସେଭ୍ • {amount}',
  'saveTransfer': 'ସ୍ଥାନାନ୍ତର ସେଭ୍ • {amount}',
  'saveExpense': 'ଖର୍ଚ୍ଚ ସେଭ୍ • {amount}',
  'smartMatch': 'ସ୍ମାର୍ଟ ମ୍ୟାଚ୍: {name}',
  'saved': 'ସେଭ୍ ହେଲା {amount}',
  'updated': 'ଅପଡେଟ୍ ହେଲା {amount}',
  'deleted': 'ଡିଲିଟ୍ ହେଲା {amount}',
  'repeated': 'ପୁନରାବୃତ୍ତି {amount}',
  'entryRemoved': 'ଏଣ୍ଟ୍ରି ହଟାଗଲା',
  'changeReverted': 'ପରିବର୍ତ୍ତନ ଫେରାଇ ନିଆଗଲା',
  'restored': 'ପୁନଃସ୍ଥାପିତ',
  'undo': 'ପୂର୍ବାବସ୍ଥାକୁ',
  'welcomeBack': 'ସ୍ୱାଗତମ୍',
  'enterPin': 'ଆପଣଙ୍କ ୪-ଅଙ୍କ PIN ଦିଅନ୍ତୁ',
  'forgotPin': 'PIN ଭୁଲିଗଲେ?',
  'wrongPin': 'ଭୁଲ PIN। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  'tooManyAttempts': 'ଅଧିକ ଚେଷ୍ଟା। {seconds} ସେକେଣ୍ଡ ପରେ ଚେଷ୍ଟା କରନ୍ତୁ',
  'biometricIncomplete': 'ବାୟୋମେଟ୍ରିକ୍ ଅନଲକ୍ ସମ୍ପୂର୍ଣ୍ଣ ହେଲା ନାହିଁ',
  'forgotPinTitle': 'ଆପଣଙ୍କ PIN ଭୁଲିଗଲା?',
  'forgotPinBody':
      'PIN ଏକ ଏନକ୍ରିପ୍ଶନ ଚାବିକୁ ସୁରକ୍ଷା ଦିଏ ଯାହା Android ପାଖରେ ରହେ ଏବଂ '
      'ପୁନଃପ୍ରାପ୍ତ ହୋଇପାରିବ ନାହିଁ। ଫେରିବାର ଏକମାତ୍ର ଉପାୟ ହେଲା ଏହି ଫୋନର '
      'ସମସ୍ତ ଲେନଦେନ, ଖାତା ଓ ସେଟିଂ ଚିରକାଳ ପାଇଁ ଲିଭାଇ ନୂଆ ଆରମ୍ଭ କରିବା।\n\n'
      'ଯଦି ଆପଣ ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍ ତିଆରି କରିଛନ୍ତି, ତେବେ ଆପ୍ ପୁଣି ସେଟ୍ '
      'କରିବା ପରେ ତାହା ପୁନଃସ୍ଥାପିତ କରିପାରିବେ — ଏହାର ପାସଫ୍ରେଜ୍ ଆବଶ୍ୟକ ହେବ।',
  'eraseEverything': 'ସବୁ ଲିଭାଇ ରିସେଟ୍ କରନ୍ତୁ',
  'backToPin': 'PIN କୁ ଫେରନ୍ତୁ',
  'resetFailed': 'ରିସେଟ୍ ହୋଇପାରିଲା ନାହିଁ: {error}',
  'settings': 'ସେଟିଂସ୍',
  'appearance': 'ରୂପ',
  'privacySecurity': 'ଗୋପନୀୟତା ଓ ସୁରକ୍ଷା',
  'data': 'ଡାଟା',
  'privacyMode': 'ଗୋପନୀୟତା ମୋଡ୍',
  'privacyModeSubtitle': 'ସମସ୍ତ ରାଶିକୁ •••• ରେ ଲୁଚାନ୍ତୁ',
  'amoled': 'AMOLED କଳା',
  'amoledSubtitle': 'ଡାର୍କ ମୋଡରେ ପୂରା କଳା',
  'accent': 'ରଙ୍ଗ',
  'systemTheme': 'ସିଷ୍ଟମ',
  'lightTheme': 'ହାଲୁକା',
  'darkTheme': 'ଗାଢ଼',
  'language': 'ଭାଷା',
  'languageSubtitle': 'English, हिन्दी, ଓଡ଼ିଆ (ବିଟା)',
  'languageSheetTitle': 'ଆପ୍ ଭାଷା',
  'languageBetaNote':
      'ହିନ୍ଦୀ ଓ ଓଡ଼ିଆ ଏବେ ମୁଖ୍ୟ ନାଭିଗେସନ୍, ଶୀଘ୍ର ଏଣ୍ଟ୍ରି, ଲକ୍ ସ୍କ୍ରିନ୍ ଓ ଏହି '
      'ସେଟିଂସ୍ ପୃଷ୍ଠାକୁ କଭର କରେ। ଅନ୍ୟ ସ୍କ୍ରିନ୍ ଏବେ ଇଂରାଜୀରେ ରହିଛି।',
  'demoData': 'ଡେମୋ ଡାଟା',
  'demoDataSubtitle': 'ଚାର୍ଟ ଓ ରିପୋର୍ଟ ଚେଷ୍ଟା କରିବାକୁ ନମୁନା ଲେନଦେନ ଯୋଡ଼େ',
  'exportCsvPdf': 'CSV / PDF ଏକ୍ସପୋର୍ଟ',
  'exportSubtitle': 'ମାସିକ, ବାର୍ଷିକ କିମ୍ବା ସର୍ବକାଳୀନ ବିବରଣୀ',
  'encryptedBackup': 'ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍',
  'backupSubtitle':
      'ପାସଫ୍ରେଜ୍-ଲକ୍ ହୋଇଥିବା .ambackup ଫାଇଲ୍ ସେଭ୍ କିମ୍ବା ପୁନଃସ୍ଥାପନ କରନ୍ତୁ',
  'importCsv': 'CSV ରୁ ଆମଦାନୀ',
  'importSubtitle': 'ସ୍ପ୍ରେଡସିଟ୍ ଏକ୍ସପୋର୍ଟରୁ ଲେନଦେନ ଯୋଡ଼ନ୍ତୁ',
  'deleteAll': 'ମୋର ସବୁ ଡାଟା ଡିଲିଟ୍ କରନ୍ତୁ',
  'deleteAllSubtitle': 'ଏହି ଡିଭାଇସର ସବୁକିଛି ଲିଭାଇଦିଏ',
  'deleteEverythingTitle': 'ମୋର ସବୁ ଡାଟା ଡିଲିଟ୍ କରିବେ?',
  'deleteEverythingBody':
      'ଏହି ଡିଭାଇସର ପ୍ରତ୍ୟେକ ଲେନଦେନ, ଖାତା, ଲୋନ, କାର୍ଡ ଓ ସେଟିଂ ଚିରକାଳ ପାଇଁ '
      'ଲିଭିଯିବ। ଏହା ଫେରାଇ ଅଣାଯାଇପାରିବ ନାହିଁ।',
  'cancel': 'ବାତିଲ୍',
  'deleteEverything': 'ସବୁ ଡିଲିଟ୍ କରନ୍ତୁ',
  'editProfile': 'ପ୍ରୋଫାଇଲ୍ ସମ୍ପାଦନ',
  'name': 'ନାମ',
  'monthlyIncome': 'ମାସିକ ଆୟ',
  'monthStarts': 'ମାସ ଆରମ୍ଭ',
  'profileIncome': 'ଆୟ {amount} • ମାସ {day} ରୁ',
  'settingsTooltip': 'ସେଟିଂସ୍',
  'remindersTooltip': 'ରିମାଇଣ୍ଡର',
  'privacyTooltip': 'ଗୋପନୀୟତା ମୋଡ୍',
  'recentActivity': 'ସମ୍ପ୍ରତି କାର୍ଯ୍ୟକଳାପ',
  'seeAll': 'ସବୁ ଦେଖନ୍ତୁ',
  'noTransactions': 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ଲେନଦେନ ନାହିଁ',
  'noTransactionsMessage':
      '+ ବଟନ୍ ଦବାନ୍ତୁ — ଖର୍ଚ୍ଚ ଯୋଡ଼ିବାକୁ ୩ ଟ୍ୟାପ୍ ଓ ୫ ସେକେଣ୍ଡରୁ କମ୍ ଲାଗେ।',
  'greetingMorning': 'ଶୁଭ ସକାଳ',
  'greetingAfternoon': 'ଶୁଭ ଅପରାହ୍ନ',
  'greetingEvening': 'ଶୁଭ ସନ୍ଧ୍ୟା',
  'greetingNight': 'ଶୁଭ ରାତ୍ରି',
  // Recurring detection
  'recurringDetectionTitle': 'ପୁନରାବୃତ୍ତି ବିଲ୍',
  'recurringDetectionEmptyTitle': 'କୌଣସି ପୁନରାବୃତ୍ତି ପ୍ୟାଟର୍ନ ମିଳିଲା ନାହିଁ',
  'recurringDetectionEmptySubtitle':
      'ଆମେ ଆପଣଙ୍କ ଲେନଦେନ ସ୍କାନ୍ କରିଛୁ, କିନ୍ତୁ ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ସ୍ପଷ୍ଟ ପୁନରାବୃତ୍ତି ପ୍ୟାଟର୍ନ ମିଳିଲା ନାହିଁ। ଅଧିକ ଲେନଦେନ ଯୋଡ଼ନ୍ତୁ କିମ୍ବା ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  'recurringDetectionScanNow': 'ପୁଣି ସ୍କାନ୍ କରନ୍ତୁ',
  'recurringDetectionError': 'ପ୍ୟାଟର୍ନ ପତା କରିପାରିଲା ନାହିଁ',
  'recurringDetectionCreateReminder': 'ରିମାଇଣ୍ଡର ତିଆରି କରନ୍ତୁ',
  'recurringDetectionNextOccurrences': 'ପରବର୍ତ୍ତୀ ଅନୁମାନିତ ତାରିଖ',
  'dismiss': 'ଖାରିଜ କରନ୍ତୁ',
  'retry': 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ',
  'refresh': 'ତାଜା କରନ୍ତୁ',
};
