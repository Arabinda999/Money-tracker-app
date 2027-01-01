import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';

/// Localization policy (Sprint 2 / Sprint 3).
///
/// The Hindi and Odia tables below are complete for the translated shell
/// (navigation, quick entry, app lock, recurring detection), but the rest of
/// the app — reports, editors, Settings — is still hardcoded English. Exposing
/// a language selector today would mix languages mid-app, which the audit
/// judged worse than an honest English-only release.
///
/// Keep this `false` until translated surfaces cover >90% of user-visible
/// strings; then flip it to `true` to re-enable the selector and locales.
/// As of Wealth Hub + Profile (v1.2.0), this is now `true` — the core flows
/// (Assets Hub, Goals, Net Worth, Profile) all have translations.
const bool kEnablePartialLocalization = true;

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

  /// Active UI language code, updated by [delegate] whenever the app locale
  /// resolves. Context-free formatters such as `AppDate` read this so month
  /// and weekday names follow the in-app language.
  static String currentLanguageCode = 'en';

  final String languageCode;
  AppStrings(this.languageCode);

  Map<String, String> get _table => switch (languageCode) {
    'hi' => _hindi,
    'or' => _odia,
    _ => _english,
  };

  String _t(String key) => _table[key] ?? _english[key] ?? key;

  /// Public lookup for surfaces that build labels from a key (the transaction
  /// period list, for example). Falls back to English, then the key itself.
  String text(String key) => _t(key);

  /// Localizes [key] and fills `{name}` placeholders from [params].
  String format(String key, Map<String, String> params) =>
      _format(_t(key), params);

  /// English key inventory, used by parity tests and translation review.
  static List<String> get allKeys => _english.keys.toList(growable: false);

  /// Static getter to retrieve the localized AppStrings instance.
  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ?? AppStrings('en');

  String get appName => _t('appName');
  String get quickAddTooltip => _t('quickAddTooltip');
  String get navHome => _t('navHome');
  String get navTransactions => _t('navTransactions');
  String get navBudgets => _t('navBudgets');
  String get navGoals => _t('navGoals');
  String get navLoans => _t('navLoans');
  String get navCards => _t('navCards');
  String get navAssets => _t('navAssets');
  String get navReports => _t('navReports');
  String get goldTracker => _t('goldTracker');
  String get goldSummaryTitle => _t('goldSummaryTitle');
  String get goldPurity => _t('goldPurity');
  String get goldRate => _t('goldRate');
  String get goldUpdated => _t('goldUpdated');
  String get goldReturn => _t('goldReturn');
  String get goldHoldings => _t('goldHoldings');
  String get noGoldHoldingsTitle => _t('noGoldHoldingsTitle');
  String get noGoldHoldingsMessage => _t('noGoldHoldingsMessage');
  String get goldPricePerGramLabel => _t('goldPricePerGramLabel');
  String get goldRateStaleManual => _t('goldRateStaleManual');
  String get goldRateStaleHours => _t('goldRateStaleHours');
  String get rateNeverSet => _t('rateNeverSet');
  String get setTodaysRate => _t('setTodaysRate');
  String get enterRateGreaterThanZero => _t('enterRateGreaterThanZero');
  String get goldRateUpdated => _t('goldRateUpdated');
  String get cannotFetchLiveBullionRates => _t('cannotFetchLiveBullionRates');
  String get portfolioValue => _t('portfolioValue');
  String get gainLoss => _t('gainLoss');
  String get returnLabel => _t('returnLabel');
  String get xirr => _t('xirr');
  String get pnl => _t('pnl');
  String get soldHoldings => _t('soldHoldings');
  String get itemsCount => _t('itemsCount');
  String get soldFor => _t('soldFor');
  String get salePricePerGramLabel => _t('salePricePerGramLabel');
  String get holdingDeleted => _t('holdingDeleted');
  // Gold Editor
  String get editGoldHolding => _t('editGoldHolding');
  String get addGoldHolding => _t('addGoldHolding');
  String get weightGrams => _t('weightGrams');
  String get weightHint => _t('weightHint');
  String get enterValidWeight => _t('enterValidWeight');
  String get purchasePricePerGram => _t('purchasePricePerGram');
  String get purchasePriceHint => _t('purchasePriceHint');
  String get enterValidPrice => _t('enterValidPrice');
  String get makingChargesLabel => _t('makingChargesLabel');
  String get makingChargesHint => _t('makingChargesHint');
  String get vendorJeweller => _t('vendorJeweller');
  String get vendorHint => _t('vendorHint');
  String get notesHintGold => _t('notesHintGold');
  String get preview => _t('preview');
  String get goldValueCalc => _t('goldValueCalc');
  String get makingCharges => _t('makingCharges');
  String get totalInvested => _t('totalInvested');
  String get purityAdjustedRate => _t('purityAdjustedRate');
  String get holdingUpdated => _t('holdingUpdated');
  String get holdingAdded => _t('holdingAdded');
  // Wealth Hub
  String get totalAssets => _t('totalAssets');
  String get howTotalAssetsCalculated => _t('howTotalAssetsCalculated');
  String get totalAssetsFormula => _t('totalAssetsFormula');
  String get goldPurityNote => _t('goldPurityNote');
  String get holdingsCounted => _t('holdingsCounted');
  String get newGoal => _t('newGoal');
  String get allocation => _t('allocation');
  String get groups => _t('groups');
  String get topMovers => _t('topMovers');
  String get notUpdated => _t('notUpdated');
  String get wealthHubEmptyTitle => _t('wealthHubEmptyTitle');
  String get wealthHubEmptyMessage => _t('wealthHubEmptyMessage');
  String get holdingsCount => _t('holdingsCount');
  String get assetGroupGoldSilver => _t('assetGroupGoldSilver');
  String get assetGroupDeposits => _t('assetGroupDeposits');
  String get assetGroupMarket => _t('assetGroupMarket');
  String get assetGroupSmallSavings => _t('assetGroupSmallSavings');
  String get assetGroupOther => _t('assetGroupOther');
  String get assetGroupCashBank => _t('assetGroupCashBank');
  String get addAsset => _t('addAsset');
  String get addHolding => _t('addHolding');
  String get overviewTab => _t('overviewTab');
  String get holdingsTab => _t('holdingsTab');
  String get netWorthTab => _t('netWorthTab');
  String get goalsTab => _t('goalsTab');
  String get setGoldRate => _t('setGoldRate');
  String get couldNotLoadHoldings => _t('couldNotLoadHoldings');
  String get error => _t('error');
  String get add => _t('add');

  String entryRemoved() => _t('entryRemoved');
  String saved(String amount) => format(_t('saved'), {'amount': amount});
  String updated(String amount) => format(_t('updated'), {'amount': amount});
  String get undo => _t('undo');

  // Quick Entry (B5 Phase 3)
  String get quickMove => _t('quickMove');
  String get quickSaved => _t('quickSaved');
  String get quickEnterAmount => _t('quickEnterAmount');
  String get quickTapToSet => _t('quickTapToSet');
  String get quickContinueOrEnter => _t('quickContinueOrEnter');
  String get quickNoCategories => _t('quickNoCategories');
  String get quickNoAccounts => _t('quickNoAccounts');
  String get quickCategoryLabel => _t('quickCategoryLabel');
  String get quickDateLabel => _t('quickDateLabel');
  String get quickNoteLabel => _t('quickNoteLabel');
  String get quickNoteFieldSemantic => _t('quickNoteFieldSemantic');
  String get quickTemplates => _t('quickTemplates');
  String get quickReviewAndTapSave => _t('quickReviewAndTapSave');
  String get quickExpense => _t('quickExpense');
  String get goalReview => _t('goalReview');
  String get goalAchievedTitle => _t('goalAchievedTitle');
  String get goalStreakToday => _t('goalStreakToday');
  String goalStreakDays(int days) => format(_t('goalStreakDays'), {'days': '$days'});
  String goalBestStreak(int days) => format(_t('goalBestStreak'), {'days': '$days'});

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
  String get safeToSpend => _t('safeToSpend');
  String get welcomeBack => _t('welcomeBack');
  String get seeAll => _t('seeAll');
  String get savings => _t('savings');
  String get budgetLeft => _t('budgetLeft');
  String get perDay => _t('perDay');
  String get breakdownTitle => _t('breakdownTitle');
  String breakdownExplain(int daysLeft, String monthLabel) =>
      format(_t('breakdownExplain'), {'daysLeft': '$daysLeft', 'monthLabel': monthLabel});
  String get breakdownIncome => _t('breakdownIncome');
  String get breakdownOpeningBalance => _t('breakdownOpeningBalance');
  String get breakdownSpent => _t('breakdownSpent');
  String get breakdownCommitted => _t('breakdownCommitted');
  String get breakdownSavingsTarget => _t('breakdownSavingsTarget');
  String get breakdownLeftToSpend => _t('breakdownLeftToSpend');
  String breakdownPerDay(int daysLeft) => format(_t('breakdownPerDay'), {'daysLeft': '$daysLeft'});
  String get belowZeroWarning => _t('belowZeroWarning');
  String get belowZeroAction => _t('belowZeroAction');
  String daysLeft(int days) => format(_t('daysLeft'), {'days': '$days'});
  String rateStaleHours(int hours) => format(_t('rateStaleHours'), {'hours': '$hours'});
  String rateFreshHours(int hours) => format(_t('rateFreshHours'), {'hours': '$hours'});
  String get addExpense => _t('addExpense');
  String get addIncome => _t('addIncome');
  String get scanSms => _t('scanSms');
  String get importSms => _t('importSms');
  String get smsCaptureTitle => _t('smsCaptureTitle');
  String get smsAccessIsOff => _t('smsAccessIsOff');
  String get smsPermissionRequired => _t('smsPermissionRequired');
  String get smsPermissionDescription => _t('smsPermissionDescription');
  String get smsNothingFound => _t('smsNothingFound');
  String get smsScanAgain => _t('smsScanAgain');
  String get smsPasteInstead => _t('smsPasteInstead');
  String get smsDays7 => _t('smsDays7');
  String get smsDays30 => _t('smsDays30');
  String get smsDays90 => _t('smsDays90');
  String get smsMessageDismissed => _t('smsMessageDismissed');
  String get smsTryAgain => _t('smsTryAgain');
  String get smsAllow => _t('smsAllow');
  String get smsReadOnly => _t('smsReadOnly');
  String get smsOnPhone => _t('smsOnPhone');
  String get smsNothingEntered => _t('smsNothingEntered');
  String get smsBankUpipayment => _t('smsBankUpipayment');
  String get smsPrivacyReadOnly => _t('smsPrivacyReadOnly');
  String get smsParsingOnPhone => _t('smsParsingOnPhone');
  String get smsNothingUntilAdd => _t('smsNothingUntilAdd');
  String get smsOptionalManual => _t('smsOptionalManual');
  String get smsBullet1 => _t('smsBullet1');
  String get smsBullet2 => _t('smsBullet2');
  String get smsBullet3 => _t('smsBullet3');
  String get smsBullet4 => _t('smsBullet4');
  String get noTransactions => _t('noTransactions');
  String get noTransactionsMessage => _t('noTransactionsMessage');
  String get greetingMorning => _t('greetingMorning');
  String get greetingAfternoon => _t('greetingAfternoon');
  String get greetingEvening => _t('greetingEvening');
  String get greetingNight => _t('greetingNight');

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
  String get saveFailed => _t('saveFailed');

  // Subscription audit
  String get subscriptionAuditTitle => _t('subscriptionAuditTitle');
  String get subscriptionAuditSummaryTitle =>
      _t('subscriptionAuditSummaryTitle');
  String subscriptionAuditSummarySubtitle(int count) =>
      format(_t('subscriptionAuditSummarySubtitle'), {'count': '$count'});
  String get subscriptionAuditMonthlyTotal =>
      _t('subscriptionAuditMonthlyTotal');
  String get subscriptionAuditActiveCount => _t('subscriptionAuditActiveCount');
  String subscriptionAuditAlertsFound(int count) =>
      format(_t('subscriptionAuditAlertsFound'), {'count': '$count'});
  String subscriptionAuditPriceHikes(int count) =>
      format(_t('subscriptionAuditPriceHikes'), {'count': '$count'});
  String subscriptionAuditAllSubscriptions(int count) =>
      format(_t('subscriptionAuditAllSubscriptions'), {'count': '$count'});
  String get subscriptionAuditNextCharge => _t('subscriptionAuditNextCharge');
  String get subscriptionAuditWarning => _t('subscriptionAuditWarning');
  String get subscriptionAuditCritical => _t('subscriptionAuditCritical');
  String subscriptionAuditDetectedOn(String date) =>
      format(_t('subscriptionAuditDetectedOn'), {'date': date});
  String get subscriptionAuditEmptyTitle => _t('subscriptionAuditEmptyTitle');
  String get subscriptionAuditEmptySubtitle =>
      _t('subscriptionAuditEmptySubtitle');
  String get subscriptionAuditScanNow => _t('subscriptionAuditScanNow');
  String get subscriptionAuditError => _t('subscriptionAuditError');

  /// Tax pack export
  String get taxPackTitle => _t('taxPackTitle');
  String get taxPackExport => _t('taxPackExport');
  String get taxPackDeductionsSection => _t('taxPackDeductionsSection');
  String get taxPackSection80c => _t('taxPackSection80c');
  String get taxPackSection80d => _t('taxPackSection80d');
  String get taxPackSection24b => _t('taxPackSection24b');
  String get taxPackTotalDeductions => _t('taxPackTotalDeductions');
  String get taxPackExportSuccess => _t('taxPackExportSuccess');
  String get taxPackError => _t('taxPackError');

  /// Localized display/semantics name for the accent swatches, in the same
  /// order as `accentOptions` in `app_theme.dart`.
  String accentName(int index) => _t(switch (index) {
    0 => 'accentIndigo',
    1 => 'accentEmerald',
    2 => 'accentOcean',
    3 => 'accentSunrise',
    4 => 'accentRose',
    _ => 'accentViolet',
  });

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
  String get profileTitle => _t('profileTitle');
  String get unsavedChanges => _t('unsavedChanges');
  String get unsavedChangesBody => _t('unsavedChangesBody');
  String get stay => _t('stay');
  String get leaveAnyway => _t('leaveAnyway');
  String get saveChanges => _t('saveChanges');
  String get chooseFromGallery => _t('chooseFromGallery');
  String get takePhoto => _t('takePhoto');
  String get removePhoto => _t('removePhoto');
  String get clearEmoji => _t('clearEmoji');
  String get nickname => _t('nickname');
  String get tagline => _t('tagline');
  String get riskProfile => _t('riskProfile');
  String get currency => _t('currency');
  String get incomeDay => _t('incomeDay');
  String get moneyProfile => _t('moneyProfile');
  String get insights => _t('insights');
  String get streaksBadges => _t('streaksBadges');
  String get preferences => _t('preferences');
  String get language => _t('language');
  String get theme => _t('theme');
  String get tipsSettingsTooltip => _t('tipsSettingsTooltip');
  String get tipsSettingsTitle => _t('tipsSettingsTitle');
  String get tipsSettingsSubtitle => _t('tipsSettingsSubtitle');
  String get accent => _t('accent');
  String get appLock => _t('appLock');
  String get privacyMode => _t('privacyMode');
  String get notifications => _t('notifications');
  String get exportData => _t('exportData');
  String get importData => _t('importData');
  String get importCsv => _t('importCsv');
  String get importPdf => _t('importPdf');
  String get backupNow => _t('backupNow');
  String get deleteAllData => _t('deleteAllData');
  String get deleteAllDataConfirm => _t('deleteAllDataConfirm');
  String get deleteAllDataSubtitle => _t('deleteAllDataSubtitle');

  // Roadmap quick wins (v2.1.0)
  String get savingsRateTitle => _t('savingsRateTitle');
  String savingsRateKept(int pct) =>
      format(_t('savingsRateKept'), {'pct': '$pct'});
  String savingsRateKeptSub(String saved, String income) =>
      format(_t('savingsRateKeptSub'), {'saved': saved, 'income': income});
  String savingsRateOver(int pct) =>
      format(_t('savingsRateOver'), {'pct': '$pct'});
  String savingsRateOverSub(String income, String spent) =>
      format(_t('savingsRateOverSub'), {'income': income, 'spent': spent});

  String get roundupTitle => _t('roundupTitle');
  String get roundupExplainer => _t('roundupExplainer');
  String get roundupThisMonth => _t('roundupThisMonth');
  String roundupFromExpenses(int count) =>
      format(_t('roundupFromExpenses'), {'count': '$count'});
  String get roundupEmpty => _t('roundupEmpty');
  String get roundupCreateGoal => _t('roundupCreateGoal');
  String get roundupGoalName => _t('roundupGoalName');
  String roundupStepSemantic(String amount) =>
      format(_t('roundupStepSemantic'), {'amount': amount});
  String get roundupReminderTitle => _t('roundupReminderTitle');
  String get roundupReminderSubtitle => _t('roundupReminderSubtitle');
  String get roundupReminderDenied => _t('roundupReminderDenied');
  String get roundupReminderNotificationTitle =>
      _t('roundupReminderNotificationTitle');
  String roundupReminderNotificationBody(String amount) =>
      format(_t('roundupReminderNotificationBody'), {'amount': amount});
  String get roundupReminderChannelName => _t('roundupReminderChannelName');
  String get roundupReminderChannelDesc => _t('roundupReminderChannelDesc');

  String get shareSummaryTooltip => _t('shareSummaryTooltip');
  String shareSummarySubject(String month) =>
      format(_t('shareSummarySubject'), {'month': month});
  String shareSummaryHeader(String month) =>
      format(_t('shareSummaryHeader'), {'month': month});
  String shareSummarySpent(String amount) =>
      format(_t('shareSummarySpent'), {'amount': amount});
  String shareSummaryIncome(String amount) =>
      format(_t('shareSummaryIncome'), {'amount': amount});
  String shareSummarySaved(String amount, int pct) =>
      format(_t('shareSummarySaved'), {'amount': amount, 'pct': '$pct'});
  String shareSummaryOverspent(String amount) =>
      format(_t('shareSummaryOverspent'), {'amount': amount});
  String shareSummaryTopCategory(String name, String amount) =>
      format(_t('shareSummaryTopCategory'), {'name': name, 'amount': amount});
  String shareSummaryTopMerchant(String name, String amount) =>
      format(_t('shareSummaryTopMerchant'), {'name': name, 'amount': amount});
  String shareSummaryTxCount(int count) =>
      format(_t('shareSummaryTxCount'), {'count': '$count'});
  String shareSummaryDayCount(int count) =>
      format(_t('shareSummaryDayCount'), {'count': '$count'});
  String get shareSummaryFooter => _t('shareSummaryFooter');
  String get shareSummaryEmpty => _t('shareSummaryEmpty');
  String get shareSummaryFailed => _t('shareSummaryFailed');

  // Guided first-run onboarding (roadmap B4 / v2.2.0)
  String onbStepOf(int current, int total) =>
      format(_t('onbStepOf'), {'current': '$current', 'total': '$total'});
  String get onbLanguage => _t('onbLanguage');
  String get onbNamaste => _t('onbNamaste');
  String get onbWelcome => _t('onbWelcome');
  String get onbYourName => _t('onbYourName');
  String get onbNameHint => _t('onbNameHint');
  String get onbNameRequired => _t('onbNameRequired');
  String get onbCurrency => _t('onbCurrency');
  String get onbCurrencyInr => _t('onbCurrencyInr');
  String get onbContinue => _t('onbContinue');
  String get onbBack => _t('onbBack');
  String get onbStartTracking => _t('onbStartTracking');
  String get onbRhythmTitle => _t('onbRhythmTitle');
  String get onbRhythmSubtitle => _t('onbRhythmSubtitle');
  String get onbMonthlyIncomeOptional => _t('onbMonthlyIncomeOptional');
  String get onbIncomeHint => _t('onbIncomeHint');
  String get onbIncomeInvalid => _t('onbIncomeInvalid');
  String get onbMonthStartsOn => _t('onbMonthStartsOn');
  String get onbDay => _t('onbDay');
  String onbDayValue(int day) => format(_t('onbDayValue'), {'day': '$day'});
  String get onbFirstDay => _t('onbFirstDay');
  String get onbPlanTitle => _t('onbPlanTitle');
  String get onbPlanSubtitle => _t('onbPlanSubtitle');
  String get onbFirstBudgetLabel => _t('onbFirstBudgetLabel');
  String get onbBudgetHint => _t('onbBudgetHint');
  String get onbBudgetInvalid => _t('onbBudgetInvalid');
  String get onbDemoTitle => _t('onbDemoTitle');
  String get onbDemoSubtitle => _t('onbDemoSubtitle');
  String get onbStyleTitle => _t('onbStyleTitle');
  String get onbStyleSubtitle => _t('onbStyleSubtitle');
  String get onbTheme => _t('onbTheme');
  String get onbThemeSystem => _t('onbThemeSystem');
  String get onbThemeLight => _t('onbThemeLight');
  String get onbThemeDark => _t('onbThemeDark');
  String get onbAmoledTitle => _t('onbAmoledTitle');
  String get onbAmoledSubtitle => _t('onbAmoledSubtitle');
  String get onbPrivacyTitle => _t('onbPrivacyTitle');
  String get onbPrivacySubtitle => _t('onbPrivacySubtitle');
  String onbAccentLabel(int n) => format(_t('onbAccentLabel'), {'n': '$n'});
  String get onbFinishFailed => _t('onbFinishFailed');

  // Spending forecast (roadmap B1 / v2.2.0)
  String forecastAtPace(String amount) =>
      format(_t('forecastAtPace'), {'amount': amount});
  String forecastBasis(int days) =>
      format(_t('forecastBasis'), {'days': '$days'});
  String forecastSemantic(String amount, int days) =>
      format(_t('forecastSemantic'), {'amount': amount, 'days': '$days'});
  String get forecastSheetTitle => _t('forecastSheetTitle');
  String get forecastSheetExplain => _t('forecastSheetExplain');
  String forecastSheetRow(int elapsed, int total) => format(
    _t('forecastSheetRow'),
    {'elapsed': '$elapsed', 'total': '$total'},
  );

  // "What changed this month" recap (roadmap B2 / v2.2.0)
  String get recapTitle => _t('recapTitle');
  String recapBasis(int days) => format(_t('recapBasis'), {'days': '$days'});
  String recapMore(String amount) =>
      format(_t('recapMore'), {'amount': amount});
  String recapLess(String amount) =>
      format(_t('recapLess'), {'amount': amount});
  String get recapUncategorised => _t('recapUncategorised');
  String recapSemanticRow(String name, String change) =>
      format(_t('recapSemanticRow'), {'name': name, 'change': change});

  // Bill calendar (roadmap B3 / v2.2.0)
  String get billCalendarTitle => _t('billCalendarTitle');
  String get billCalendarIntro => _t('billCalendarIntro');
  String get billCalendarPrevMonth => _t('billCalendarPrevMonth');
  String get billCalendarNextMonth => _t('billCalendarNextMonth');
  String billCalendarToday(String date) =>
      format(_t('billCalendarToday'), {'date': date});
  String billCalendarOn(String date) =>
      format(_t('billCalendarOn'), {'date': date});
  String get billCalendarNothingOnDay => _t('billCalendarNothingOnDay');
  String get billCalendarEmptyMonth => _t('billCalendarEmptyMonth');
  String get billCalendarLoadFailed => _t('billCalendarLoadFailed');
  String get billKindEmi => _t('billKindEmi');
  String get billKindCard => _t('billKindCard');
  String get billKindReminder => _t('billKindReminder');
  String get billOverdue => _t('billOverdue');
  String billDayHas(int n) => format(_t('billDayHas'), {'n': '$n'});
  String get billDayNone => _t('billDayNone');

  // UPI autopay / mandate tracker (roadmap B6 / v2.2.0)
  String get upiMandatesTitle => _t('upiMandatesTitle');
  String get upiMandatesSettingsSubtitle => _t('upiMandatesSettingsSubtitle');
  String get upiMandatesIntro => _t('upiMandatesIntro');
  String get upiMandatesAdd => _t('upiMandatesAdd');
  String upiMandatesSuggestionsTitle(int n) =>
      format(_t('upiMandatesSuggestionsTitle'), {'n': '$n'});
  String get upiMandatesSuggestionsHint => _t('upiMandatesSuggestionsHint');
  String get upiTrack => _t('upiTrack');
  String get upiFromStatement => _t('upiFromStatement');
  String get upiMandatesSummaryActive => _t('upiMandatesSummaryActive');
  String get upiMandatesSummaryMonthly => _t('upiMandatesSummaryMonthly');
  String get upiMandatesSummaryNext => _t('upiMandatesSummaryNext');
  String get upiMandatesNoneScheduled => _t('upiMandatesNoneScheduled');
  String upiMandatesNextOn(String date) =>
      format(_t('upiMandatesNextOn'), {'date': date});
  String get upiMandatesPausedLabel => _t('upiMandatesPausedLabel');
  String get upiMandatesActiveSection => _t('upiMandatesActiveSection');
  String get upiMandatesPausedSection => _t('upiMandatesPausedSection');
  String get upiMandatesEmptyTitle => _t('upiMandatesEmptyTitle');
  String get upiMandatesEmptyMessage => _t('upiMandatesEmptyMessage');
  String get upiMandatesLoadFailed => _t('upiMandatesLoadFailed');
  String get upiMandatesPause => _t('upiMandatesPause');
  String get upiMandatesResume => _t('upiMandatesResume');
  String get upiMandatesEdit => _t('upiMandatesEdit');
  String get upiMandatesFrequencyMonthly => _t('upiMandatesFrequencyMonthly');
  String get upiMandatesFrequencyQuarterly =>
      _t('upiMandatesFrequencyQuarterly');
  String get upiMandatesFrequencyHalfYearly =>
      _t('upiMandatesFrequencyHalfYearly');
  String get upiMandatesFrequencyYearly => _t('upiMandatesFrequencyYearly');
  String get upiMandatesEditorNew => _t('upiMandatesEditorNew');
  String get upiMandatesEditorEdit => _t('upiMandatesEditorEdit');
  String get upiMandatesMerchantLabel => _t('upiMandatesMerchantLabel');
  String get upiMandatesMerchantHint => _t('upiMandatesMerchantHint');
  String get upiMandatesAmountLabel => _t('upiMandatesAmountLabel');
  String get upiMandatesFrequencyLabel => _t('upiMandatesFrequencyLabel');
  String get upiMandatesAnchorLabel => _t('upiMandatesAnchorLabel');
  String get upiMandatesActiveSwitch => _t('upiMandatesActiveSwitch');
  String get upiMandatesActiveOn => _t('upiMandatesActiveOn');
  String get upiMandatesActiveOff => _t('upiMandatesActiveOff');
  String get upiMandatesNoteLabel => _t('upiMandatesNoteLabel');
  String get upiMandatesNoteHint => _t('upiMandatesNoteHint');
  String get upiMandatesMerchantRequired => _t('upiMandatesMerchantRequired');
  String get upiMandatesSaveFailed => _t('upiMandatesSaveFailed');
  String get upiMandatesSaved => _t('upiMandatesSaved');
  String get upiMandatesUpdated => _t('upiMandatesUpdated');
  String get upiMandatesDeleted => _t('upiMandatesDeleted');
  String get upiMandatesPausedToast => _t('upiMandatesPausedToast');
  String get upiMandatesResumedToast => _t('upiMandatesResumedToast');
  String get upiSuggestionDismissed => _t('upiSuggestionDismissed');
  String get upiMandatesDeleteConfirmTitle =>
      _t('upiMandatesDeleteConfirmTitle');
  String get upiMandatesDeleteConfirmBody => _t('upiMandatesDeleteConfirmBody');

  // Reused outside their original screens (B5 phase 7 - Reminders)
  String get addMoney => _t('addMoney');
  String get done => _t('done');
  String get loanDueToday => _t('loanDueToday');
  String get loanOverdue => _t('loanOverdue');
  String get loanType => _t('loanType');
  String get markPaid => _t('markPaid');
  String get monthly => _t('monthly');
  String get netWorthCustom => _t('netWorthCustom');
  String get remindersTitle => _t('remindersTitle');

  // Reminders (B5 phase 7)
  String get reminderShowList => _t('reminderShowList');
  String get reminderShowCalendar => _t('reminderShowCalendar');
  String get reminderMore => _t('reminderMore');
  String get reminderNew => _t('reminderNew');
  String reminderLoadFailed(String error) =>
      format(_t('reminderLoadFailed'), {'error': error});
  String get reminderEmptyTitle => _t('reminderEmptyTitle');
  String get reminderEmptyMessage => _t('reminderEmptyMessage');
  String get reminderAdd => _t('reminderAdd');
  String get reminderNoneTitle => _t('reminderNoneTitle');
  String get reminderNoneMessage => _t('reminderNoneMessage');
  String get reminderNext7Days => _t('reminderNext7Days');
  String get reminderLater => _t('reminderLater');
  String reminderSnoozedUntil(String time) =>
      format(_t('reminderSnoozedUntil'), {'time': time});
  String get reminderReopen => _t('reminderReopen');
  String get reminderMarkPaidDone => _t('reminderMarkPaidDone');
  String get reminderMarkedDone => _t('reminderMarkedDone');
  String get reminderMarkedPaidNext => _t('reminderMarkedPaidNext');
  String get reminderNotificationsOffTitle => _t('reminderNotificationsOffTitle');
  String get reminderNotificationsOffBody => _t('reminderNotificationsOffBody');
  String get reminderNotificationsOffSettings =>
      _t('reminderNotificationsOffSettings');
  String get reminderExactAlarmTitle => _t('reminderExactAlarmTitle');
  String get reminderExactAlarmBody => _t('reminderExactAlarmBody');
  String get reminderExactAlarmSettings => _t('reminderExactAlarmSettings');
  String get reminderEnable => _t('reminderEnable');
  String get reminderAllow => _t('reminderAllow');
  String get reminderGuideTitle => _t('reminderGuideTitle');
  String get reminderGuideIntro => _t('reminderGuideIntro');
  String get reminderTipAllowNotifications => _t('reminderTipAllowNotifications');
  String get reminderTipAllowNotificationsBody =>
      _t('reminderTipAllowNotificationsBody');
  String get reminderTipAllowAlarms => _t('reminderTipAllowAlarms');
  String get reminderTipAllowAlarmsBody => _t('reminderTipAllowAlarmsBody');
  String get reminderTipBattery => _t('reminderTipBattery');
  String get reminderTipBatteryBody => _t('reminderTipBatteryBody');
  String get reminderGuideBrands => _t('reminderGuideBrands');
  String get reminderTipXiaomiTitle => _t('reminderTipXiaomiTitle');
  String get reminderTipXiaomiBody => _t('reminderTipXiaomiBody');
  String get reminderTipSamsungTitle => _t('reminderTipSamsungTitle');
  String get reminderTipSamsungBody => _t('reminderTipSamsungBody');
  String get reminderTipOppoTitle => _t('reminderTipOppoTitle');
  String get reminderTipOppoBody => _t('reminderTipOppoBody');
  String get reminderGotIt => _t('reminderGotIt');
  String get reminderNameRequired => _t('reminderNameRequired');
  String get reminderUpdated => _t('reminderUpdated');
  String get reminderAdded => _t('reminderAdded');
  String get reminderDeleted => _t('reminderDeleted');
  String get reminderTestSent => _t('reminderTestSent');
  String get reminderEdit => _t('reminderEdit');
  String get reminderNameLabel => _t('reminderNameLabel');
  String get reminderNameHint => _t('reminderNameHint');
  String get reminderDueDate => _t('reminderDueDate');
  String get reminderRemindAt => _t('reminderRemindAt');
  String get reminderRemindMe => _t('reminderRemindMe');
  String get reminderOnDay => _t('reminderOnDay');
  String get reminderOneDayBefore => _t('reminderOneDayBefore');
  String reminderDaysBefore(int days) =>
      format(_t('reminderDaysBefore'), {'days': '$days'});
  String get reminderRepeat => _t('reminderRepeat');
  String get reminderUntilPaidHint => _t('reminderUntilPaidHint');
  String get reminderActive => _t('reminderActive');
  String reminderActiveOn(String time) =>
      format(_t('reminderActiveOn'), {'time': time});
  String get reminderActiveOff => _t('reminderActiveOff');
  String get reminderTest => _t('reminderTest');
  String get reminderTestLabel => _t('reminderTestLabel');
  String get reminderAddButton => _t('reminderAddButton');
  String get repeatOnce => _t('repeatOnce');
  String get repeatOneTime => _t('repeatOneTime');
  String get repeatEveryMonth => _t('repeatEveryMonth');
  String get repeatUntilPaid => _t('repeatUntilPaid');
  String get reminderKindCreditCardBill => _t('reminderKindCreditCardBill');
  String get reminderKindCardStatement => _t('reminderKindCardStatement');
  String get reminderKindRent => _t('reminderKindRent');
  String get reminderKindBill => _t('reminderKindBill');
  String get reminderKindSubscription => _t('reminderKindSubscription');
  String get reminderKindInsurance => _t('reminderKindInsurance');
  String get reminderKindSip => _t('reminderKindSip');
  String get reminderOverdueByOne => _t('reminderOverdueByOne');
  String reminderOverdueByDays(int days) =>
      format(_t('reminderOverdueByDays'), {'days': '$days'});
  String get reminderDueTomorrow => _t('reminderDueTomorrow');
  String reminderDueInDays(int days) =>
      format(_t('reminderDueInDays'), {'days': '$days'});
  String get reminderDueInOneDay => _t('reminderDueInOneDay');
  String get timeAm => _t('timeAm');
  String get timePm => _t('timePm');
  String get reminderChannelName => _t('reminderChannelName');
  String get reminderChannelDesc => _t('reminderChannelDesc');
  String get reminderSnooze1h => _t('reminderSnooze1h');
  String get reminderOpen => _t('reminderOpen');
  String get syncTitle => _t('syncTitle');
  String get syncEnable => _t('syncEnable');
  String get syncConsentTitle => _t('syncConsentTitle');
  String get syncConsentBody => _t('syncConsentBody');
  String get syncConsentFeatures => _t('syncConsentFeatures');
  String get syncConsentPrivacy => _t('syncConsentPrivacy');
  String get syncCreateVault => _t('syncCreateVault');
  String get syncVaultInfo => _t('syncVaultInfo');
  String get syncPassphrase => _t('syncPassphrase');
  String get syncConfirmPassphrase => _t('syncConfirmPassphrase');
  String get syncErrMinChars => _t('syncErrMinChars');
  String get syncErrMatch => _t('syncErrMatch');
  String get syncCancel => _t('syncCancel');
  String get syncContinue => _t('syncContinue');
  String get syncSaveKeyTitle => _t('syncSaveKeyTitle');
  String get syncSaveKeyInfo => _t('syncSaveKeyInfo');
  String get syncKeySaved => _t('syncKeySaved');
  String get syncFailedSetup => _t('syncFailedSetup');
  String get syncNow => _t('syncNow');
  String get syncSynced => _t('syncSynced');
  String get syncFailed => _t('syncFailed');
  String get syncUnlockTitle => _t('syncUnlockTitle');
  String get syncUnlockBody => _t('syncUnlockBody');
  String get syncUnlock => _t('syncUnlock');
  String get syncUseRecoveryKey => _t('syncUseRecoveryKey');
  String get syncRecoveryTitle => _t('syncRecoveryTitle');
  String get syncRecoveryHint => _t('syncRecoveryHint');
  String get syncRecoveryLabel => _t('syncRecoveryLabel');
  String get syncErrUnlock => _t('syncErrUnlock');
  String get syncStatus => _t('syncStatus');
  String get syncNoSync => _t('syncNoSync');
  String get syncLastSync => _t('syncLastSync');
  String get syncSent => _t('syncSent');
  String get syncReceived => _t('syncReceived');
  String get syncConflicts => _t('syncConflicts');
  String get syncSkipped => _t('syncSkipped');

  String get syncActionsTitle => _t('syncActionsTitle');
  String get syncChangeFolder => _t('syncChangeFolder');
  String get syncFolderLabel => _t('syncFolderLabel');
  String get syncFolderDefault => _t('syncFolderDefault');
  String get syncFolderSet => _t('syncFolderSet');
  String get syncFolderPickFailed => _t('syncFolderPickFailed');
  String get syncChooseFolderTitle => _t('syncChooseFolderTitle');
  String get syncSnapshotsTitle => _t('syncSnapshotsTitle');
  String get syncCreateSnapshot => _t('syncCreateSnapshot');
  String get syncSnapshotsSubtitle => _t('syncSnapshotsSubtitle');
  String get syncNoSnapshots => _t('syncNoSnapshots');
  String get syncDevicesTitle => _t('syncDevicesTitle');
  String get syncDevicesSubtitle => _t('syncDevicesSubtitle');
  String get syncDeviceLastSeen => _t('syncDeviceLastSeen');
  String get syncRevokeDeviceTitle => _t('syncRevokeDeviceTitle');
  String get syncRevokeDeviceBody => _t('syncRevokeDeviceBody');
  String get syncRevoke => _t('syncRevoke');
  String get syncSecurityTitle => _t('syncSecurityTitle');
  String get syncChangePassphrase => _t('syncChangePassphrase');
  String get syncNewRecoveryKey => _t('syncNewRecoveryKey');
  String get syncSecuritySubtitle => _t('syncSecuritySubtitle');
  String get syncCurrentPassphrase => _t('syncCurrentPassphrase');
  String get syncNewPassphrase => _t('syncNewPassphrase');
  String get syncChange => _t('syncChange');
  String get syncConfirmNewPassphrase => _t('syncConfirmNewPassphrase');
  String get syncAtLeast8Chars => _t('syncAtLeast8Chars');
  String get syncMustMatch => _t('syncMustMatch');
  String get syncPassphraseChanged => _t('syncPassphraseChanged');
  String get syncNewRecoveryKeyTitle => _t('syncNewRecoveryKeyTitle');
  String get syncSavedRecoveryKey => _t('syncSavedRecoveryKey');
  String get syncDangerZoneTitle => _t('syncDangerZoneTitle');
  String get syncDangerZoneSubtitle => _t('syncDangerZoneSubtitle');
  String get syncDeleteCloudData => _t('syncDeleteCloudData');
  String get syncDeleteAccount => _t('syncDeleteAccount');
  String get syncDeleteCloudDataConfirm => _t('syncDeleteCloudDataConfirm');
  String get syncCloudDataDeleted => _t('syncCloudDataDeleted');
  String get syncDeleteAccountConfirm1 => _t('syncDeleteAccountConfirm1');
  String get syncWipeLocalDataTitle => _t('syncWipeLocalDataTitle');
  String get syncWipeLocalDataConfirm => _t('syncWipeLocalDataConfirm');
  String get syncAccountDeletedAll => _t('syncAccountDeletedAll');
  String get syncAccountDeletedLocal => _t('syncAccountDeletedLocal');
  String get syncAreYouSure => _t('syncAreYouSure');
  String get syncTypeDeleteToConfirm => _t('syncTypeDeleteToConfirm');
  String get syncConfirm => _t('syncConfirm');
  String get syncDelete => _t('syncDelete');
  String get syncErrorDetails => _t('syncErrorDetails');
  String get syncChipNotSynced => _t('syncChipNotSynced');
  String get syncFailedLabel => _t('syncFailedLabel');
  String get syncChipSynced => _t('syncChipSynced');
  String get syncChipIdle => _t('syncChipIdle');
  String get syncChipLoading => _t('syncChipLoading');
  String get syncSnapshotCreated => _t('syncSnapshotCreated');
  String get syncActionFailed => _t('syncActionFailed');
  String get syncTransactionsCount => _t('syncTransactionsCount');
  String get syncRestore => _t('syncRestore');
  String get syncExportFile => _t('syncExportFile');
  String get syncDeleteAction => _t('syncDeleteAction');
  String get syncRestoredFromSnapshot => _t('syncRestoredFromSnapshot');
  String get syncSaveSnapshot => _t('syncSaveSnapshot');
  String get syncSnapshotExported => _t('syncSnapshotExported');
  String get syncExportCancelled => _t('syncExportCancelled');
  String get syncSnapshotDeleted => _t('syncSnapshotDeleted');
  String get syncDeleteSnapshotTitle => _t('syncDeleteSnapshotTitle');
  String get syncDeleteSnapshotBody => _t('syncDeleteSnapshotBody');
  String get syncThisDeviceSuffix => _t('syncThisDeviceSuffix');
  String get syncDeviceRevoked => _t('syncDeviceRevoked');
  String get syncKindDaily => _t('syncKindDaily');
  String get syncKindWeekly => _t('syncKindWeekly');
  String get syncKindMonthly => _t('syncKindMonthly');
  String get syncKindManual => _t('syncKindManual');
  String get syncPairTitle => _t('syncPairTitle');
  String get syncPairBody => _t('syncPairBody');
  String get syncPairButton => _t('syncPairButton');
  String get syncPairFolderLabel => _t('syncPairFolderLabel');
  String get syncPairFolderHint => _t('syncPairFolderHint');
  String get syncPairFolderPick => _t('syncPairFolderPick');
  String get syncPairFolderPicked => _t('syncPairFolderPicked');
  String get syncPairUseRecovery => _t('syncPairUseRecovery');
  String get syncPairUnlock => _t('syncPairUnlock');
  String get syncPairSuccess => _t('syncPairSuccess');
  String get syncPairFailed => _t('syncPairFailed');
  String get syncPairErrNoVault => _t('syncPairErrNoVault');
  String get syncPairFolderRequired => _t('syncPairFolderRequired');

  // Shared import / statement strings.
  String get importPickerFailed => _t('importPickerFailed');
  String get importReadFileFailed => _t('importReadFileFailed');
  String get importImportFailed => _t('importImportFailed');
  String get importComplete => _t('importComplete');
  String get importSnackImported => _t('importSnackImported');
  String get importSnackNewCategories => _t('importSnackNewCategories');
  String get importSnackDuplicatesSkipped => _t('importSnackDuplicatesSkipped');
  String get importSnackAddedCount => _t('importSnackAddedCount');
  String get importSnackAddedCategories => _t('importSnackAddedCategories');
  String get importRemovedCount => _t('importRemovedCount');
  String get importUndoImport => _t('importUndoImport');
  String get importCustomSuffix => _t('importCustomSuffix');
  String get importTapBrowse => _t('importTapBrowse');
  String get importTapDifferentFile => _t('importTapDifferentFile');
  String get importReading => _t('importReading');
  String get importReadyCount => _t('importReadyCount');
  String get importNothingToImport => _t('importNothingToImport');
  String get importAlreadyInApp => _t('importAlreadyInApp');
  String get importSkippedCount => _t('importSkippedCount');
  String get importSkipDuplicates => _t('importSkipDuplicates');
  String get importSkipDuplicatesSubtitle => _t('importSkipDuplicatesSubtitle');
  String get importOneTransaction => _t('importOneTransaction');
  String get importNTransactions => _t('importNTransactions');

  // CSV import sheet.
  String get csvImportIntro => _t('csvImportIntro');
  String get csvImportPickerTitle => _t('csvImportPickerTitle');
  String get csvImportReadCsvFailed => _t('csvImportReadCsvFailed');
  String get csvImportEmptyFile => _t('csvImportEmptyFile');
  String get csvImportChooseBeforeMap => _t('csvImportChooseBeforeMap');
  String get csvImportPresetLabel => _t('csvImportPresetLabel');
  String get csvImportPresetHelper => _t('csvImportPresetHelper');
  String get csvImportAutoDetect => _t('csvImportAutoDetect');
  String get csvImportEditMapping => _t('csvImportEditMapping');
  String get csvImportCustomiseColumns => _t('csvImportCustomiseColumns');
  String get csvImportChooseFile => _t('csvImportChooseFile');
  String get csvImportRowsInFile => _t('csvImportRowsInFile');
  String get csvImportRowsNeedFix => _t('csvImportRowsNeedFix');
  String get csvImportNewCategories => _t('csvImportNewCategories');
  String get csvImportUnknownAccountRows => _t('csvImportUnknownAccountRows');
  String get csvImportFooter => _t('csvImportFooter');

  // PDF import sheet.
  String get pdfImportTitle => _t('pdfImportTitle');
  String get pdfImportIntro => _t('pdfImportIntro');
  String get pdfImportPickerTitle => _t('pdfImportPickerTitle');
  String get pdfImportCreateAccount => _t('pdfImportCreateAccount');
  String get pdfImportPasswordRequired => _t('pdfImportPasswordRequired');
  String get pdfImportReadFailed => _t('pdfImportReadFailed');
  String get pdfImportPasswordTitle => _t('pdfImportPasswordTitle');
  String get pdfImportPasswordBody => _t('pdfImportPasswordBody');
  String get pdfImportPasswordLabel => _t('pdfImportPasswordLabel');
  String get pdfImportUnlock => _t('pdfImportUnlock');
  String get pdfImportStatementAccount => _t('pdfImportStatementAccount');
  String get pdfImportBankLayout => _t('pdfImportBankLayout');
  String get pdfImportBankLayoutHelper => _t('pdfImportBankLayoutHelper');
  String get pdfImportChooseFile => _t('pdfImportChooseFile');
  String get pdfImportRowsInStatement => _t('pdfImportRowsInStatement');
  String get pdfImportRowsCouldNotRead => _t('pdfImportRowsCouldNotRead');
  String get pdfImportFooter => _t('pdfImportFooter');

  // CSV column mapping editor.
  String get csvMappingTitle => _t('csvMappingTitle');
  String get csvMappingIntro => _t('csvMappingIntro');
  String get csvMappingPresetName => _t('csvMappingPresetName');
  String get csvMappingPresetNameHint => _t('csvMappingPresetNameHint');
  String get csvMappingFirstRowHeader => _t('csvMappingFirstRowHeader');
  String get csvMappingFirstRowHeaderSub => _t('csvMappingFirstRowHeaderSub');
  String get csvMappingTooFewColumns => _t('csvMappingTooFewColumns');
  String get csvMappingDateColumn => _t('csvMappingDateColumn');
  String get csvMappingTypeColumn => _t('csvMappingTypeColumn');
  String get csvMappingAmountColumn => _t('csvMappingAmountColumn');
  String get csvMappingAccountColumn => _t('csvMappingAccountColumn');
  String get csvMappingCategoryColumn => _t('csvMappingCategoryColumn');
  String get csvMappingToAccountColumn => _t('csvMappingToAccountColumn');
  String get csvMappingNoteColumn => _t('csvMappingNoteColumn');
  String get csvMappingMerchantColumn => _t('csvMappingMerchantColumn');
  String get csvMappingDateFormat => _t('csvMappingDateFormat');
  String get csvMappingTypeNote => _t('csvMappingTypeNote');
  String get csvMappingSavePreset => _t('csvMappingSavePreset');
  String get csvMappingDeletePreset => _t('csvMappingDeletePreset');
  String get csvMappingDeleteTitle => _t('csvMappingDeleteTitle');
  String get csvMappingDeleteBody => _t('csvMappingDeleteBody');
  String get csvMappingNone => _t('csvMappingNone');
  String get csvMappingColumnN => _t('csvMappingColumnN');
  String get csvMappingSaveFailed => _t('csvMappingSaveFailed');
  String get csvMappingDeleteFailed => _t('csvMappingDeleteFailed');

  // Paste-a-payment-message import.
  String get textImportTitle => _t('textImportTitle');
  String get textImportSubtitle => _t('textImportSubtitle');
  String get textImportHint => _t('textImportHint');
  String get textImportPasteTooltip => _t('textImportPasteTooltip');
  String get textImportPrivacy => _t('textImportPrivacy');
  String get textImportClipboardEmpty => _t('textImportClipboardEmpty');
  String get textImportPasteFirst => _t('textImportPasteFirst');
  String get textImportNoMatch => _t('textImportNoMatch');
  String get textImportPaste => _t('textImportPaste');
  String get textImportFind => _t('textImportFind');
  String get textImportReviewAdd => _t('textImportReviewAdd');

  // Voice entry.
  String get voiceTitle => _t('voiceTitle');
  String get voiceListening => _t('voiceListening');
  String get voiceSpeakNow => _t('voiceSpeakNow');
  String get voiceFinalResult => _t('voiceFinalResult');
  String get voiceKindExpense => _t('voiceKindExpense');
  String get voiceKindIncome => _t('voiceKindIncome');
  String get voiceKindTransfer => _t('voiceKindTransfer');
  String get voiceCategoryLabel => _t('voiceCategoryLabel');
  String get voiceToAccountLabel => _t('voiceToAccountLabel');
  String get voiceNoteLabel => _t('voiceNoteLabel');
  String get voiceSpeechUnavailable => _t('voiceSpeechUnavailable');
  String get voiceTrySaying => _t('voiceTrySaying');
  String get voiceTapMicSay => _t('voiceTapMicSay');
  String get voiceTapToStop => _t('voiceTapToStop');
  String get voiceTapToSpeak => _t('voiceTapToSpeak');
  String get voiceEdit => _t('voiceEdit');
  String get voiceSaveAmount => _t('voiceSaveAmount');
  String get voiceOpenQuickEntry => _t('voiceOpenQuickEntry');
  String get voiceNoAccount => _t('voiceNoAccount');
  String get voiceSecondAccount => _t('voiceSecondAccount');
  String get voicePickCategory => _t('voicePickCategory');
  String get voiceSaved => _t('voiceSaved');

  // Remaining SMS capture screen strings.
  String get smsAccessNotGranted => _t('smsAccessNotGranted');
  String get smsReadFailed => _t('smsReadFailed');
  String get smsReadPermissionDenied => _t('smsReadPermissionDenied');
  String get smsReadUnsupported => _t('smsReadUnsupported');
  String get smsReadFailedCode => _t('smsReadFailedCode');
  String get smsScanWindow => _t('smsScanWindow');
  String get smsAllCaughtUp => _t('smsAllCaughtUp');
  String get smsNoNewMessages => _t('smsNoNewMessages');
  String get smsImportMessageTitle => _t('smsImportMessageTitle');
  String get smsPasteOnlyBody => _t('smsPasteOnlyBody');
  String get smsPasteMessage => _t('smsPasteMessage');
  String get smsNoPermissionRequested => _t('smsNoPermissionRequested');
  String get smsAccessOffDrafts => _t('smsAccessOffDrafts');
  String get smsMessagesFoundOne => _t('smsMessagesFoundOne');
  String get smsMessagesFoundMany => _t('smsMessagesFoundMany');
  String get smsLastDaysParsed => _t('smsLastDaysParsed');
  String get smsReadOnlyBullet => _t('smsReadOnlyBullet');
  String get smsBlockedPermissionHelp => _t('smsBlockedPermissionHelp');
  String get smsRequesting => _t('smsRequesting');
  String get smsAllowAccess => _t('smsAllowAccess');
  String get smsRevokeAnytime => _t('smsRevokeAnytime');
  String get smsSpent => _t('smsSpent');
  String get smsReceived => _t('smsReceived');
  String get smsSenderNotVerified => _t('smsSenderNotVerified');
  String get smsSenderTrusted => _t('smsSenderTrusted');
  String get smsTrustSender => _t('smsTrustSender');
  String get smsTrustRemoved => _t('smsTrustRemoved');
  String get smsRemoveTrust => _t('smsRemoveTrust');
  String get smsSenderBlocked => _t('smsSenderBlocked');
  String get smsBlockSender => _t('smsBlockSender');
  String get smsSenderUnblocked => _t('smsSenderUnblocked');
  String get smsUnblockSender => _t('smsUnblockSender');
  String get smsDismiss => _t('smsDismiss');
  String get smsAdd => _t('smsAdd');

  // Import exception messages (shown in the CSV / PDF import sheets).
  String get csvInvalid => _t('csvInvalid');
  String get csvEmpty => _t('csvEmpty');
  String get csvMissingColumns => _t('csvMissingColumns');
  String get csvNoAccounts => _t('csvNoAccounts');
  String get pdfEmpty => _t('pdfEmpty');
  String get pdfNotPdf => _t('pdfNotPdf');
  String get pdfNoText => _t('pdfNoText');
  String get pdfFontEncoding => _t('pdfFontEncoding');
  String get pdfPassword => _t('pdfPassword');
  String get pdfReadError => _t('pdfReadError');
  String get pdfNoAccount => _t('pdfNoAccount');
  String get pdfNoRows => _t('pdfNoRows');

  // Manage categories & accounts
  String get manageEntitiesTitle => _t('manageEntitiesTitle');
  String get manageEntitiesSubtitle => _t('manageEntitiesSubtitle');
  String get manageCategoriesTab => _t('manageCategoriesTab');
  String get manageAccountsTab => _t('manageAccountsTab');
  String get newCategoryTitle => _t('newCategoryTitle');
  String get editCategoryTitle => _t('editCategoryTitle');
  String get newAccountTitle => _t('newAccountTitle');
  String get editAccountTitle => _t('editAccountTitle');
  String get categoryKindLabel => _t('categoryKindLabel');
  String get categoryKindExpense => _t('categoryKindExpense');
  String get categoryKindIncome => _t('categoryKindIncome');
  String get accountTypeLabel => _t('accountTypeLabel');
  String get entityNameLabel => _t('entityNameLabel');
  String get entityNameRequired => _t('entityNameRequired');
  String get entityEmojiLabel => _t('entityEmojiLabel');
  String get entityColorLabel => _t('entityColorLabel');
  String get entitySaveAction => _t('entitySaveAction');
  String get entityCreateAction => _t('entityCreateAction');
  String get categoryCreated => _t('categoryCreated');
  String get categoryUpdated => _t('categoryUpdated');
  String get accountCreated => _t('accountCreated');
  String get accountUpdated => _t('accountUpdated');
  String get archiveAction => _t('archiveAction');
  String get unarchiveAction => _t('unarchiveAction');
  String get archivedBadge => _t('archivedBadge');
  String get categoryArchived => _t('categoryArchived');
  String get accountArchived => _t('accountArchived');
  String get entityRestored => _t('entityRestored');
  String get manageCategoriesEmpty => _t('manageCategoriesEmpty');
  String get manageAccountsEmpty => _t('manageAccountsEmpty');
  String get accountTypeCash => _t('accountTypeCash');
  String get accountTypeBank => _t('accountTypeBank');
  String get accountTypeUpi => _t('accountTypeUpi');
  String get accountTypeWallet => _t('accountTypeWallet');
  String get accountTypeCard => _t('accountTypeCard');
  String get accountTypeOther => _t('accountTypeOther');

  String templateFormat(String template, Map<String, String> params) {
    var result = _resolvePlurals(template, params);
    params.forEach((key, value) {
      result = result.replaceAll('{$key}', value);
    });
    return result;
  }

  /// Resolves ICU plural blocks such as
  /// `{days, plural, one{{days} day left} other{{days} days left}}`.
  ///
  /// Only the `plural` form this app uses is supported, with `=N`, `one` and
  /// `other` selectors. Placeholders inside the winning branch are filled by
  /// [templateFormat] afterwards.
  static String _resolvePlurals(String template, Map<String, String> params) {
    final out = StringBuffer();
    var i = 0;
    while (i < template.length) {
      final start = template.indexOf('{', i);
      if (start < 0) {
        out.write(template.substring(i));
        break;
      }
      out.write(template.substring(i, start));
      final match = _parsePlural(template, start, params);
      if (match == null) {
        out.write('{');
        i = start + 1;
      } else {
        out.write(match.text);
        i = match.end;
      }
    }
    return out.toString();
  }

  static final RegExp _pluralHeader = RegExp(
    r'^\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*,\s*plural\s*,',
  );

  static ({String text, int end})? _parsePlural(
    String s,
    int start,
    Map<String, String> params,
  ) {
    final header = _pluralHeader.matchAsPrefix(s, start);
    if (header == null) return null;
    final name = header.group(1)!;
    var i = header.end;
    final branches = <String, String>{};
    while (i < s.length) {
      while (i < s.length && ' \t\r\n,'.contains(s[i])) {
        i++;
      }
      if (i >= s.length) return null;
      if (s[i] == '}') {
        i++;
        break;
      }
      final selectorStart = i;
      while (i < s.length && s[i] != '{' && s[i] != ' ' && s[i] != '}') {
        i++;
      }
      final selector = s.substring(selectorStart, i).trim();
      while (i < s.length && s[i] == ' ') {
        i++;
      }
      if (i >= s.length || s[i] != '{' || selector.isEmpty) return null;
      var depth = 1;
      i++;
      final bodyStart = i;
      while (i < s.length && depth > 0) {
        if (s[i] == '{') {
          depth++;
        } else if (s[i] == '}') {
          depth--;
          if (depth == 0) break;
        }
        i++;
      }
      if (i >= s.length) return null;
      branches[selector] = s.substring(bodyStart, i);
      i++;
    }
    if (branches.isEmpty) return null;
    final count = int.tryParse(params[name] ?? '') ?? 0;
    final chosen = branches['=$count'] ??
        (count == 1 ? branches['one'] : null) ??
        branches['other'] ??
        branches.values.first;
    return (text: chosen, end: i);
  }

  String _format(String template, Map<String, String> params) =>
      templateFormat(template, params);
}

/// AppStrings LocalizationsDelegate for Flutter.
class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppStrings.supportedLanguageCodes.contains(locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) {
    final code = AppStrings.supportedLanguageCodes.contains(locale.languageCode)
        ? locale.languageCode
        : 'en';
    AppStrings.currentLanguageCode = code;
    return SynchronousFuture(AppStrings(code));
  }

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}

const _english = <String, String>{
  'appName': 'Dhan Diary',
  'quickAddTooltip': 'Quick add (3 taps, long-press for voice)',
  'navHome': 'Home',
  'navTransactions': 'History',
  'navBudgets': 'Budgets',
  'navLoans': 'Loans',
  'navAssets': 'Assets',
  'navReports': 'Reports',
  'navCards': 'Cards',
  'transactionsTitle': 'Transactions',
  'loadMore': 'Load more',
  'monthly': 'Monthly',
  'yearly': 'Yearly',
  'allYears': 'All years',
  'clearFilters': 'Clear filters',
  'pdf': 'PDF',
  'csv': 'CSV',
  'range': 'RANGE',
  'exportMonth': 'Month',
  'exportYear': 'Year',
  'exportEverything': 'Everything',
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
  'noteHint': 'Note — "swiggy lunch" works too',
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
  'safeToSpend': 'Safe to spend',
  'welcomeBack': 'Welcome back',
  'seeAll': 'See all',
  'savings': 'Savings',
  'budgetLeft': 'Budget left',
  'perDay': '/day',
  'daysLeft': '{days, plural, one{{days} day left} other{{days} days left}}',
  'addExpense': 'Add expense',
  'addIncome': 'Add income',
  'scanSms': 'Scan SMS',
  'importSms': 'Import SMS',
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
  'saveFailed': 'Could not save entry',
  // Subscription audit
  'subscriptionAuditTitle': 'Subscription auditor',
  'subscriptionAuditSummaryTitle': 'Subscription summary',
  'subscriptionAuditSummarySubtitle': '{count} active subscriptions',
  'subscriptionAuditMonthlyTotal': 'Monthly total',
  'subscriptionAuditActiveCount': 'Active',
  'subscriptionAuditAlertsFound':
      '{count} price hike{count == 1 ? "" : "s"} detected',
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
  'deleteAllSubtitle': 'Erases everything on this device',
  'deleteEverythingTitle': 'Delete all my data?',
  'deleteEverythingBody':
      'Every transaction, account, loan, card and setting on this device will be permanently deleted. This cannot be undone.',
  'cancel': 'Cancel',
  'deleteEverything': 'Delete everything',
  'editProfile': 'Edit profile',
  'name': 'Name',
  'monthlyIncome': 'Monthly income',
  'monthStarts': 'Month starts',
  'profileIncome': 'Income {amount} • month starts {day}',
  // Wealth Hub / Assets
  'navWealth': 'Wealth',
  'wealthTitle': 'Wealth',
  'holdingsTab': 'Holdings',
  'netWorthTab': 'Net worth',
  'goalsTab': 'Goals',
  'goalAchievedTitle': 'Goal achieved!',
  'overviewTab': 'Overview',
  'setGoldRate': 'Set 24K gold rate',
  'addHolding': 'Add holding',
  'addAsset': 'Add asset',
  // Gold Tracker
  'goldTracker': 'Gold Tracker',
  'goldSummaryTitle': 'Gold summary',
  'goldPurity': 'Purity',
  'goldRate': '24K rate',
  'goldUpdated': 'updated {date}',
  'goldReturn': 'Return',
  'goldHoldings': 'Gold holdings',
  'noGoldHoldingsTitle': 'No gold holdings yet',
  'noGoldHoldingsMessage':
      'Track your gold jewellery, coins, and bars. Value is computed from the 24K rate you set — the app works fully offline.',
  'goldPricePerGramLabel': 'Price per gram (24K)',
  'goldRateStaleManual': 'Using the fallback ₹6,500/g until you set a rate.',
  'goldRateStaleHours': 'Your saved rate is over {hours}h old.',
  'rateStaleHours': '{hours}h old',
  'rateFreshHours': '{hours}h old',
  'rateNeverSet': 'never set',
  'setTodaysRate': 'Set today\'s rate',
  'enterRateGreaterThanZero': 'Enter a rate greater than zero',
  'goldRateUpdated': 'Gold rate updated',
  'cannotFetchLiveBullionRates': 'cannot fetch live bullion rates — this value drives all gold valuations until you change it.',
  'portfolioValue': 'Portfolio Value',
  'totalInvested': 'Total invested',
  'gainLoss': 'Gain / loss',
  'returnLabel': 'Return',
  'xirr': 'XIRR',
  'pnl': 'P&L',
  'soldHoldings': 'Sold Holdings',
  'itemsCount': '{count} {items}',
  'soldFor': 'Sold for',
  'salePricePerGramLabel': 'Sale price per gram (₹)',
  'holdingDeleted': 'Holding deleted',
  // Gold Editor
  'editGoldHolding': 'Edit Gold Holding',
  'addGoldHolding': 'Add Gold Holding',
  'weightGrams': 'Weight (grams)',
  'weightHint': 'e.g., 10.5',
  'enterValidWeight': 'Enter valid weight',
  'purchasePricePerGram': 'Purchase price per gram (₹)',
  'purchasePriceHint': 'Rate you paid per gram',
  'enterValidPrice': 'Enter valid price',
  'makingChargesLabel': 'Making / Wastage charges (₹)',
  'makingChargesHint': 'Total charges paid (not per gram)',
  'vendorJeweller': 'Vendor / Jeweller',
  'vendorHint': 'e.g., Tanishq, MMTC-PAMP',
  'notesHintGold': 'e.g., Wedding necklace, 5g coin',
  'preview': 'Preview',
  'goldValueCalc': 'Gold value ({grams}g × ₹{price})',
  'makingCharges': 'Making charges',
  'purityAdjustedRate': 'Purity-adjusted rate: {percent}% of 24K rate',
  'holdingUpdated': 'Holding updated',
  'holdingAdded': 'Holding added',
  // Wealth Hub
  'totalAssets': 'Total assets',
  'howTotalAssetsCalculated': 'How total assets is calculated',
  'totalAssetsFormula':
      'Total assets = cash & bank balances + gold (grams × rate × purity) + every holding marked "Include in net worth".\n\nXIRR solves the dated cash-flow equation below for the annual rate r:\nΣ CFₜ / (1 + r)^(daysₜ/365) = 0',
  'goldPurityNote':
      'Gold purity is applied as 22K = 91.6%, 18K = 75%, 24K = 99.9%.',
  'holdingsCounted': 'Holdings counted',
  'couldNotLoadHoldings': 'Could not load holdings',
  'error': 'Error',
  'add': 'Add',
  'allocation': 'Allocation',
  'groups': 'groups',
  'topMovers': 'Top movers',
  'notUpdated': 'not updated',
  'wealthHubEmptyTitle': 'Your wealth, in one place',
  'wealthHubEmptyMessage':
      'Add fixed deposits, stocks, mutual funds, PPF, property — anything you own. Net worth updates automatically.',
  'holdingsCount': '{count} holdings',
  'assetGroupGoldSilver': 'Gold & Silver',
  'assetGroupDeposits': 'Deposits',
  'assetGroupMarket': 'Market',
  'assetGroupSmallSavings': 'Small savings',
  'assetGroupOther': 'Other',
  'assetGroupCashBank': 'Cash & bank',
  'editHolding': 'Edit holding',
  'markAsSold': 'Mark as sold',
  'deleteHolding': 'Delete holding',
  'confirmDeleteHolding': 'Delete holding?',
  'confirmDeleteHoldingBody': 'This will remove the holding permanently.',
  'confirmMarkSold': 'Mark as sold?',
  'confirmMarkSoldBody': 'This will move the asset to sold history.',
  // Asset Editor
  'assetName': 'Name',
  'assetNameHint': 'e.g. {type} at SBI',
  'invested': 'Invested',
  'currentValue': 'Current value',
  'startDate': 'Start',
  'maturityDate': 'Maturity',
  'returnPct': 'Return % p.a.',
  'tenureMonths': 'Tenure (months)',
  'monthlyInstallment': 'Monthly instalment',
  'units': 'Units / quantity (optional)',
  'notes': 'Notes (optional)',
  'notesHint': 'Bank, folio, locker, anything useful',
  'includeInNetWorth': 'Include in net worth',
  'maturityReminder': 'Remind me at maturity / renewal',
  'liveCalculation': 'Live calculation',
  'useCalculated': 'Use calculated {amount}',
  // Asset Detail
  'assetDetailTitle': 'Asset',
  'valueGain': 'Value / Gain',
  'infoRows': 'Info',
  // Net Worth
  'netWorthTitle': 'Net worth',
  'netWorthChange': 'Change vs last month',
  'netWorthPreset': 'Preset',
  'netWorthLiquid': 'Liquid',
  'netWorthTotal': 'Total',
  'netWorthCustom': 'Custom',
  'netWorthCustomise': 'Customise',
  'netWorthDebtToAsset': 'Debt-to-asset ratio',
  'netWorthLiquidRatio': 'Liquid ratio',
  'netWorthBreakdown': 'Breakdown',
  'netWorthTrend': 'Trend',
  'netWorthTimeframe1M': '1M',
  'netWorthTimeframe6M': '6M',
  'netWorthTimeframe1Y': '1Y',
  'netWorthTimeframeAll': 'All',
  // Goals
  'goalsTitle': 'Goals',
  'newGoal': 'New goal',
  'createCustomGoal': 'Create a custom goal',
  'goalTemplates': 'Templates',
  'goalName': 'What are you saving for?',
  'goalTargetAmount': 'Target amount',
  'goalDeadline': 'By when, and at what return?',
  'goalReturn': 'Expected return % p.a.',
  'goalInflation': 'Inflation % p.a.',
  'goalMonthly': 'Monthly contribution',
  'goalReview': 'Review',
  'goalProgress': 'Progress',
  'goalStatusOnTrack': 'On track',
  'goalStatusSlightlyBehind': 'Slightly behind',
  'goalStatusBehind': 'Behind',
  'goalStatusAchieved': 'Achieved',
  'goalMonthlyNeeded': 'Monthly needed',
  'goalEta': 'ETA',
  'goalAddMoney': 'Add money',
  'goalWithdraw': 'Withdraw',
  'goalPause': 'Pause',
  'goalAchieve': 'Achieve',
  'goalHistory': 'History',
  'goalMilestone25': '25% milestone reached!',
  'goalMilestone50': '50% milestone reached!',
  'goalMilestone75': '75% milestone reached!',
  'goalMilestone100': 'Goal achieved! 🎉',
  'goalStreakDays': '{days}-day streak',
  'goalStreakToday': 'Contributed today',
  'goalBestStreak': 'Best {days} days',
  // Profile
  'profileTitle': 'Profile',
  'unsavedChanges': 'Unsaved changes',
  'unsavedChangesBody':
      'You have unsaved changes. Are you sure you want to leave?',
  'stay': 'Stay',
  'leaveAnyway': 'Leave anyway',
  'saveChanges': 'Save changes',
  'chooseFromGallery': 'Choose from gallery',
  'takePhoto': 'Take a photo',
  'removePhoto': 'Remove photo',
  'clearEmoji': 'Clear emoji',
  'pickEmoji': 'Pick emoji',
  'pickColor': 'Pick color',
  'nickname': 'Nickname',
  'tagline': 'Tagline',
  'dateOfBirth': 'Date of birth',
  'occupation': 'Occupation',
  'city': 'City',
  'phone': 'Phone',
  'email': 'Email',
  'riskProfile': 'Risk profile',
  'riskConservative': 'Conservative',
  'riskBalanced': 'Balanced',
  'riskAggressive': 'Aggressive',
  'emergencyFundMonths': 'Emergency fund (months)',
  'savingsTargetPct': 'Savings target (% of income)',
  'dependents': 'Dependents',
  'businessMode': 'Business mode',
  'currency': 'Currency',
  'incomeDay': 'Income day',
  'moneyProfile': 'Money profile',
  'insights': 'Insights',
  'healthScore': 'Health score',
  'streaksBadges': 'Streaks & badges',
  'currentStreak': '{days}d login streak',
  'longestStreak': '{days}d best streak',
  'totalActiveDays': '{days} active days',
  'preferences': 'Preferences',
  'language': 'Language',
  'theme': 'Theme',
  'accentColor': 'Accent color',
  'appLock': 'App lock',
  'privacyMode': 'Privacy mode',
  'notifications': 'Notifications',
  'backup': 'Backup',
  'dataActions': 'Data actions',
  'exportData': 'Export data',
  'exportCsv': 'Export CSV',
  'exportPdf': 'Export PDF',

  'importData': 'Import data',
  'importCsv': 'Import from CSV',
  'importPdf': 'Import bank statement (PDF)',
  'backupNow': 'Backup now',
  'backupLocal': 'Backup to local file',
  'deleteAllData': 'Delete all data',
  'deleteAllDataConfirm': 'Delete all data?',
  'deleteAllDataBody':
      'Permanently erase everything on this device. This cannot be undone.',
  // Transactions filter bar
  'all': 'All',
  'entry': 'entry',
  'entries': 'entries',
  'accounts': 'Accounts',
  'allAccounts': 'All accounts',
  'txFilters': 'Filter entries',
  // Replaced: 'clearFilters': 'Clear filters',
  'customRangeHint': 'Pick a start and end date',
  'noEntriesFor': 'No entries for',
  'showAllTime': 'Show all time',
  'entriesInAllTime': 'entries in all time',
  'latestEntry': 'latest',
  'nothingHereYet': 'Nothing here yet',
  'nothingHereYetMessage':
      'Every entry you make shows up in this list — newest first.',
  'periodToday': 'Today',
  'periodYesterday': 'Yesterday',
  'periodThisWeek': 'This week',
  'periodLastWeek': 'Last week',
  'periodLast7Days': 'Last 7 days',
  'periodLast30Days': 'Last 30 days',
  'periodThisMonth': 'This month',
  'periodLastMonth': 'Last month',
  'periodThisQuarter': 'This quarter',
  'periodCurrentFy': 'Current FY (Apr–Mar)',
  'periodLastFy': 'Last FY',

  'periodThisYear': 'This year',
  'periodAllTime': 'All time',
  'periodCustom': 'Custom range',
  'undo': 'Undo',
  'loanDeleteTooltip': 'Delete loan',
  'loanDeleteTitle': 'Delete {name}?',
  'loanDeleteIntro': 'This will remove:',
  'loanDeleteItemSchedule': 'Loan and its amortisation schedule',
  'loanDeleteItemScheduleIncomplete': 'Loan and its broken (empty) schedule',
  'loanDeleteItemReminders': '{count} reminder(s) - scheduled alarms cancelled',
  'loanDeleteItemAttachments':
      '{count} encrypted document copy(ies) - files deleted from this device',
  'loanDeleteItemCharges': '{count} prepayment / charge record(s)',
  'loanDeleteKeepEmi':
      'Keep the EMI expenses I already recorded in Transactions',
  'loanDeleteKeepEmiHint': 'Recommended - your spending history stays accurate',
  'loanDeleteRemoveEmi': 'Delete them too',
  'loanDeleteRemoveEmiHint': '{count} linked transaction(s) will be removed',
  'loanDeleteConfirm': 'Delete loan',
  'loanDeleteFailed': 'Could not delete loan',
  'markPaid': 'Mark paid',
  'loanDeleteCopyDiagnostics': 'Copy diagnostics',
  'loanDeleteErrorCopied': 'Diagnostics copied',
  'loanAlreadyDeleted': 'This loan was already deleted',
  'loanDeleted': '{name} deleted',
  'loanRestored': '{name} restored',
  'loanRestoreFailed': 'Could not restore loan',
  'loanScheduleIncomplete': 'Schedule incomplete',
  'loanAllEmisPaid': 'All EMIs paid',
  'loanOverdue': 'Overdue',
  'loanDueToday': 'Due today',
  'loanNextEmi': 'Next EMI',
  'loanIncompleteFix': 'This loan is incomplete - Fix',
  'loanIncompleteHint':
      'Its EMI schedule is missing or incomplete. Fix the details to rebuild it.',
  'loanIncompleteEmiWarning':
      '{count} loan(s) have no schedule - monthly outflow uses their stored EMI',
  'loanPayoffToday': 'Payoff today',
  'loanAccruedInterest': 'Accrued interest',
  'loanForeclosureCharges': 'Foreclosure charges (incl. GST)',
  'loanMoreOptions': 'More options',
  'editLoan': 'Edit loan',
  'howCalculated': 'How this is calculated',
  'addToReminder': 'Add to Reminder',
  'calculate': 'Calculate',
  'costSummary': 'Cost Summary',
  'principal': 'Principal',
  'totalEmiPayments': 'Total EMI payments',
  'totalInterest': 'Total interest',
  'totalCostOfCredit': 'Total cost of credit',
  'aprInclCharges': 'APR (incl. charges)',
  'irrAnnualised': 'IRR (annualised)',
  'nominalAprX12': 'Nominal APR (×12)',
  'equivalentReducingRate': 'Equivalent reducing rate',
  'scanSanctionLetter': 'Scan the sanction letter',
  'scanSanctionLetterHint': 'Fills the form on this phone — you still review everything',
  'lenderName': 'Lender / name',
  'lenderNameHint': 'e.g. HDFC Personal Loan',
  'loanType': 'Type',
  'loanTypeHome': '🏠 Home loan',
  'loanTypePersonal': '💼 Personal loan',
  'loanTypeVehicle': '🚗 Vehicle loan',
  'loanTypeEducation': '🎓 Education loan',
  'loanTypeGold': '🪙 Gold loan',
  'loanTypeFriend': '🤝 Friend / family',
  'loanTypeOther': '📄 Other',
  'loanAmount': 'Loan amount',
  'originalPrincipal': 'Original principal',
  'interestRate': 'Interest rate',
  'interestRateSuffix': '% p.a.',
  'tenure': 'Tenure',
  'tenureSuffix': 'months',
  'rateKindReducing': 'Reducing',
  'rateKindFlat': 'Flat',
  'emiDueDay': 'EMI due day (first: {month})',
  'payFromAccount': 'Pay from account (optional)',
  'payFromAccountHelper': 'Marked-paid EMIs become expenses here',
  'noAccount': 'No account (track informally)',
  'monthlyEmi': 'Monthly EMI',
  'totalInterestLabel': 'Total interest {amount}',
  'effectiveRateLabel': '≈{rate}%\neffective',
  'reducingBalance': 'reducing\nbalance',
  'chargesAndFees': 'Charges & fees',
  'processingFee': 'Processing fee + insurance (upfront)',
  'processingFeeHelper': 'Paid at disbursement (not in EMI)',
  'gstOnCharges': 'GST on charges',
  'gstOnChargesHelper': 'e.g. 18% of processing fee',
  'foreclosureCharge': 'Foreclosure / prepayment charge',
  'foreclosureChargeHelper': 'Charged on prepaid amount (if below min)',
  'minPrepayment': 'Minimum prepayment amount',
  'minPrepaymentHelper': 'No charges if prepayment ≥ this amount',
  'saveLoan': 'Save loan',
  'addLoan': 'Add loan',
  'netDisbursed': 'Net disbursed',
  'upfrontCharges': 'Upfront charges (incl. GST)',
  'amortizationSchedule': 'Amortization schedule',
  'prepaymentHistory': 'Prepayment history',
  'outstanding': 'Outstanding',
  'paidCount': '{paid}/{total} paid',
  'tipsTitle': 'Money tip',
  'tipsNext': 'Next tip',
  'tipsBookmarkAdd': 'Save to favourites',
  'tipsBookmarkRemove': 'Remove from favourites',
  'tipsShare': 'Share tip as image',
  'tipsCardHint': 'Double tap for the next tip',
  'tipsForYou': 'For you now',
  'tipsSettingsTooltip': 'Tip settings',
  'tipsSettingsTitle': 'Money tips',
  'tipsSettingsSubtitle': 'A rotating money tip on Home',
  'tipsEnabled': 'Show tips on Home',
  'tipsLanguage': 'Tip language',
  'tipsLangAuto': 'App language',
  'tipsLangEnglish': 'English',
  'tipsLangHindi': 'हिन्दी',
  'tipsLangOdia': 'ଓଡ଼ିଆ',
  'tipsCategories': 'Categories',
  'tipsCategoriesHint':
      'Pick which kinds of tips can appear. At least one stays on.',
  'tipsShareFooter': 'Dhan Diary · private money diary',
  'tipsShareSubject': 'Money tip from Dhan Diary',
  'tipsDisabledNote': 'Tips are off. Turn them on in Settings → Money tips.',
  'tipsShareFailed': 'Could not share this tip',
  'savingsRateTitle': 'Savings rate',
  'savingsRateKept': 'You kept {pct}% of your income',
  'savingsRateKeptSub': '{saved} kept from {income} income',
  'savingsRateOver': 'Spending went {pct}% past income',
  'savingsRateOverSub': 'Income {income} · spent {spent}',
  'roundupTitle': 'Round-up savings',
  'roundupExplainer':
      'Round up each expense this month and set aside the spare change.',
  'roundupThisMonth': 'this month',
  'roundupFromExpenses': 'from {count} expenses rounded up',
  'roundupEmpty':
      'No spare change yet. Add an expense and your round-up will show up here.',
  'roundupCreateGoal': 'Make it a goal',
  'roundupGoalName': 'Round-up savings',
  'roundupStepSemantic': 'Round up to next {amount}',
  'roundupReminderTitle': 'Weekly round-up reminder',
  'roundupReminderSubtitle':
      'Get a Monday morning prompt to set aside spare change for the week.',
  'roundupReminderDenied':
      'Allow notifications to get the weekly round-up reminder.',
  'roundupReminderNotificationTitle': 'Round-up savings',
  'roundupReminderNotificationBody': 'Set aside {amount} this week',
  'roundupReminderChannelName': 'Round-up reminders',
  'roundupReminderChannelDesc':
      'Optional weekly prompt to set aside spare change',
  'shareSummaryTooltip': 'Share monthly summary',
  'shareSummarySubject': '{month} money summary',
  'shareSummaryHeader': 'Dhan Diary · {month}',
  'shareSummarySpent': 'Spent: {amount}',
  'shareSummaryIncome': 'Income: {amount}',
  'shareSummarySaved': 'Saved: {amount} ({pct}% of income)',
  'shareSummaryOverspent': 'Spent more than income by {amount}',
  'shareSummaryTopCategory': 'Top category: {name} {amount}',
  'shareSummaryTopMerchant': 'Top merchant: {name} {amount}',
  'shareSummaryTxCount': '{count} entries',
  'shareSummaryDayCount': '{count} active days',
  'shareSummaryFooter': 'Shared from Dhan Diary',
  'shareSummaryEmpty': 'Nothing to share for this month yet',
  'shareSummaryFailed': 'Could not open share sheet',
  // Guided first-run onboarding (roadmap B4 / v2.2.0)
  'onbStepOf': 'Step {current} of {total}',
  'onbLanguage': 'Language',
  'onbNamaste': 'Namaste 👋',
  'onbWelcome':
      'Welcome to your private money diary. Everything stays on this device.',
  'onbYourName': 'Your name',
  'onbNameHint': 'Your name',
  'onbNameRequired': 'Please tell us your name',
  'onbCurrency': 'Currency',
  'onbCurrencyInr': '₹  INR (Rupee)',
  'onbContinue': 'Continue',
  'onbBack': 'Back',
  'onbStartTracking': 'Start tracking',
  'onbRhythmTitle': 'Your money rhythm 📅',
  'onbRhythmSubtitle':
      'We count your month from salary day to salary day, not the 1st.',
  'onbMonthlyIncomeOptional': 'Monthly income (optional)',
  'onbIncomeHint': 'e.g. 45,000',
  'onbIncomeInvalid': 'Enter a valid income amount',
  'onbMonthStartsOn': 'Month starts on',
  'onbDay': 'Day',
  'onbDayValue': 'Day {day}',
  'onbFirstDay': '1st',
  'onbPlanTitle': 'One small plan 💰',
  'onbPlanSubtitle':
      'Set a monthly budget now, or skip it. You can add envelopes later.',
  'onbFirstBudgetLabel': 'Monthly budget (optional)',
  'onbBudgetHint': 'e.g. 30,000',
  'onbBudgetInvalid': 'Enter a valid budget amount',
  'onbDemoTitle': 'Add sample data',
  'onbDemoSubtitle':
      'See charts and reports with realistic sample entries. Sample data is marked and can be removed anytime without touching your own entries.',
  'onbStyleTitle': 'Make it yours 🎨',
  'onbStyleSubtitle':
      'Pick an accent — it applies instantly. You can change everything later in Settings.',
  'onbTheme': 'Theme',
  'onbThemeSystem': 'System',
  'onbThemeLight': 'Light',
  'onbThemeDark': 'Dark',
  'onbAmoledTitle': 'AMOLED black',
  'onbAmoledSubtitle': 'True black in dark mode — saves battery',
  'onbPrivacyTitle': 'Privacy mode',
  'onbPrivacySubtitle': 'Hide amounts until you tap to reveal',
  'onbAccentLabel': 'Accent colour {n}',
  'onbFinishFailed': 'Could not finish setup. Please try again.',
  // Spending forecast on the Home hero (roadmap B1 / v2.2.0)
  'forecastAtPace': 'At this pace, month-end spend ≈ {amount}',
  'forecastBasis': 'Estimate from {days} days so far',
  'forecastSemantic':
      'Spending forecast (estimate): at this pace, month-end spend is about {amount}, based on {days} days so far.',
  'forecastSheetTitle': 'Spending forecast (estimate)',
  'forecastSheetExplain':
      'Spending so far ÷ days elapsed × days in the month. It assumes the same pace continues and is only an estimate.',
  'forecastSheetRow': 'Based on {elapsed} of {total} days',
  // "What changed this month" recap (roadmap B2 / v2.2.0)
  'recapTitle': 'What changed this month',
  'recapBasis': 'First {days} days vs same days last month',
  'recapMore': '{amount} more',
  'recapLess': '{amount} less',
  'recapUncategorised': 'Uncategorised',
  'recapSemanticRow': '{name}: {change} than the same days last month',
  // Bill calendar (roadmap B3 / v2.2.0)
  'billCalendarTitle': 'Bill calendar',
  'billCalendarIntro':
      'EMIs, unpaid card bills and active reminders for the month. Read-only.',
  'billCalendarPrevMonth': 'Previous month',
  'billCalendarNextMonth': 'Next month',
  'billCalendarToday': 'Today · {date}',
  'billCalendarOn': 'Due {date}',
  'billCalendarNothingOnDay': 'Nothing due on this day.',
  'billCalendarEmptyMonth': 'No EMIs, card bills or reminders due this month.',
  'billCalendarLoadFailed': 'Could not load the bill calendar.',
  'billKindEmi': 'Loan EMI',
  'billKindCard': 'Card bill',
  'billKindReminder': 'Reminder',
  'billOverdue': 'Overdue',
  'billDayHas': '{n} due',
  'billDayNone': 'nothing due',
  // UPI autopay / mandate tracker (roadmap B6 / v2.2.0)
  'upiMandatesTitle': 'UPI autopay',
  'upiMandatesSettingsSubtitle':
      'Track autopay mandates from statements or manual add',
  'upiMandatesIntro':
      'Track UPI autopay mandates in one place. Suggestions come only from explicit autopay words in imported statements — nothing is tracked until you choose.',
  'upiMandatesAdd': 'Add mandate',
  'upiMandatesSuggestionsTitle': 'From your statements ({n})',
  'upiMandatesSuggestionsHint':
      'Explicit autopay words found in imported expenses. Track one to review it, or dismiss it for good.',
  'upiTrack': 'Track',
  'upiFromStatement': 'From statement',
  'upiMandatesSummaryActive': 'Active mandates',
  'upiMandatesSummaryMonthly': 'Monthly equivalent',
  'upiMandatesSummaryNext': 'Next debit',
  'upiMandatesNoneScheduled': 'Nothing scheduled',
  'upiMandatesNextOn': 'Next debit {date}',
  'upiMandatesPausedLabel': 'Paused',
  'upiMandatesActiveSection': 'Active mandates',
  'upiMandatesPausedSection': 'Paused',
  'upiMandatesEmptyTitle': 'No mandates tracked yet',
  'upiMandatesEmptyMessage':
      'Add an autopay mandate yourself, or import a bank statement with autopay entries to review suggestions. Everything stays on this phone.',
  'upiMandatesLoadFailed': 'Could not load mandates.',
  'upiMandatesPause': 'Pause',
  'upiMandatesResume': 'Resume',
  'upiMandatesEdit': 'Edit',
  'upiMandatesFrequencyMonthly': 'Monthly',
  'upiMandatesFrequencyQuarterly': 'Quarterly',
  'upiMandatesFrequencyHalfYearly': 'Half-yearly',
  'upiMandatesFrequencyYearly': 'Yearly',
  'upiMandatesEditorNew': 'New mandate',
  'upiMandatesEditorEdit': 'Edit mandate',
  'upiMandatesMerchantLabel': 'Merchant or biller',
  'upiMandatesMerchantHint': 'e.g. Airtel Postpaid',
  'upiMandatesAmountLabel': 'Amount (optional)',
  'upiMandatesFrequencyLabel': 'Frequency',
  'upiMandatesAnchorLabel': 'First / anchor debit date',
  'upiMandatesActiveSwitch': 'Mandate active',
  'upiMandatesActiveOn': 'Shown in the active list',
  'upiMandatesActiveOff': 'Kept in the paused list',
  'upiMandatesNoteLabel': 'Note (optional)',
  'upiMandatesNoteHint': 'e.g. 12-month plan, ends March',
  'upiMandatesMerchantRequired': 'Give the mandate a merchant or biller name',
  'upiMandatesSaveFailed': 'Could not save the mandate. Try again.',
  'upiMandatesSaved': 'Mandate added',
  'upiMandatesUpdated': 'Mandate updated',
  'upiMandatesDeleted': 'Mandate deleted',
  'upiMandatesPausedToast': 'Mandate paused',
  'upiMandatesResumedToast': 'Mandate resumed',
  'upiSuggestionDismissed': 'Suggestion dismissed',
  'upiMandatesDeleteConfirmTitle': 'Delete mandate?',
  'upiMandatesDeleteConfirmBody':
      'This removes the mandate from this phone. Imported statements are not changed.',

  // Settings & Profile localisation (roadmap B5 phase 1)
  'themeSystem': 'System',
  'themeLight': 'Light',
  'themeDark': 'Dark',
  'amoledBlack': 'AMOLED black',
  'amoledSubtitle': 'True black in dark mode',
  'accent': 'Accent',
  'accentOption': 'Accent {n}: {name}',
  'disabledLabel': 'Disabled',
  'enabledBiometricPin': 'Enabled (biometric/PIN)',
  'amountsHidden': 'Amounts hidden',
  'amountsVisible': 'Amounts visible',
  'allDataDeleted': 'All data deleted from this phone.',
  'deleteAllFailed': 'Could not delete everything: {error}',
  'couldNotOpenBrowser': 'Could not open a browser. Visit {url}',
  'setAppearanceTitle': 'Appearance',
  'homeWidgetTitle': 'Home-screen widget',
  'homeWidgetSubtitle':
      'See this month\'s spend, income and savings at a glance',
  'privacySecuritySection': 'Privacy & security',
  'privacyModeSubtitle': 'Hide all amounts behind ••••',
  'privacyPolicyTitle': 'Privacy policy',
  'privacyPolicySubtitle':
      'What is stored, what leaves your phone, and how to delete it',
  'netWorthTrackerTitle': 'Net worth tracker',
  'netWorthTrackerSubtitle': 'Monthly assets, liabilities and trend',
  'splitBillsTitle': 'Split bills',
  'splitBillsSubtitle': 'Share expenses with friends and track settlements',
  'taxSaverTitle': 'Tax saver',
  'taxSaverSubtitle': '80C, 80D & 24(b) deductions from your transactions',
  'automationSection': 'Automation',
  'smsImportTitle': 'SMS import',
  'smsCaptureTitle': 'SMS capture',
  'smsImportSubtitle': 'Paste a bank or UPI text, or share it to Dhan Diary',
  'smsCaptureSubtitle': 'Turn bank & UPI texts into drafts — on-device',
  'smsAccessIsOff': 'Android only',
  'smsPermissionRequired':
      'SMS capture reads the phone inbox, so it is available on Android phones only.',
  'smsPermissionDescription':
      'Dhan Diary can read bank and UPI SMS to suggest transactions. You review every message — nothing is added automatically.',
  'smsNothingFound': 'No new payment messages found.',
  'smsScanAgain': 'Scan again',
  'smsPasteInstead': 'Paste a message instead',
  'smsDays7': 'Last 7 days',
  'smsDays30': 'Last 30 days',
  'smsDays90': 'Last 90 days',
  'smsMessageDismissed': 'Message dismissed',
  'smsTryAgain': 'Try again',
  'smsAllow': 'Allow',
  'smsReadOnly': 'Could not scan',
  'smsOnPhone': 'Parsing happens entirely on this phone.',
  'smsNothingEntered': 'No payment details found in that message.',
  'smsBankUpipayment': 'bank or UPI payment',
  'smsPrivacyReadOnly':
      'Read-only access — messages are never sent or changed.',
  'smsParsingOnPhone': 'Parsing happens entirely on this phone.',
  'smsNothingUntilAdd': 'Nothing enters your ledger until you tap Add.',
  'smsOptionalManual':
      'Optional — manual entry, voice and CSV import work without it.',
  'smsBullet1': 'Turn payment texts into drafts',
  'smsBullet2':
      'Dhan Diary can read bank and UPI SMS to suggest transactions. You review every message — nothing is added automatically.',
  'smsBullet3': 'Parsing happens entirely on this phone.',
  'smsBullet4': 'Nothing enters your ledger until you tap Add.',
  'updated': 'Updated',
  'gstScannerTitle': 'GST invoice scanner',
  'gstScannerSubtitle':
      'Scan invoice photos for GSTIN, HSN & tax amounts — on-device OCR',
  'taxPackTitle': 'Tax pack export',
  'taxPackExport': 'Tax pack export',
  'taxPackDeductionsSection': 'Tax pack deductions',
  'taxPackSection80c': 'Section 80C',
  'taxPackSection80d': 'Section 80D',
  'taxPackSection24b': 'Section 24(b)',
  'taxPackTotalDeductions': 'Total deductions',
  'taxPackExportSuccess': 'Tax pack exported successfully',
  'taxPackError': 'Tax pack export error',
  'recurringBillDetectionTitle': 'Recurring bill detection',
  'recurringBillDetectionSubtitle':
      'Scan transactions for recurring patterns and create reminders',
  'subscriptionAuditSettingsSubtitle':
      'Track subscriptions and get alerts for price hikes',
  'autoScanOnOpenTitle': 'Auto-scan on app open',
  'autoScanOnOpenSubtitle':
      'Silently check for new bank/UPI SMS when opening the app. Drafts are saved on this phone; you still review before adding.',
  'backgroundSmsCaptureTitle': 'Background SMS capture',
  'backgroundSmsCaptureSubtitle':
      'Capture incoming bank/UPI SMS instantly in the background (even when app is closed). Requires RECEIVE_SMS permission. Drafts are queued on this phone; you still review before adding.',
  'backgroundSmsPermissionRequired':
      'RECEIVE_SMS permission is required for background capture',
  'dataSectionTitle': 'Data',
  'notificationsTitle': 'Notifications',
  'toolsTitle': 'Tools',
  'demoDataTitle': 'Demo data',
  'demoDataSubtitle':
      'Adds ₹-realistic sample transactions to try charts & reports',
  'exportCsvPdfTitle': 'Export CSV / PDF',
  'exportCsvPdfSubtitle': 'Monthly, yearly or all-time statement',
  'documentImportTitle': 'Document import',
  'documentImportSubtitle': 'Scan loan papers and receipts on this phone',
  'backupSyncTitle': 'Backup & Sync',
  'backupSyncSubtitle': 'Encrypted cloud sync, snapshots, recovery keys',
  'encryptedBackupTitle': 'Encrypted backup',
  'encryptedBackupSubtitle':
      'Save or restore a passphrase-locked .ambackup file',
  'importCsvSubtitle': 'Add transactions from a spreadsheet export',
  'importPdfSubtitle': 'Read statement text on this phone — no upload',
  'demoLoadedToast': 'Demo data loaded — check the Dashboard',
  'demoRemovedToast': 'Demo data removed',
  'widgetPinConfirm': 'Confirm on your home screen to add the widget',
  'widgetPinPicker': 'Open your launcher\'s widget picker to add Dhan Diary',
  'aboutOfflineBlurb':
      'Offline-first. No ads, no tracking. Records stay in this app\'s private storage unless you choose to export or sync them. Encrypted backups are available.',
  'aboutAppLabel': 'App',
  'aboutFlavorLabel': 'Flavor',
  'aboutVersionLabel': 'Version',
  'aboutPackageLabel': 'Package',
  'aboutSigningCertLabel': 'Signing cert',
  'copyBuildInfo': 'Copy build info',
  'buildInfoCopied': 'Build info copied',
  'checkForUpdates': 'Check for updates',
  'appLockPinRequired': 'Require a PIN when opening the app',
  'appLockPinBiometricOn': 'PIN + biometric unlock is on',
  'appLockPinOn': '4-digit PIN unlock is on',
  'blockScreenshotsTitle': 'Block screenshots',
  'blockScreenshotsSubtitle': 'Also hides the app in the recent-apps preview',
  'photoUpdated': 'Photo updated',
  'photoRemoved': 'Photo removed',
  'profileSaved': 'Profile saved',
  'personalProfileTitle': 'Personal profile',
  'nameRequiredLabel': 'Name *',
  'nameHint': 'Your full name',
  'nameRequiredError': 'Name is required',
  'nicknameHint': 'How friends call you',
  'taglineHint': 'A line that describes you',
  'enterValidAmount': 'Enter a valid amount',
  'choosePhoto': 'Choose photo',
  'chooseEmoji': 'Choose emoji',
  'chooseColour': 'Choose colour',
  'chooseEmojiTitle': 'Choose an emoji',
  'chooseColourTitle': 'Choose a colour',
  'yourNamePlaceholder': 'Your Name',
  'youFallback': 'You',
  'healthShort': 'Health',
  'financialHealthScore': 'Financial health score',
  'healthExcellent': 'Excellent! You\'re on top of your finances.',
  'healthGood': 'Good progress — a few tweaks will boost your score.',
  'healthSetUp': 'Set up your profile and start tracking to improve.',
  'weekWarrior': 'Week warrior',
  'monthlyMaster': 'Monthly master',
  'themeAndAccent': 'Theme & accent',
  'privacyTitle': 'Privacy',
  'manageRemindersAlerts': 'Manage reminders & alerts',
  'backupRestoreTitle': 'Backup & restore',
  'backupRestoreSubtitle': 'Encrypted .ambackup file on this phone',
  'remindersTitle': 'Reminders',
  'remindersSubtitle': 'Bill, EMI, SIP reminders',
  'overdueAlertsTitle': 'Overdue alerts',
  'overdueAlertsSubtitle': 'When a recurring payment is late',
  'milestoneCelebrationsTitle': 'Milestone celebrations',
  'milestoneCelebrationsSubtitle': 'Goal progress celebrations',
  'exportDataSubtitle': 'CSV / PDF statement',
  'importDataSubtitle': 'CSV / Bank statement (PDF)',
  'deleteAllDataSubtitle': 'Permanently erase everything',
  'importCsvSheetSubtitle': 'Spreadsheet / bank CSV export',
  'importPdfSheetSubtitle': 'Read on this phone — no upload',
  'deleteAllDataDetailedBody':
      'This permanently deletes every account, transaction, budget, loan, goal, receipt, document and setting on this phone. It cannot be undone. Create a backup first if you might need this data.',
  // B5 phase 1 follow-ups
  'settingsTitle': 'Settings',
  'languageEnglish': 'English',
  'languageHindi': 'हिन्दी',
  'languageOdia': 'ଓଡ଼ିଆ',
  'accentIndigo': 'Indigo',
  'accentEmerald': 'Emerald',
  'accentOcean': 'Ocean',
  'accentSunrise': 'Sunrise',
  'accentRose': 'Rose',
  'accentViolet': 'Violet',
  'startupErrorTitle': 'Could not open your data',
  'startupErrorBody':
      'Your data is still safe on this device — nothing was deleted. Tap Retry. If this keeps happening, restart the app, and only reinstall after exporting a backup from a working build.',
  'currencyInr': 'INR (₹)',
  'currencyUsd': 'USD (\$)',
  'appLockSetupOnToast':
      'App lock is on. The app will ask for your PIN when it opens.',
  'appLockPinUpdatedToast': 'PIN updated.',
  'appLockTurnedOffToast': 'App lock turned off.',
  'appLockManagerSubtitle':
      'Locks after 30s in the background or on a fresh start.',
  'appLockEnableBiometric': 'Enable biometric unlock',
  'appLockBiometricUnlock': 'Biometric unlock',
  'appLockBiometricSubtitle': 'Fingerprint or face, with PIN as fallback',
  'appLockBiometricCancelled': 'Biometric check was cancelled.',
  'appLockChangePin': 'Change PIN',
  'appLockLockNow': 'Lock now',
  'appLockTurnOff': 'Turn off app lock',
  'appLockManagerFooter':
      'Your PIN is stored as a salted hash in Android Keystore-backed storage. It cannot be recovered — if you forget it, the only way back in is to erase the app data.',
  'appLockCurrentPinTitle': 'Current PIN',
  'appLockCreatePinTitle': 'Create a PIN',
  'appLockChooseNewPinTitle': 'Choose a new PIN',
  'appLockConfirmPinTitle': 'Confirm your PIN',
  'appLockConfirmNewPinTitle': 'Confirm new PIN',
  'appLockDisablePrompt': 'Enter your 4-digit PIN to confirm.',
  'appLockCurrentPrompt': 'Enter your 4-digit PIN to continue.',
  'appLockCreatePrompt':
      'Pick 4 digits you will remember. There is no way to recover it.',
  'appLockChooseNewPrompt':
      'Pick 4 new digits. There is no way to recover them.',
  'appLockConfirmPrompt': 'Enter the same 4 digits again.',
  'appLockWrongPin': 'Wrong PIN. Try again.',
  'appLockPinMismatch': 'PINs did not match. Choose again.',
  'appLockSavePinFailed': 'Could not save the PIN. Try again.',
  'appLockSetupBiometricSubtitle': 'Confirm once to turn it on',
  'appLockSetupFooter':
      'If you forget this PIN you will have to erase the app data. Set up an encrypted backup after enabling the lock.',
  'lockBiometricIncomplete': 'Biometric unlock did not complete',
  'lockTooManyAttempts': 'Too many attempts. Try again in {s}s',
  'lockTryAgainIn': 'Try again in {s}s',
  'lockWelcomeBack': 'Welcome back',
  'lockEnterPin': 'Enter your 4-digit PIN',
  'lockForgotPin': 'Forgot PIN?',
  'lockResetTitle': 'Forgot your PIN?',
  'lockResetBody':
      'The PIN protects an encryption key held by Android and cannot be recovered. The only way back in is to erase every transaction, account and setting on this phone, then start fresh.\n\nIf you made an encrypted backup, you can restore it after setting up the app again — you will need its passphrase.',
  'lockResetErase': 'Erase everything and reset',
  'lockResetBack': 'Back to PIN',
  'lockResetFailed': 'Could not reset: {error}',

  // Quick Entry (B5 Phase 3)
  'quickMove': 'Move',
  'quickSaved': 'Saved!',
  'quickEnterAmount': 'Enter amount',
  'quickTapToSet': 'Tap to set · long-press to add',
  'quickContinueOrEnter': 'Tap Continue or enter amount',
  'quickNoCategories': 'No categories found. Add some in Settings.',
  'quickNoAccounts': 'No accounts found. Add one in Settings.',
  'quickCategoryLabel': 'Category',
  'quickDateLabel': 'Date',
  'quickNoteLabel': 'Note',
  'quickNoteFieldSemantic': 'Note field',
  'quickTemplates': 'Quick Templates',
  'quickReviewAndTapSave': 'Review and tap Save',
  'quickExpense': 'Expense',
  'entryRemoved': 'Entry removed',
  'pinBackspace': 'Backspace',
  'navGoals': 'Goals',
  'goalNew': 'New goal',
  'goalCreateCustom': 'Create a custom goal',
  'goalCreate': 'Create goal',
  'goalNice': 'Nice!',
  'goalWhatSaving': 'What are you saving for?',
  'goalByWhen': 'By when, and at what return?',
  'goalSetFirst': 'Set your first goal',
  'goalSetFirstMsg':
      'A goal turns a wish into a monthly number. We calculate how much to set aside and how long it will take.',
  'goalStartTemplate': 'Start from a template',
  'next': 'Next',
  'addMoney': 'Add',
  // Budgets & envelopes
  'budgetsSectionHeader': 'Category envelopes',
  'addEnvelope': 'Add',
  'noEnvelopesYet':
      'No envelopes yet — cap a category like Food or Transport to track it against a limit.',
  'setMonthlyBudget': 'Set monthly budget',
  'aCapForEverythingYouSpend': 'A cap for everything you spend',
  'addAnEnvelope': 'Add an envelope',
  'capOneCategory': 'Cap one category, like Food or Transport',
  'rollOverUnusedBudget': 'Roll over unused budget',
  'rollOverUnusedBudgetSubtitle':
      'Whatever is left this month is added to next month',
  'overallMonthlyBudget': 'Overall monthly budget',
  'budgetEnvelopeHint':
      'Envelope spending turns red as you approach the limit, and unused budget can roll over to the next month.',
  // Net worth additions
  'liabilities': 'Liabilities',
  'nothingToShowYet': 'Nothing to show yet',
  'nothingToShowYetMsg':
      'Add a fixed deposit, stock or property in Assets to see your net worth build up automatically.',
  'done': 'Done',
  // Cards detail
  'couldNotLoadCard': 'Could not load card detail',
  'cardNotFound': 'Card not found',
  'cardDeleted': 'It may have been deleted.',
  'thisCycle': 'This cycle',
  'pastStatements': 'Past statements',
  'payBill': 'Pay bill',
  // Localised date formatting (B5 phase 6)
  'monthShortJan': 'Jan',
  'monthShortFeb': 'Feb',
  'monthShortMar': 'Mar',
  'monthShortApr': 'Apr',
  'monthShortMay': 'May',
  'monthShortJun': 'Jun',
  'monthShortJul': 'Jul',
  'monthShortAug': 'Aug',
  'monthShortSep': 'Sep',
  'monthShortOct': 'Oct',
  'monthShortNov': 'Nov',
  'monthShortDec': 'Dec',
  'monthLongJan': 'January',
  'monthLongFeb': 'February',
  'monthLongMar': 'March',
  'monthLongApr': 'April',
  'monthLongMay': 'May',
  'monthLongJun': 'June',
  'monthLongJul': 'July',
  'monthLongAug': 'August',
  'monthLongSep': 'September',
  'monthLongOct': 'October',
  'monthLongNov': 'November',
  'monthLongDec': 'December',
  'weekdayMon': 'Mon',
  'weekdayTue': 'Tue',
  'weekdayWed': 'Wed',
  'weekdayThu': 'Thu',
  'weekdayFri': 'Fri',
  'weekdaySat': 'Sat',
  'weekdaySun': 'Sun',
  // Reminders (B5 phase 7)
  'reminderShowList': 'Show list',
  'reminderShowCalendar': 'Show calendar',
  'reminderMore': 'More',
  'reminderNew': 'New reminder',
  'reminderLoadFailed': 'Could not load reminders: {error}',
  'reminderEmptyTitle': 'No reminders yet',
  'reminderEmptyMessage':
      'Add rent, EMI, card bills or renewals. They fire offline, on time, even after a reboot.',
  'reminderAdd': 'Add a reminder',
  'reminderNoneTitle': 'No reminders',
  'reminderNoneMessage': 'Add one to get a nudge before it is due.',
  'reminderNext7Days': 'Next 7 days',
  'reminderLater': 'Later',
  'reminderSnoozedUntil': 'Snoozed until {time}',
  'reminderReopen': 'Reopen',
  'reminderMarkPaidDone': 'Mark paid / done',
  'reminderMarkedDone': 'Marked done',
  'reminderMarkedPaidNext': 'Marked paid — next cycle scheduled',
  'reminderNotificationsOffTitle': 'Notifications are off',
  'reminderNotificationsOffBody':
      'Reminders will not alert you. Allow notifications for Dhan Diary.',
  'reminderNotificationsOffSettings':
      'If no prompt appeared, open Settings → Apps → Dhan Diary → Notifications and allow them.',
  'reminderExactAlarmTitle': 'Allow exact alarms',
  'reminderExactAlarmBody':
      'Android may delay reminders by minutes. Allow "Alarms & reminders" for this app.',
  'reminderExactAlarmSettings':
      'Android 14+ may not show a dialog: open Settings → Apps → Dhan Diary → Alarms & reminders, then return here.',
  'reminderEnable': 'Enable',
  'reminderAllow': 'Allow',
  'reminderGuideTitle': 'Keep reminders reliable',
  'reminderGuideIntro':
      'Dhan Diary schedules alarms on your phone — no internet or account involved. Android can still delay them when battery saving is aggressive.',
  'reminderTipAllowNotifications': 'Allow notifications',
  'reminderTipAllowNotificationsBody':
      'Android 13+: Settings → Apps → Dhan Diary → Notifications → Allow.',
  'reminderTipAllowAlarms': 'Allow alarms & reminders',
  'reminderTipAllowAlarmsBody':
      'Android 12+: Settings → Apps → Special access → Alarms & reminders → Allow.',
  'reminderTipBattery': 'Battery: unrestricted',
  'reminderTipBatteryBody':
      'Settings → Apps → Dhan Diary → Battery → Unrestricted (or Don\'t optimize).',
  'reminderGuideBrands': 'Aggressive phone brands',
  'reminderTipXiaomiTitle': 'Xiaomi / Redmi / POCO',
  'reminderTipXiaomiBody':
      'Security → Autostart → allow. Battery saver → No restrictions. Lock Dhan Diary in the recent-apps screen.',
  'reminderTipSamsungTitle': 'Samsung',
  'reminderTipSamsungBody':
      'Battery → Background usage limits → Never sleeping apps → add Dhan Diary.',
  'reminderTipOppoTitle': 'Oppo / Vivo / Realme / OnePlus',
  'reminderTipOppoBody':
      'Allow Auto-start and background activity; set battery to Don\'t optimize / Unrestricted.',
  'reminderGotIt': 'Got it',
  'reminderNameRequired': 'Give the reminder a name',
  'reminderUpdated': 'Reminder updated',
  'reminderAdded': 'Reminder added',
  'reminderDeleted': 'Reminder deleted',
  'reminderTestSent': 'Test notification sent',
  'reminderEdit': 'Edit reminder',
  'reminderNameLabel': 'What is it?',
  'reminderNameHint': 'e.g. HDFC credit card bill',
  'reminderDueDate': 'Due date',
  'reminderRemindAt': 'Remind at',
  'reminderRemindMe': 'Remind me',
  'reminderOnDay': 'On the day',
  'reminderOneDayBefore': '1 day before',
  'reminderDaysBefore': '{days} days before',
  'reminderRepeat': 'Repeat',
  'reminderUntilPaidHint':
      'Reminds you every day after the due date until you mark it paid.',
  'reminderActive': 'Reminder active',
  'reminderActiveOn': 'Will notify you at {time}',
  'reminderActiveOff': 'Kept in the list, but muted',
  'reminderTest': 'Test',
  'reminderAddButton': 'Add reminder',
  'repeatOnce': 'Once',
  'repeatOneTime': 'One-time',
  'repeatEveryMonth': 'Every month',
  'repeatUntilPaid': 'Until paid',
  'reminderKindCreditCardBill': 'Credit card bill',
  'reminderKindCardStatement': 'Card statement',
  'reminderKindRent': 'Rent',
  'reminderKindBill': 'Bill',
  'reminderKindSubscription': 'Subscription',
  'reminderKindInsurance': 'Insurance',
  'reminderKindSip': 'SIP / investment',
  'reminderOverdueByOne': 'Overdue by 1 day',
  'reminderOverdueByDays': 'Overdue by {days} days',
  'reminderDueTomorrow': 'Due tomorrow',
  'reminderDueInDays': 'Due in {days} days',
  'reminderDueInOneDay': 'Due in 1 day',
  'timeAm': 'am',
  'timePm': 'pm',
  'reminderChannelName': 'Payment reminders',
  'reminderChannelDesc':
      'Due-date alerts for bills, EMIs, rent and renewals. All local.',
  'reminderSnooze1h': 'Snooze 1h',
  'reminderOpen': 'Open',
  'reminderTestLabel': 'Test reminder',
  'splitLoadError': 'Could not load splits: {error}',
  'splitEmptyTitle': 'No bill splits yet',
  'splitEmptyMessage':
      'Split a restaurant bill, trip expenses or shared subscriptions with friends.',
  'splitCreateFirst': 'Create first split',
  'splitNew': 'New split',
  'splitYourSplits': 'Your splits',
  'splitMembersLoadError': 'Could not load members',
  'splitPaidOfTotal': '{paid} of {total} paid',
  'splitEditTitle': 'Edit split',
  'splitTitleLabel': 'Title',
  'splitTitleHelper': 'e.g. "Dinner at Taj", "Goa trip"',
  'splitDateLabel': 'Date',
  'splitTotalLabel': 'Total amount',
  'splitTotalHelper': 'Total bill amount to split',
  'splitPaidByOptional': 'Paid by (optional)',
  'splitSelectPayer': 'Select account that paid',
  'splitUnknownAccount': 'Unknown account',
  'splitNoteHelper': 'Any extra details',
  'splitMembers': 'Members',
  'splitSharesTotal': 'Shares total: ',
  'splitBalanced': '✓ Balanced',
  'splitMismatch': '⚠ Mismatch',
  'splitCreate': 'Create split',
  'splitNoneCash': 'None (cash)',
  'splitShare': 'Share',
  'splitMarkPaid': 'Mark paid',
  'splitMarkUnpaid': 'Mark unpaid',
  'splitPaid': 'Paid',
  'splitUnpaid': 'Unpaid',
  'splitRemove': 'Remove',
  'splitUpdated': 'Split updated',
  'splitCreated': 'Split created',
  'splitDeleted': 'Split deleted',
  'sharedExpensesTitle': 'Shared expenses',
  'sharedExpensesSubtitle': 'Track offline split settlements and balances',
  'sharedExpenseCreate': 'New shared expense',
  'sharedExpenseEdit': 'Edit shared expense',
  'sharedExpenseMembers': 'Members',
  'sharedExpenseTotal': 'Total',
  'sharedExpenseShare': 'Share',
  'sharedExpenseNetOwed': 'Net owed',
  'sharedExpenseSettled': 'Settled',
  'sharedExpenseSettleUp': 'Settle up',
  'sharedExpenseImport': 'Import shared',
  'sharedExpenseExport': 'Export shared',
  'sharedExpenseImportError': 'Import error',
  'sharedExpenseExportSuccess': 'Exported shared expense file',
  'sharedExpenseNoSplits': 'No splits to export',
  'sharedExpenseAllSettled': 'All settled',
  'sharedExpenseOwes': 'Owes',
  'sharedExpenseNoMembers': 'No members on this split',
  'sharedExpenseSettleAll': 'Settle all',
  'sharedExpensePassphrase': 'File passphrase',
  'sharedExpenseReenterPassphrase': 'Re-enter passphrase',
  'sharedExpensePassphraseHint':
      'Use at least 8 characters. Share the passphrase separately with the other person.',
  'sharedExpensePassphraseRequired': 'Enter the file passphrase.',
  'sharedExpensePassphraseShort':
      'Use a passphrase of at least 8 characters.',
  'sharedExpensePassphraseMismatch': 'The passphrases do not match.',
  'sharedExpenseImportDone':
      'Imported {added} new and merged {merged} shared expense(s).',
  'sharedExpenseImportInvalid':
      'Choose a Dhan Diary shared expense file (.dhanShare).',
  'sharedExpenseExportError': 'Export error',
  'accTypeCash': 'Cash',
  'accTypeBank': 'Bank',
  'accTypeUpi': 'UPI',
  'accTypeWallet': 'Wallet',
  'accTypeCard': 'Card',
  'accTypeOther': 'Other',
  'taxFyTooltip': 'Financial year',
  'taxFyLabel': 'FY {fy}',
  'taxLoadError': 'Could not compute tax estimates: {error}',
  'taxYourDeductions': 'Your deductions',
  'taxTotalDeduction': 'Total deduction',
  'taxSummaryOfTotal': 'of {limit} across 80C, 80D & 24(b)',
  'taxHeadroomUsed': '{percent}% of your total head-room used',
  'taxAddEntriesHint': 'Add tax-saving entries to see them counted here',
  'taxSection80cTitle': 'Investments & savings',
  'taxSection80dTitle': 'Health insurance',
  'taxSection24bTitle': 'Home-loan interest',
  'taxOverCap':
      'Over the {section} cap — the extra does not add to your deduction',
  'taxRemainingHeadroom': 'Remaining head-room: ',
  'taxOfLimit': 'of {limit}',
  'taxContributionOther': 'Other',
  'taxEmptyTitle': 'No tax-relevant entries yet',
  'taxEmptyBody':
      'Add investments or premiums with categories like PPF, LIC, ELSS, or Health insurance and they will appear here.',
  'taxDisclaimer':
      'Estimates are derived from your transactions and the standard 80C / 80D / 24(b) limits. Verify figures with your CA before filing.',
  'gstRescan': 'Re-scan',
  'gstPickImageError': 'Could not pick image: {error}',
  'gstScanFailed': 'Scan failed: {error}',
  'gstDraftFailed': 'Could not build a draft from this invoice.',
  'gstReadingInvoice': 'Reading invoice…',
  'gstScanTitle': 'Scan a GST invoice',
  'gstScanIntro':
      'Take a photo or choose an image. The app reads the text on this phone — nothing is uploaded.',
  'gstCamera': 'Camera',
  'gstGallery': 'Gallery',
  'gstRetake': 'Retake',
  'gstRechoose': 'Rechoose',
  'gstCouldNotScan': 'Could not scan',
  'gstClearerPhotoHint':
      'Try a clearer photo with good lighting, or choose a different image.',
  'gstFieldGstin': 'GSTIN',
  'gstFieldHsn': 'HSN/SAC',
  'gstFieldInvoiceNo': 'Invoice #',
  'gstFieldDate': 'Date',
  'gstFieldSupply': 'Supply',
  'gstSupplyIntra': 'Intra-state',
  'gstSupplyInter': 'Inter-state',
  'gstFieldTaxable': 'Taxable',
  'gstFieldCgst': 'CGST',
  'gstFieldSgst': 'SGST',
  'gstFieldIgst': 'IGST',
  'gstFieldTotalGst': 'Total GST',
  'gstFieldGrandTotal': 'Grand Total',
  'gstParsedFields': 'Parsed fields',
  'gstNoFields':
      'No GST fields were recognized. The image may be too blurry or not an invoice.',
  'gstAddAsExpense': 'Add as expense',
  'gstEmptyTitle': 'No invoice data found',
  'gstEmptyBody':
      'The image was read but no GSTIN, HSN or tax amounts were detected. Try a clearer photo of the invoice header.',
  'gstInfoBanner':
      'All OCR happens on this device using Google ML Kit. The image never leaves your phone. Parsed amounts are shown for review before anything is saved.',
  'gstNoTextFound': 'No text was found in that image.',
  'gstOcrMobileOnly': 'OCR is only available on Android and iOS.',
  'gstOcrReadFailed': 'Could not read the image: {error}',
  'syncTitle': 'Backup & Sync',
  'syncEnable': 'Enable Backup & Sync',
  'syncConsentTitle': 'Backup & Sync',
  'syncConsentBody': 'Optional end-to-end encrypted sync and backup. Your financial data stays private: a passphrase-derived key encrypts everything before it leaves this device. No one — not us, not your cloud provider — can read it.',
  'syncConsentFeatures': '• AES-256-GCM encryption with Argon2id key derivation\n• 24-word recovery key for disaster recovery\n• Daily, weekly, monthly encrypted snapshots (7/4/6 retained)\n• Conflict review instead of silent overwrite\n• Works with any folder (local, SD card, cloud-synced folder)\n• Guest/offline mode is the default — nothing happens until you enable it',
  'syncConsentPrivacy': 'Privacy: No analytics, no ads, no tracking. You control your data. Card numbers, CVV, PAN, Aadhaar, passwords, and SMS bodies are never uploaded. See Privacy Policy for details.',
  'syncCreateVault': 'Create Vault Passphrase',
  'syncVaultInfo': 'This passphrase encrypts your data locally before syncing. Choose a strong passphrase (at least 8 characters).',
  'syncPassphrase': 'Passphrase',
  'syncConfirmPassphrase': 'Confirm Passphrase',
  'syncErrMinChars': 'Minimum 8 characters',
  'syncErrMatch': 'Passphrases do not match',
  'syncCancel': 'Cancel',
  'syncContinue': 'Continue',
  'syncSaveKeyTitle': 'Save Your Recovery Key',
  'syncSaveKeyInfo': 'If you forget your passphrase or lose this device, this 24-word recovery key is the ONLY way to recover your data.',
  'syncKeySaved': 'I Have Saved My Recovery Key',
  'syncFailedSetup': 'Failed to setup sync: {error}',
  'syncNow': 'Sync Now',
  'syncSynced': 'Synced: {pushed} sent, {applied} received, {conflicts} conflicts',
  'syncFailed': 'Sync failed: {error}',
  'syncUnlockTitle': 'Unlock Sync',
  'syncUnlockBody': 'Enter your passphrase or use the 24-word recovery key.',
  'syncUnlock': 'Unlock',
  'syncUseRecoveryKey': 'Use recovery key instead',
  'syncRecoveryTitle': 'Recovery Key',
  'syncRecoveryHint': 'Enter 24 words separated by spaces',
  'syncRecoveryLabel': 'Recovery Phrase',
  'syncErrUnlock': 'Unlock failed: {error}',
  'syncStatus': 'Sync Status',
  'syncNoSync': 'No sync yet. Tap "Sync now" to start.',
  'syncLastSync': 'Last sync: {date}',
  'syncSent': 'Sent',
  'syncReceived': 'Received',
  'syncConflicts': 'Conflicts',
  'syncSkipped': 'Skipped',
  'syncActionsTitle': 'Actions',
  'syncChangeFolder': 'Change Sync Folder',
  'syncFolderLabel': 'Sync folder: {folder}',
  'syncFolderDefault': 'Default (Documents/sync/remote)',
  'syncFolderSet': 'Sync folder set to {path}',
  'syncFolderPickFailed': 'Could not pick folder: {error}',
  'syncChooseFolderTitle': 'Choose sync folder',
  'syncSnapshotsTitle': 'Snapshots',
  'syncCreateSnapshot': 'Create',
  'syncSnapshotsSubtitle': 'Automatic: daily (7 kept), weekly on Monday (4 kept), monthly on 1st (6 kept). Manual snapshots never auto-delete.',
  'syncNoSnapshots': 'No snapshots yet.',
  'syncDevicesTitle': 'Devices',
  'syncDevicesSubtitle': 'Revoke a device to stop it from syncing. Its data stays on that device but will no longer merge.',
  'syncDeviceLastSeen': 'Last seen: {date}',
  'syncRevokeDeviceTitle': 'Revoke "{name}"?',
  'syncRevokeDeviceBody': 'This device will no longer be able to sync. Its local data is not affected.',
  'syncRevoke': 'Revoke',
  'syncSecurityTitle': 'Security',
  'syncChangePassphrase': 'Change Passphrase',
  'syncNewRecoveryKey': 'New Recovery Key',
  'syncSecuritySubtitle': 'Your passphrase unlocks the vault. The 24-word recovery key can restore everything if you forget the passphrase or reinstall the app. Store it securely offline.',
  'syncCurrentPassphrase': 'Current passphrase',
  'syncNewPassphrase': 'New passphrase',
  'syncConfirmNewPassphrase': 'Confirm new passphrase',
  'syncAtLeast8Chars': 'At least 8 chars',
  'syncMustMatch': 'Must match',
  'syncPassphraseChanged': 'Passphrase changed',
  'syncNewRecoveryKeyTitle': 'New Recovery Key — Save This!',
  'syncSavedRecoveryKey': 'I have saved it',
  'syncDangerZoneTitle': 'Danger Zone',
  'syncDangerZoneSubtitle': 'These actions are irreversible. Cloud data deletion removes encrypted blobs from the sync folder. Account deletion also wipes the local vault and can optionally erase all local financial data.',
  'syncDeleteCloudData': 'Delete Cloud Data',
  'syncDeleteAccount': 'Delete Account (DPDP)',
  'syncDeleteCloudDataConfirm': 'This removes ALL encrypted sync data from the sync folder. Your local financial data is NOT affected. Sync will be disabled. You can re-enable it later by setting up a new vault.',
  'syncCloudDataDeleted': 'Cloud data deleted. Sync disabled.',
  'syncDeleteAccountConfirm1': 'This deletes cloud data AND the local sync vault. Optionally, it can also erase ALL local financial data (transactions, accounts, loans, assets, etc.). This is a DPDP Act "right to be forgotten" operation.',
  'syncWipeLocalDataTitle': 'Also wipe local financial data?',
  'syncWipeLocalDataConfirm': 'If you confirm, EVERYTHING on this device will be erased: transactions, accounts, loans, assets, goals, etc. This cannot be undone. Choose "No" to keep local data but remove sync/account only.',
  'syncAccountDeletedAll': 'Account deleted. All data erased.',
  'syncAccountDeletedLocal': 'Account deleted. Local data kept.',
  'syncAreYouSure': 'Are you absolutely sure?',
  'syncTypeDeleteToConfirm': 'Type "DELETE" to confirm.',
  'syncConfirm': 'Confirm',
  'syncDelete': 'DELETE',
  'syncChange': 'Change',
  'syncErrorDetails': 'Error: {error}',
  'syncChipNotSynced': 'Not synced',
  'syncFailedLabel': 'Failed',
  'syncChipSynced': 'Synced',
  'syncChipIdle': 'Idle',
  'syncChipLoading': 'Loading...',
  'syncSnapshotCreated': 'Snapshot created: {file}',
  'syncActionFailed': 'Failed: {error}',
  'syncTransactionsCount': '{count} transactions',
  'syncRestore': 'Restore',
  'syncExportFile': 'Export file',
  'syncDeleteAction': 'Delete',
  'syncRestoredFromSnapshot': 'Restored from snapshot',
  'syncSaveSnapshot': 'Save snapshot',
  'syncSnapshotExported': 'Snapshot exported',
  'syncExportCancelled': 'Export cancelled',
  'syncSnapshotDeleted': 'Snapshot deleted',
  'syncDeleteSnapshotTitle': 'Delete snapshot?',
  'syncDeleteSnapshotBody': 'This cannot be undone.',
  'syncThisDeviceSuffix': ' (this device)',
  'syncDeviceRevoked': 'Device revoked',
  'syncKindDaily': 'Daily',
  'syncKindWeekly': 'Weekly',
  'syncKindMonthly': 'Monthly',
  'syncKindManual': 'Manual',
  'syncPairTitle': 'Pair This Device',
  'syncPairBody': 'Already have Dhan Diary on another phone? Pair this device with the same encrypted backup using your passphrase or 24-word recovery key.',
  'syncPairButton': 'Pair existing device',
  'syncPairFolderLabel': 'Backup folder',
  'syncPairFolderHint': 'Choose the folder that holds your encrypted backup (vault.json)',
  'syncPairFolderPick': 'Choose folder',
  'syncPairFolderPicked': 'Folder: {path}',
  'syncPairUseRecovery': 'Use recovery key instead',
  'syncPairUnlock': 'Pair & Sync',
  'syncPairSuccess': 'Device paired! Pulling your data…',
  'syncPairFailed': 'Pairing failed: {error}',
  'syncPairErrNoVault': 'No encrypted backup found in that folder. Pick the folder that holds your vault.json.',
  'syncPairFolderRequired': 'Choose the backup folder first.',
  'importPickerFailed': 'Could not open the file picker: {error}',
  'importReadFileFailed': 'Could not read that file: {error}',
  'importImportFailed': 'Could not import those transactions: {error}',
  'importComplete': 'Import complete',
  'importSnackImported': 'Imported {count} transactions',
  'importSnackNewCategories': '{count} new categories',
  'importSnackDuplicatesSkipped': '{count} duplicates skipped',
  'importSnackAddedCount': '{count} transactions added',
  'importSnackAddedCategories': '{count} categories created',
  'importRemovedCount': 'Removed {count} imported transactions.',
  'importUndoImport': 'Undo import',
  'importCustomSuffix': ' (custom)',
  'importTapBrowse': 'Tap to browse your phone',
  'importTapDifferentFile': 'Tap to choose a different file',
  'importReading': 'Reading your statement…',
  'importReadyCount': '{count} transactions ready',
  'importNothingToImport': 'Nothing to import',
  'importAlreadyInApp': 'Already in the app',
  'importSkippedCount': '{count} skipped',
  'importSkipDuplicates': 'Skip duplicates',
  'importSkipDuplicatesSubtitle':
      'Ignore rows that match a transaction already here',
  'importOneTransaction': 'Import 1 transaction',
  'importNTransactions': 'Import {count} transactions',
  'csvImportIntro':
      'Bring in transactions from a CSV file. Columns are detected '
      'automatically (including separate debit/credit amounts) or '
      'you can pick a preset. Nothing is uploaded.',
  'csvImportPickerTitle': 'Choose a CSV statement',
  'csvImportReadCsvFailed': 'Could not read that CSV: {error}',
  'csvImportEmptyFile': 'That file is empty.',
  'csvImportChooseBeforeMap': 'Choose a CSV file before mapping its columns.',
  'csvImportPresetLabel': 'CSV format preset',
  'csvImportPresetHelper': 'Pick a preset that matches your CSV export format',
  'csvImportAutoDetect': 'Auto-detect columns',
  'csvImportEditMapping': 'Edit column mapping',
  'csvImportCustomiseColumns': 'Customise columns',
  'csvImportChooseFile': 'Choose a CSV file',
  'csvImportRowsInFile': 'Rows in file',
  'csvImportRowsNeedFix': 'Rows that need fixing',
  'csvImportNewCategories': 'New categories',
  'csvImportUnknownAccountRows': 'Unknown account rows',
  'csvImportFooter':
      'Accounts and categories are matched by name. Unknown '
      'accounts fall back to your first account; unknown '
      'categories are created. Amounts are imported exactly '
      'as written in the file.',
  'pdfImportTitle': 'Import bank statement',
  'pdfImportIntro':
      "The app reads the statement's text layer on this phone. "
      "Nothing is uploaded. Scanned image-only PDFs aren't supported "
      "\u2014 export a CSV from your bank for those.",
  'pdfImportPickerTitle': 'Choose a statement PDF',
  'pdfImportCreateAccount':
      'Create at least one account before importing a statement.',
  'pdfImportPasswordRequired': 'Password required to read this PDF.',
  'pdfImportReadFailed': 'Could not read that statement: {error}',
  'pdfImportPasswordTitle': 'PDF is password-protected',
  'pdfImportPasswordBody':
      'Please enter the PDF password to import this statement.',
  'pdfImportPasswordLabel': 'Password',
  'pdfImportUnlock': 'Unlock',
  'pdfImportStatementAccount': 'Statement account',
  'pdfImportBankLayout': 'Bank layout',
  'pdfImportBankLayoutHelper':
      'Pick a preset that matches your statement format',
  'pdfImportChooseFile': 'Choose a statement PDF',
  'pdfImportRowsInStatement': 'Rows in statement',
  'pdfImportRowsCouldNotRead': 'Rows that could not be read',
  'pdfImportFooter':
      'Amounts, dates and narrations are read from the PDF and '
      'shown above before anything is saved. Unknown '
      'descriptions stay as notes; you can recategorise them '
      'later.',
  'csvMappingTitle': 'Column mapping',
  'csvMappingIntro':
      'Tell the app which column holds each field, then save the '
      'mapping so the next import is one tap.',
  'csvMappingPresetName': 'Preset name',
  'csvMappingPresetNameHint': 'e.g. HDFC savings CSV',
  'csvMappingFirstRowHeader': 'First row is a header',
  'csvMappingFirstRowHeaderSub':
      'Skip the first row when it contains column names',
  'csvMappingTooFewColumns':
      'This file has fewer than four columns, so it cannot be '
      'mapped to Date, Type, Amount and Account.',
  'csvMappingDateColumn': 'Date column',
  'csvMappingTypeColumn': 'Type column',
  'csvMappingAmountColumn': 'Amount column',
  'csvMappingAccountColumn': 'Account column',
  'csvMappingCategoryColumn': 'Category column',
  'csvMappingToAccountColumn': 'To-account column (transfers)',
  'csvMappingNoteColumn': 'Note column',
  'csvMappingMerchantColumn': 'Merchant column',
  'csvMappingDateFormat': 'Date format',
  'csvMappingTypeNote':
      'Type must read Expense, Income or Transfer. Amounts are '
      'positive numbers; the type column decides the direction.',
  'csvMappingSavePreset': 'Save preset',
  'csvMappingDeletePreset': 'Delete preset',
  'csvMappingDeleteTitle': 'Delete preset?',
  'csvMappingDeleteBody': '“{name}” will be removed from this device.',
  'csvMappingNone': 'None',
  'csvMappingColumnN': 'Column {n}',
  'csvMappingSaveFailed': 'Could not save this preset: {error}',
  'csvMappingDeleteFailed': 'Could not delete this preset: {error}',
  'textImportTitle': 'Paste a payment message',
  'textImportSubtitle': 'You choose the message. It is parsed on this phone.',
  'textImportHint':
      'e.g. Rs.500.00 debited from A/c XX1234 to VPA '
      'swiggy@ybl on 12-11-26',
  'textImportPasteTooltip': 'Paste from clipboard',
  'textImportPrivacy':
      'Nothing is uploaded. OTPs, failed payments and marketing '
      'messages are ignored.',
  'textImportClipboardEmpty': 'Your clipboard is empty.',
  'textImportPasteFirst': 'Paste a bank or UPI message first.',
  'textImportNoMatch':
      'No clear debit or credit was found. Check the message and try '
      'again, or add the entry manually.',
  'textImportPaste': 'Paste',
  'textImportFind': 'Find transaction',
  'textImportReviewAdd': 'Review & add',
  'voiceTitle': 'Voice Entry',
  'voiceListening': 'Listening…',
  'voiceSpeakNow': 'Speak now…',
  'voiceFinalResult': 'Final result',
  'voiceKindExpense': 'EXPENSE',
  'voiceKindIncome': 'INCOME',
  'voiceKindTransfer': 'TRANSFER',
  'voiceCategoryLabel': 'Category',
  'voiceToAccountLabel': 'To Account',
  'voiceNoteLabel': 'Note',
  'voiceSpeechUnavailable':
      'Speech recognition not available. Check microphone permission and '
      'install a language pack.',
  'voiceTrySaying': 'Try saying:',
  'voiceTapMicSay': 'Tap the mic and say:',
  'voiceTapToStop': 'Tap to stop',
  'voiceTapToSpeak': 'Tap to speak',
  'voiceEdit': 'Edit',
  'voiceSaveAmount': 'Save {amount}',
  'voiceOpenQuickEntry': 'Open in Quick Entry',
  'voiceNoAccount': 'Add an account first',
  'voiceSecondAccount': 'Add a second account for transfers',
  'voicePickCategory': 'Please select a category first',
  'voiceSaved': 'Saved {kind} {amount}',
  'csvInvalid':
      'This file could not be read as CSV. Export a statement from the '
      'app and try that file.',
  'csvEmpty': 'The CSV file is empty.',
  'csvMissingColumns':
      'This CSV needs Date, Account and an Amount column. Use the app\'s '
      'own CSV export, a preset, or map the columns yourself.',
  'csvNoAccounts':
      'Create at least one account before importing transactions.',
  'pdfEmpty': 'That file is empty.',
  'pdfNotPdf': 'That file is not a PDF.',
  'pdfNoText':
      'No selectable text was found. If this is a scanned PDF, export a CSV '
      'from your bank and import that instead.',
  'pdfFontEncoding':
      'This statement uses a font encoding the app cannot read yet. Export a '
      'CSV from your bank and import that instead.',
  'pdfPassword':
      'This PDF is password-protected. Please provide the password to import it.',
  'pdfReadError': 'Could not read PDF: {error}',
  'pdfNoAccount': 'Choose an account for this statement.',
  'pdfNoRows':
      'No transactions matched the rows in this statement. If the layout is '
      'unusual, export a CSV from your bank and import that instead.',
  'smsAccessNotGranted': 'SMS access was not granted.',
  'smsReadFailed': 'Could not read SMS: {error}',
  'smsReadPermissionDenied':
      'SMS access is not allowed. Grant it to scan payment messages.',
  'smsReadUnsupported': 'SMS capture is not available in this build.',
  'smsReadFailedCode': 'Could not read SMS ({code}).',
  'smsScanWindow': 'Scan window',
  'smsAllCaughtUp': 'All caught up',
  'smsNoNewMessages':
      'No new bank or UPI payment messages in the last {days} days.',
  'smsImportMessageTitle': 'Import a payment message',
  'smsPasteOnlyBody':
      'Copy a bank or UPI message, then paste it here — or share it '
      'from Messages or WhatsApp straight to Dhan Diary. The app reads '
      'only the message you choose, parses it on this phone, and asks '
      'you to confirm before saving.',
  'smsPasteMessage': 'Paste a message',
  'smsNoPermissionRequested': 'No SMS permission is requested in this build.',
  'smsAccessOffDrafts':
      'SMS access is off. These saved drafts are still on this phone.',
  'smsMessagesFoundOne': '{count} payment message found',
  'smsMessagesFoundMany': '{count} payment messages found',
  'smsLastDaysParsed':
      'Last {days} days · parsed & saved on-device · nothing uploaded',
  'smsReadOnlyBullet':
      'Read-only access — messages are never sent or changed.',
  'smsBlockedPermissionHelp':
      'If you blocked the permission earlier, enable SMS for '
      'Dhan Diary in Android Settings → Apps → Permissions.',
  'smsRequesting': 'Requesting…',
  'smsAllowAccess': 'Allow SMS access',
  'smsRevokeAnytime':
      'You can revoke access at any time in Android settings.',
  'smsSpent': 'Spent',
  'smsReceived': 'Received',
  'smsSenderNotVerified':
      'Sender not recognised — please verify this message.',
  'smsSenderTrusted':
      'Sender trusted. Future messages will be verified.',
  'smsTrustSender': 'Trust sender',
  'smsTrustRemoved': 'Sender trust removed.',
  'smsRemoveTrust': 'Remove trust',
  'smsSenderBlocked':
      'Sender blocked. Future messages will be ignored.',
  'smsBlockSender': 'Block sender',
  'smsSenderUnblocked': 'Sender unblocked.',
  'smsUnblockSender': 'Unblock sender',
  'smsDismiss': 'Dismiss',
  'smsAdd': 'Add',
  // Safe-to-spend breakdown sheet
  'breakdownTitle': 'Safe-to-spend breakdown',
  'breakdownExplain': 'This month has {daysLeft} days left ({monthLabel}). Here is how the daily number is calculated:',
  'breakdownIncome': 'Income',
  'breakdownOpeningBalance': 'Opening balance',
  'breakdownSpent': 'Spent so far',
  'breakdownCommitted': 'Committed outflows (EMIs, card dues, reminders)',
  'breakdownSavingsTarget': 'Savings target',
  'breakdownLeftToSpend': 'Left to spend',
  'breakdownPerDay': '{daysLeft} days left → /day',
  'belowZeroWarning': 'Below zero — you are spending more than you have left.',
  'belowZeroAction': 'Review budgets, cut discretionary spend, or add income.',
  // Manage categories & accounts
  'manageEntitiesTitle': 'Categories & accounts',
  'manageEntitiesSubtitle': 'Add, edit, or archive categories and accounts',
  'manageCategoriesTab': 'Categories',
  'manageAccountsTab': 'Accounts',
  'newCategoryTitle': 'New category',
  'editCategoryTitle': 'Edit category',
  'newAccountTitle': 'New account',
  'editAccountTitle': 'Edit account',
  'categoryKindLabel': 'Kind',
  'categoryKindExpense': 'Expense',
  'categoryKindIncome': 'Income',
  'accountTypeLabel': 'Account type',
  'entityNameLabel': 'Name',
  'entityNameRequired': 'Give it a name',
  'entityEmojiLabel': 'Icon',
  'entityColorLabel': 'Colour',
  'entitySaveAction': 'Save',
  'entityCreateAction': 'Create',
  'categoryCreated': 'Category added',
  'categoryUpdated': 'Category updated',
  'accountCreated': 'Account added',
  'accountUpdated': 'Account updated',
  'archiveAction': 'Archive',
  'unarchiveAction': 'Restore',
  'archivedBadge': 'Archived',
  'categoryArchived': 'Category archived',
  'accountArchived': 'Account archived',
  'entityRestored': 'Restored',
  'manageCategoriesEmpty':
      'No categories yet. Add one to organise your spending.',
  'manageAccountsEmpty': 'No accounts yet. Add where your money lives.',
  'accountTypeCash': 'Cash',
  'accountTypeBank': 'Bank',
  'accountTypeUpi': 'UPI',
  'accountTypeWallet': 'Wallet',
  'accountTypeCard': 'Credit card',
  'accountTypeOther': 'Other',
};

const _hindi = <String, String>{
  'quickAddTooltip': 'तुरंत जोड़ें (3 टैप, देर तक दबाएँ आवाज़ के लिए)',
  'navHome': 'होम',
  'navTransactions': 'लेनदेन',
  'navBudgets': 'बजट',
  'navLoans': 'लोन',
  'navAssets': 'एसेट्स',
  'navReports': 'रिपोर्ट्स',
  'navCards': 'कार्ड',
  'transactionsTitle': 'लेन-देन',
  'goalNew': 'नया लक्ष्य',
  'goalCreateCustom': 'एक लक्ष्य बनाएं',
  'goalReview': 'समीक्षा',
  'navGoals': 'लक्ष्य',
  'goalSetFirst': 'अपना पहला लक्ष्य बनाएँ',
  'goalSetFirstMsg': 'एक लक्ष्य एक इच्छा को एक मासिक संख्या में बदल देता है। हम गणना करते हैं कि कितना अलग करें और कितना समय लगेगा।',
  'goalStartTemplate': 'टेम्पलेट से शुरू करें',
  'goalCreate': 'लक्ष्य बनाएं',
  'goalNice': 'बहुत बढ़िया!',
  'goalWhatSaving': 'आप किस लिए बचत कर रहे हैं?',
  'goalByWhen': 'कब तक और किन दर पर?',
  'next': 'आगे',
  'addMoney': 'जोड़ें',
  'loadMore': 'और लोड करें',
  'monthly': 'मासिक',
  'yearly': 'वार्षिक',
  'allYears': 'सभी वर्ष',
  'clearFilters': 'फिल्टर साफ़ करें',
  'pdf': 'PDF',
  'csv': 'CSV',
  'range': 'श्रेणी',
  'exportMonth': 'महीना',
  'exportYear': 'वर्ष',
  'exportEverything': 'सब कुछ',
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
  'safeToSpend': 'खर्च करने के लिए सुरक्षित',
  'welcomeBack': 'वापस स्वागत है',
  'seeAll': 'सब देखें',
  'savings': 'बचत',
  'budgetLeft': 'बजट शेष',
  'perDay': '/दिन',
  'daysLeft': '{days, plural, one{{days} दिन शेष} other{{days} दिन शेष}}',
  'addExpense': 'खर्च जोड़ें',
  'addIncome': 'आय जोड़ें',
  'scanSms': 'SMS स्कैन करें',
  'importSms': 'SMS इम्पोर्ट करें',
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
  'saveFailed': 'डेटा सेव नहीं हो सका',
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
  'taxPackTitle': 'टैक्स पैक एक्सपोर्ट',
  'taxPackExport': 'टैक्स पैक एक्सपोर्ट',
  'taxPackDeductionsSection': 'टैक्स पैक कटौतियाँ',
  'taxPackSection80c': 'धारा 80C',
  'taxPackSection80d': 'धारा 80D',
  'taxPackSection24b': 'धारा 24(b)',
  'taxPackTotalDeductions': 'कुल कटौतियाँ',
  'taxPackExportSuccess': 'टैक्स पैक सफलतापूर्वक एक्सपोर्ट हुआ',
  'taxPackError': 'टैक्स पैक एक्सपोर्ट त्रुटि',
  // Gold Tracker
  'goldTracker': 'गोल्ड ट्रैकर',
  'goldSummaryTitle': 'सोने का सारांश',
  'goldPurity': 'शुद्धता',
  'goldRate': '24K दर',
  'goldUpdated': '{date} को अपडेट किया गया',
  'goldReturn': 'रिटर्न',
  'goldHoldings': 'सोने की होल्डिंग्स',
  'noGoldHoldingsTitle': 'अभी तक कोई सोने की होल्डिंग नहीं है',
  'noGoldHoldingsMessage':
      'अपने सोने के गहने, सिक्के और बार ट्रैक करें। मूल्य आपके द्वारा सेट की गई 24K दर से गणना किया जाता है — ऐप पूरी तरह से ऑफलाइन काम करता है।',
  'goldPricePerGramLabel': 'प्रति ग्राम मूल्य (24K)',
  'goldRateStaleManual': 'जब तक आप दर सेट नहीं करते तब तक ₹6,500/ग्राम का उपयोग कर रहे हैं।',
  'goldRateStaleHours': 'आपकी सेव की गई दर {hours} घंटे से अधिक पुरानी है।',
  'rateStaleHours': '{hours} घंटे पुराना',
  'rateFreshHours': '{hours} घंटे पुराना',
  'rateNeverSet': 'कभी सेट नहीं किया गया',
  'setTodaysRate': 'आज की दर सेट करें',
  'enterRateGreaterThanZero': 'शून्य से अधिक दर दर्ज करें',
  'goldRateUpdated': 'सोने की दर अपडेट हो गई',
  'cannotFetchLiveBullionRates': 'जब तक आप दर सेट नहीं करते, तब तक लाइव बुलियन दरें प्राप्त नहीं कर सकते — जब तक आप इसे बदलते नहीं हैं, तब तक यह मान सभी सोने के मूल्यांकन को संचालित करता है।',
  'portfolioValue': 'पोर्टफोलियो मूल्य',
  'totalInvested': 'कुल निवेश',
  'gainLoss': 'लाभ / हानि',
  'returnLabel': 'रिटर्न',
  'xirr': 'XIRR',
  'pnl': 'लाभ और हानि',
  'soldHoldings': 'बिकी हुई होल्डिंग्स',
  'itemsCount': '{count} {items}',
  'soldFor': 'इतने में बिका',
  'salePricePerGramLabel': 'बिक्री मूल्य प्रति ग्राम (₹)',
  'holdingDeleted': 'होल्डिंग हटा दी गई',
  // Gold Editor
  'editGoldHolding': 'गोल्ड होल्डिंग संपादित करें',
  'addGoldHolding': 'गोल्ड होल्डिंग जोड़ें',
  'weightGrams': 'वजन (ग्राम)',
  'weightHint': 'जैसे, 10.5',
  'enterValidWeight': 'वैध वजन दर्ज करें',
  'purchasePricePerGram': 'खरीद मूल्य प्रति ग्राम (₹)',
  'purchasePriceHint': 'वह दर जो आपने प्रति ग्राम भुगतान की',
  'enterValidPrice': 'वैध मूल्य दर्ज करें',
  'makingChargesLabel': 'मेकिंग / वेस्टेज शुल्क (₹)',
  'makingChargesHint': 'कुल भुगतान किया गया शुल्क (प्रति ग्राम नहीं)',
  'vendorJeweller': 'विक्रेता / जौहरी',
  'vendorHint': 'जैसे, तनिष्क, एमएमटीसी-पीएएमपी',
  'notesHintGold': 'जैसे, शादी का हार, 5 ग्राम का सिक्का',
  'preview': 'पूर्वावलोकन',
  'goldValueCalc': 'सोने का मूल्य ({grams} ग्राम × ₹{price})',
  'makingCharges': 'मेकिंग चार्ज',
  'purityAdjustedRate': 'शुद्धता-समायोजित दर: 24K दर का {percent}%',
  'holdingUpdated': 'होल्डिंग अपडेट हो गई',
  'holdingAdded': 'होल्डिंग जुड़ गई',
  // Wealth Hub
  'totalAssets': 'कुल संपत्ति',
  'overviewTab': 'अवलोकन',
  'netWorthTab': 'नेट वर्थ',
  'howTotalAssetsCalculated': 'कुल संपत्ति की गणना कैसे की जाती है',
  'navWealth': 'धन',
  'wealthTitle': 'धन',
  'totalAssetsFormula':
      'कुल संपत्ति = नकद और बैंक शेष + सोना (ग्राम × दर × शुद्धता) + "नेट वर्थ में शामिल करें" के रूप में चिह्नित प्रत्येक होल्डिंग।\n\nXIRR वार्षिक दर r के लिए नीचे दिए गए दिनांकित कैश-फ्लो समीकरण को हल करता है:\nΣ CFₜ / (1 + r)^(daysₜ/365) = 0',
  'goldPurityNote':
      'सोने की शुद्धता 22K = 91.6%, 18K = 75%, 24K = 99.9% के रूप में लागू की जाती है।',
  'holdingsCounted': 'गिने गए होल्डिंग्स',
  'addAsset': 'संपत्ति जोड़ें',
  'addHolding': 'होल्डिंग जोड़ें',
  'holdingsTab': 'होल्डिंग्स',
  'goalsTab': 'लक्ष्य',
  'goalAchievedTitle': 'लक्ष्य हासिल हुआ!',
  'setGoldRate': 'सोने की दर सेट करें',
  'couldNotLoadHoldings': 'होल्डिंग्स लोड नहीं हो सकीं',
  'error': 'त्रुटि',
  'add': 'जोड़ें',
  'allocation': 'एलोकेशन',
  'groups': 'समूह',
  'topMovers': 'टॉप मूवर्स',
  'notUpdated': 'अपडेट नहीं किया गया',
  'wealthHubEmptyTitle': 'आपका धन, एक ही स्थान पर',
  'wealthHubEmptyMessage':
      'फिक्स्ड डिपॉजिट, स्टॉक, म्यूचुअल फंड, पीपीएफ, संपत्ति — जो कुछ भी आपके पास है उसे जोड़ें। नेट वर्थ अपने आप अपडेट हो जाती है।',
  'holdingsCount': '{count} होल्डिंग्स',
  'assetGroupGoldSilver': 'सोना और चांदी',
  'assetGroupDeposits': 'डिपॉजिट',
  'assetGroupMarket': 'मार्केट',
  'assetGroupSmallSavings': 'लघु बचत',
  'assetGroupOther': 'अन्य',
  'assetGroupCashBank': 'नकद और बैंक',
  'editHolding': 'होल्डिंग संपादित करें',
  'markAsSold': 'बेचा गया के रूप में चिह्नित करें',
  'deleteHolding': 'होल्डिंग हटाएँ',
  'confirmDeleteHolding': 'होल्डिंग हटाएँ?',
  'confirmDeleteHoldingBody': 'यह होल्डिंग को स्थायी रूप से हटा देगा।',
  'confirmMarkSold': 'बेचा गया के रूप में चिह्नित करें?',
  'confirmMarkSoldBody': 'यह एसेट को बेचे गए इतिहास में ले जाएगा।',
  // Asset Editor
  'assetName': 'नाम',
  'assetNameHint': 'उदाहरण: {type} SBI में',
  'invested': 'निवेशित',
  'currentValue': 'वर्तमान मूल्य',
  'startDate': 'शुरुआत',
  'maturityDate': 'मैच्योरिटी',
  'returnPct': 'रिटर्न % वार्षिक',
  'tenureMonths': 'अवधि (महीने)',
  'monthlyInstallment': 'मासिक किस्त',
  'units': 'यूनिट्स / मात्रा (वैकल्पिक)',
  'notes': 'नोट्स (वैकल्पिक)',
  'notesHint': 'बैंक, फोलियो, लॉकर, जो भी उपयोगी हो',
  'includeInNetWorth': 'नेट वर्थ में शामिल करें',
  'maturityReminder': 'मैच्योरिटी / नवीनीकरण पर याद दिलाएँ',
  'liveCalculation': 'लाइव गणना',
  'useCalculated': 'गणना किया गया उपयोग करें {amount}',
  // Asset Detail
  'assetDetailTitle': 'एसेट',
  'valueGain': 'मूल्य / लाभ',
  'infoRows': 'जानकारी',
  // Net Worth
  'netWorthTitle': 'नेट वर्थ',
  'netWorthChange': 'पिछले महीने की तुलना में परिवर्तन',
  'netWorthPreset': 'प्रीसेट',
  'netWorthLiquid': 'लिक्विड',
  'netWorthTotal': 'कुल',
  'netWorthCustom': 'कस्टम',
  'netWorthCustomise': 'कस्टमाइज़ करें',
  'netWorthDebtToAsset': 'डेट-टू-एसेट अनुपात',
  'netWorthLiquidRatio': 'लिक्विड अनुपात',
  'netWorthBreakdown': 'ब्रेकडाउन',
  'netWorthTrend': 'ट्रेंड',
  'netWorthTimeframe1M': '1M',
  'netWorthTimeframe6M': '6M',
  'netWorthTimeframe1Y': '1Y',
  'netWorthTimeframeAll': 'सभी',
  // Goals
  'goalsTitle': 'लक्ष्य',
  'newGoal': 'नया लक्ष्य',
  'createCustomGoal': 'कस्टम लक्ष्य बनाएँ',
  'goalTemplates': 'टेम्प्लेट्स',
  'goalName': 'आप किसके लिए बचत कर रहे हैं?',
  'goalTargetAmount': 'लक्ष्य राशि',
  'goalDeadline': 'कब तक, और किस रिटर्न पर?',
  'goalReturn': 'अपेक्षित रिटर्न % वार्षिक',
  'goalInflation': 'मुद्रास्फीति % वार्षिक',
  'goalMonthly': 'मासिक योगदान',
  'goalProgress': 'प्रगति',
  'goalStatusOnTrack': 'ट्रैक पर',
  'goalStatusSlightlyBehind': 'थोड़ा पीछे',
  'goalStatusBehind': 'पीछे',
  'goalStatusAchieved': 'प्राप्त',
  'goalMonthlyNeeded': 'मासिक आवश्यक',
  'goalEta': 'अनुमानित समय',
  'goalAddMoney': 'पैसे जोड़ें',
  'goalWithdraw': 'निकालें',
  'goalPause': 'रोकें',
  'goalAchieve': 'प्राप्त करें',
  'goalHistory': 'इतिहास',
  'goalMilestone25': '25% मील का पत्थर पहुँचा!',
  'goalMilestone50': '50% मील का पत्थर पहुँचा!',
  'goalMilestone75': '75% मील का पत्थर पहुँचा!',
  'goalMilestone100': 'लक्ष्य प्राप्त! 🎉',
  'goalStreakDays': '{days} दिन की स्ट्रीक',
  'goalStreakToday': 'आज योगदान दिया',
  'goalBestStreak': 'सर्वश्रेष्ठ {days} दिन',
  // Profile
  'profileTitle': 'प्रोफाइल',
  'unsavedChanges': 'अनसेव्ड बदलाव',
  'unsavedChangesBody':
      'आपके पास अनसेव्ड बदलाव हैं। क्या आप वाकई छोड़ना चाहते हैं?',
  'stay': 'रहें',
  'leaveAnyway': 'वैसे भी छोड़ें',
  'saveChanges': 'बदलाव सहेजें',
  'chooseFromGallery': 'गैलरी से चुनें',
  'takePhoto': 'फोटो लें',
  'removePhoto': 'फोटो हटाएँ',
  'clearEmoji': 'इमोजी हटाएँ',
  'pickEmoji': 'इमोजी चुनें',
  'pickColor': 'रंग चुनें',
  'nickname': 'उपनाम',
  'tagline': 'टैगलाइन',
  'dateOfBirth': 'जन्म तिथि',
  'occupation': 'व्यवसाय',
  'city': 'शहर',
  'phone': 'फोन',
  'email': 'ईमेल',
  'riskProfile': 'जोखिम प्रोफाइल',
  'riskConservative': 'संरक्षक',
  'riskBalanced': 'संतुलित',
  'riskAggressive': 'आक्रामक',
  'emergencyFundMonths': 'आपातकालीन निधि (महीने)',
  'savingsTargetPct': 'बचत लक्ष्य (आय का %)',
  'dependents': 'आश्रित',
  'businessMode': 'व्यवसाय मोड',
  'currency': 'मुद्रा',
  'incomeDay': 'आय दिवस',
  'moneyProfile': 'मनी प्रोफाइल',
  'insights': 'इनसाइट्स',
  'healthScore': 'हेल्थ स्कोर',
  'streaksBadges': 'स्ट्रीक्स और बैज',
  'currentStreak': '{days} दिन लॉगिन स्ट्रीक',
  'longestStreak': '{days} दिन सबसे लंबी स्ट्रीक',
  'totalActiveDays': '{days} कुल सक्रिय दिन',
  'preferences': 'प्राथमिकताएँ',
  'language': 'भाषा',
  'theme': 'थीम',
  'accentColor': 'एक्सेंट रंग',
  'appLock': 'ऐप लॉक',
  'privacyMode': 'गोपनीयता मोड',
  'notifications': 'सूचनाएँ',
  'backup': 'बैकअप',
  'dataActions': 'डेटा एक्शन्स',
  'exportData': 'डेटा एक्सपोर्ट करें',
  'exportCsv': 'CSV एक्सपोर्ट करें',
  'exportPdf': 'PDF एक्सपोर्ट करें',

  'importData': 'डेटा इम्पोर्ट करें',
  'importCsv': 'CSV से इम्पोर्ट करें',
  'importPdf': 'बैंक स्टेटमेंट इम्पोर्ट करें (PDF)',
  'backupNow': 'अभी बैकअप करें',
  'backupLocal': 'लोकल फाइल पर बैकअप करें',
  'deleteAllData': 'सभी डेटा हटाएँ',
  'deleteAllDataConfirm': 'सभी डेटा हटाएँ?',
  'deleteAllDataBody':
      'इस डिवाइस पर सब कुछ स्थायी रूप से मिटा दें। इसे पूर्ववत नहीं किया जा सकता।',
  'deleteEverything': 'सब कुछ हटाएँ',
  // Transactions filter bar
  'all': 'सभी',
  'entry': 'एंट्री',
  'entries': 'एंट्रियाँ',
  'accounts': 'खाते',
  'allAccounts': 'सभी खाते',
  'txFilters': 'एंट्रियाँ फ़िल्टर करें',
  // Replaced: 'clearFilters': 'फ़िल्टर हटाएँ',
  'customRangeHint': 'शुरू और अंत की तारीख चुनें',
  'noEntriesFor': 'कोई एंट्री नहीं:',
  'showAllTime': 'सारा समय दिखाएँ',
  'entriesInAllTime': 'एंट्रियाँ कुल इतिहास में',
  'latestEntry': 'नवीनतम',
  'nothingHereYet': 'अभी यहाँ कुछ नहीं है',
  'nothingHereYetMessage': 'आपकी हर एंट्री इस सूची में दिखेगी — सबसे नई पहले।',
  'periodToday': 'आज',
  'periodYesterday': 'कल',
  'periodThisWeek': 'इस हफ़्ते',
  'periodLastWeek': 'पिछले हफ़्ते',
  'periodLast7Days': 'पिछले 7 दिन',
  'periodLast30Days': 'पिछले 30 दिन',
  'periodThisMonth': 'इस महीने',
  'periodLastMonth': 'पिछले महीने',
  'periodThisQuarter': 'इस तिमाही',
  'periodCurrentFy': 'मौजूदा वित्त वर्ष (अप्रैल–मार्च)',
  'periodLastFy': 'पिछला वित्त वर्ष',
  'periodThisYear': 'इस साल',
  'periodAllTime': 'सारा समय',
  'periodCustom': 'कस्टम अवधि',
  'undo': 'पूर्ववत करें',
  'loanDeleteTooltip': 'ऋण हटाएँ',
  'loanDeleteTitle': '{name} हटाएँ?',
  'loanDeleteIntro': 'यह हटाया जाएगा:',
  'loanDeleteItemSchedule': 'ऋण और उसकी परिशोधन अनुसूची',
  'loanDeleteItemScheduleIncomplete': 'ऋण और उसकी टूटी (खाली) अनुसूची',
  'loanDeleteItemReminders': '{count} रिमाइंडर - तय किए गए अलार्म रद्द',
  'loanDeleteItemAttachments':
      '{count} एन्क्रिप्टेड दस्तावेज़ प्रति - फ़ाइलें इस डिवाइस से हटाई जाएँगी',
  'loanDeleteItemCharges': '{count} प्रीपेमेंट / शुल्क रिकॉर्ड',
  'loanDeleteKeepEmi': 'Transactions में दर्ज EMI खर्च रखें',
  'loanDeleteKeepEmiHint': 'अनुशंसित - आपका खर्च इतिहास सही रहता है',
  'loanDeleteRemoveEmi': 'उन्हें भी हटाएँ',
  'loanDeleteRemoveEmiHint': '{count} जुड़े लेन-देन हटा दिए जाएँगे',
  'loanDeleteConfirm': 'ऋण हटाएँ',
  'loanDeleteFailed': 'ऋण नहीं हटाया जा सका',
  'markPaid': 'चुकाया गया',
  'loanDeleteCopyDiagnostics': 'डायग्नोस्टिक्स कॉपी करें',
  'loanDeleteErrorCopied': 'डायग्नोस्टिक्स कॉपी हो गए',
  'loanAlreadyDeleted': 'यह ऋण पहले ही हटाया जा चुका है',
  'loanDeleted': '{name} हटाया गया',
  'loanRestored': '{name} वापस आ गया',
  'loanRestoreFailed': 'ऋण वापस नहीं लाया जा सका',
  'loanScheduleIncomplete': 'अनुसूची अधूरी है',
  'loanAllEmisPaid': 'सभी EMI चुकाए गए',
  'loanOverdue': 'अतिदेय',
  'loanDueToday': 'आज देय',
  'loanNextEmi': 'अगली EMI',
  'loanIncompleteFix': 'यह ऋण अधूरा है - ठीक करें',
  'loanIncompleteHint':
      'इसकी EMI अनुसूची गायब या अधूरी है। दोबारा बनाने के लिए विवरण ठीक करें।',
  'loanIncompleteEmiWarning':
      '{count} ऋण की अनुसूची नहीं है - मासिक भुगतान में उनकी सहेजी EMI जोड़ी गई है',
  'loanPayoffToday': 'आज का पूर्ण भुगतान',
  'loanAccruedInterest': 'उपार्जित ब्याज',
  'loanForeclosureCharges': 'फोरक्लोज़र शुल्क (GST सहित)',
  'loanMoreOptions': 'अधिक विकल्प',
  'editLoan': 'ऋण संपादित करें',
  'howCalculated': 'यह कैसे गणना किया गया है',
  'addToReminder': 'रिमाइंडर में जोड़ें',
  'calculate': 'गणना करें',
  'irrAnnualised': 'वार्षिकीकृत IRR',
  'nominalAprX12': '×12 नाममात्र APR',
  'equivalentReducingRate': 'समकक्ष घटते दर',
  'costSummary': 'लागत सारांश',
  'principal': 'मुख्य राशि',
  'totalEmiPayments': 'कुल EMI भुगतान',
  'totalInterest': 'कुल ब्याज',
  'totalCostOfCredit': 'कुल ऋण लागत',
  'aprInclCharges': 'शुल्क युक्त APR',
  'amortizationSchedule': 'परिशोधन अनुसूची',
  'prepaymentHistory': 'प्रीपेमेंट इतिहास',
  'outstanding': 'बकाया',
  'paidCount': '{paid}/{total} चुकाया',
  'scanSanctionLetter': 'मंजूरी पत्र स्कैन करें',
  'scanSanctionLetterHint': 'इस फोन पर फॉर्म भर देता है - आप फिर भी सब जांच सकते हैं',
  'lenderName': 'ऋणदाता / नाम',
  'lenderNameHint': 'जैसे HDFC पर्सनल लोन',
  'loanType': 'प्रकार',
  'loanTypeHome': '🏠 होम लोन',
  'loanTypePersonal': '💼 पर्सनल लोन',
  'loanTypeVehicle': '🚗 वाहन लोन',
  'loanTypeEducation': '🎓 एजुकेशन लोन',
  'loanTypeGold': '🪙 गोल्ड लोन',
  'loanTypeFriend': '🤝 दोस्त / परिवार',
  'loanTypeOther': '📄 अन्य',
  'loanAmount': 'ऋण राशि',
  'originalPrincipal': 'मूल मूलधन',
  'interestRate': 'ब्याज दर',
  'interestRateSuffix': '% वार्षिक',
  'tenure': 'अवधि',
  'tenureSuffix': 'महीने',
  'rateKindReducing': 'घटता हुआ',
  'rateKindFlat': 'फ्लैट',
  'emiDueDay': 'EMI देय तारीख (पहला: {month})',
  'payFromAccount': 'भुगतान खाता (वैकल्पिक)',
  'payFromAccountHelper': 'चुकाए गए EMI यहाँ खर्च बनते हैं',
  'noAccount': 'कोई खाता नहीं (अनौपचारिक ट्रैक)',
  'monthlyEmi': 'मासिक EMI',
  'totalInterestLabel': 'कुल ब्याज {amount}',
  'effectiveRateLabel': '≈{rate}%\nप्रभावी',
  'reducingBalance': 'घटता\nशेष',
  'chargesAndFees': 'शुल्क और फीस',
  'processingFee': 'प्रोसेसिंग फीस + बीमा (अग्रिम)',
  'processingFeeHelper': 'वितरण पर भुगतान (EMI में नहीं)',
  'gstOnCharges': 'शुल्क पर GST',
  'gstOnChargesHelper': 'जैसे प्रोसेसिंग फीस का 18%',
  'foreclosureCharge': 'फोरक्लोज़र / प्रीपेमेंट शुल्क',
  'foreclosureChargeHelper': 'प्रीपेड राशि पर शुल्क (यदि न्यूनतम से कम)',
  'minPrepayment': 'न्यूनतम प्रीपेमेंट राशि',
  'minPrepaymentHelper': 'यदि प्रीपेमेंट ≥ यह राशि तो कोई शुल्क नहीं',
  'saveLoan': 'ऋण सहेजें',
  'addLoan': 'ऋण जोड़ें',
  'netDisbursed': 'नेट वितरित',
  'upfrontCharges': 'अग्रिम शुल्क (GST सहित)',
  'tipsTitle': 'पैसे की सीख',
  'tipsNext': 'अगली सीख',
  'tipsBookmarkAdd': 'पसंदीदा में सहेजें',
  'tipsBookmarkRemove': 'पसंदीदा से हटाएँ',
  'tipsShare': 'सीख तस्वीर में साझा करें',
  'tipsCardHint': 'अगली सीख के लिए दो बार टैप करें',
  'tipsForYou': 'अभी आपके लिए',
  'tipsSettingsTooltip': 'सीख सेटिंग',
  'tipsSettingsTitle': 'पैसे की सीखें',
  'tipsSettingsSubtitle': 'होम पर बदलती पैसे की सीख',
  'tipsEnabled': 'होम पर सीख दिखाएँ',
  'tipsLanguage': 'सीख की भाषा',
  'tipsLangAuto': 'ऐप की भाषा',
  'tipsLangEnglish': 'English',
  'tipsLangHindi': 'हिन्दी',
  'tipsLangOdia': 'ଓଡ଼ିଆ',
  'tipsCategories': 'श्रेणियाँ',
  'tipsCategoriesHint':
      'चुनें कि किस तरह की सीखें आ सकती हैं। कम से कम एक चालू रहेगी।',
  'tipsShareFooter': 'Dhan Diary · निजी पैसे की डायरी',
  'tipsShareSubject': 'Dhan Diary से पैसे की सीख',
  'tipsDisabledNote': 'सीखें बंद हैं। Settings → Money tips में चालू करें।',
  'tipsShareFailed': 'यह सीख साझा नहीं हो सकी',
  'savingsRateTitle': 'बचत दर',
  'savingsRateKept': 'आपने अपनी आय का {pct}% बचाया',
  'savingsRateKeptSub': '{income} आय में से {saved} बचाया',
  'savingsRateOver': 'खर्च आय से {pct}% अधिक रहा',
  'savingsRateOverSub': 'आय {income} · खर्च {spent}',
  'roundupTitle': 'राउंड-अप बचत',
  'roundupExplainer':
      'इस महीने हर खर्च को अगले स्टेप तक पूरा करें और बचा हुआ पैसा अलग रखें।',
  'roundupThisMonth': 'इस महीने',
  'roundupFromExpenses': '{count} खर्चों के राउंड-अप से',
  'roundupEmpty': 'अभी कोई बचत नहीं। खर्च जोड़ें और आपका राउंड-अप यहाँ दिखेगा।',
  'roundupCreateGoal': 'इसे लक्ष्य बनाएँ',
  'roundupGoalName': 'राउंड-अप बचत',
  'roundupStepSemantic': 'अगले {amount} तक राउंड करें',
  'roundupReminderTitle': 'साप्ताहिक राउंड-अप रिमाइंडर',
  'roundupReminderSubtitle':
      'हर सोमवार सुबह इस हफ़्ते की बची हुई रकम अलग रखने का रिमाइंडर पाएँ।',
  'roundupReminderDenied':
      'साप्ताहिक राउंड-अप रिमाइंडर पाने के लिए सूचनाएँ चालू करें।',
  'roundupReminderNotificationTitle': 'राउंड-अप बचत',
  'roundupReminderNotificationBody': 'इस हफ़्ते {amount} अलग रखें',
  'roundupReminderChannelName': 'राउंड-अप रिमाइंडर',
  'roundupReminderChannelDesc':
      'बचा हुआ पैसा अलग रखने का वैकल्पिक साप्ताहिक रिमाइंडर',
  'shareSummaryTooltip': 'मासिक सारांश शेयर करें',
  'shareSummarySubject': '{month} पैसों का सारांश',
  'shareSummaryHeader': 'Dhan Diary · {month}',
  'shareSummarySpent': 'खर्च: {amount}',
  'shareSummaryIncome': 'आय: {amount}',
  'shareSummarySaved': 'बचत: {amount} (आय का {pct}%)',
  'shareSummaryOverspent': 'आय से {amount} अधिक खर्च',
  'shareSummaryTopCategory': 'सबसे बड़ी श्रेणी: {name} {amount}',
  'shareSummaryTopMerchant': 'सबसे बड़ा व्यापारी: {name} {amount}',
  'shareSummaryTxCount': '{count} प्रविष्टियाँ',
  'shareSummaryDayCount': '{count} सक्रिय दिन',
  'shareSummaryFooter': 'Dhan Diary से शेयर किया गया',
  'shareSummaryEmpty': 'इस महीने के लिए अभी शेयर करने को कुछ नहीं',
  'shareSummaryFailed': 'शेयर शीट नहीं खुल सकी',
  // Guided first-run onboarding (roadmap B4 / v2.2.0)
  'onbStepOf': 'चरण {current} / {total}',
  'onbLanguage': 'भाषा',
  'onbNamaste': 'नमस्ते 👋',
  'onbWelcome':
      'आपकी निजी पैसों की डायरी में स्वागत है। सारा डेटा इसी फ़ोन में रहता है।',
  'onbYourName': 'आपका नाम',
  'onbNameHint': 'आपका नाम',
  'onbNameRequired': 'कृपया अपना नाम बताएँ',
  'onbCurrency': 'मुद्रा',
  'onbCurrencyInr': '₹  INR (रुपया)',
  'onbContinue': 'आगे बढ़ें',
  'onbBack': 'पीछे',
  'onbStartTracking': 'ट्रैकिंग शुरू करें',
  'onbRhythmTitle': 'आपकी पैसों की लय 📅',
  'onbRhythmSubtitle':
      'हम आपका महीना वेतन के दिन से वेतन के दिन तक गिनते हैं, 1 तारीख से नहीं।',
  'onbMonthlyIncomeOptional': 'मासिक आय (वैकल्पिक)',
  'onbIncomeHint': 'जैसे 45,000',
  'onbIncomeInvalid': 'सही आय राशि दर्ज करें',
  'onbMonthStartsOn': 'महीना शुरू होता है',
  'onbDay': 'दिन',
  'onbDayValue': 'दिन {day}',
  'onbFirstDay': '1 तारीख',
  'onbPlanTitle': 'एक छोटी योजना 💰',
  'onbPlanSubtitle':
      'अभी मासिक बजट तय करें या छोड़ दें। लिफ़ाफ़े बाद में जोड़ सकते हैं।',
  'onbFirstBudgetLabel': 'मासिक बजट (वैकल्पिक)',
  'onbBudgetHint': 'जैसे 30,000',
  'onbBudgetInvalid': 'सही बजट राशि दर्ज करें',
  'onbDemoTitle': 'नमूना डेटा जोड़ें',
  'onbDemoSubtitle':
      'वास्तविक जैसे नमूना लेन-देन से चार्ट और रिपोर्ट देखें। नमूना डेटा पर निशान रहता है और आपके अपने डेटा को छुए बिना कभी भी हटाया जा सकता है।',
  'onbStyleTitle': 'इसे अपना बनाएँ 🎨',
  'onbStyleSubtitle':
      'एक रंग चुनें — यह तुरंत लागू होगा। बाकी सब कुछ बाद में सेटिंग्स से बदल सकते हैं।',
  'onbTheme': 'थीम',
  'onbThemeSystem': 'सिस्टम',
  'onbThemeLight': 'हल्का',
  'onbThemeDark': 'गहरा',
  'onbAmoledTitle': 'AMOLED काला',
  'onbAmoledSubtitle': 'डार्क मोड में पूरा काला — बैटरी बचाता है',
  'onbPrivacyTitle': 'प्राइवेसी मोड',
  'onbPrivacySubtitle': 'देखने के लिए टैप करने तक राशि छिपाएँ',
  'onbAccentLabel': 'रंग {n}',
  'onbFinishFailed': 'सेटअप पूरा नहीं हो सका। कृपया फिर कोशिश करें।',
  // Spending forecast on the Home hero (roadmap B1 / v2.2.0)
  'forecastAtPace': 'इस रफ़्तार से महीने के आख़िर तक ख़र्च ≈ {amount}',
  'forecastBasis': 'अब तक के {days} दिनों से अनुमान',
  'forecastSemantic':
      'ख़र्च का अनुमान: इस रफ़्तार से महीने के आख़िर तक ख़र्च लगभग {amount}, अब तक के {days} दिनों के आधार पर।',
  'forecastSheetTitle': 'ख़र्च का अनुमान (अंदाज़ा)',
  'forecastSheetExplain':
      'अब तक का ख़र्च ÷ बीते दिन × महीने के कुल दिन। यह मान लेता है कि यही रफ़्तार जारी रहेगी; यह केवल एक अंदाज़ा है।',
  'forecastSheetRow': '{elapsed} में से {total} दिनों के आधार पर',
  // "What changed this month" recap (roadmap B2 / v2.2.0)
  'recapTitle': 'इस महीने क्या बदला',
  'recapBasis': 'पहले {days} दिन, पिछले महीने के इन्हीं दिनों की तुलना में',
  'recapMore': '{amount} ज़्यादा',
  'recapLess': '{amount} कम',
  'recapUncategorised': 'बिना श्रेणी',
  'recapSemanticRow': '{name}: पिछले महीने के इन्हीं दिनों से {change}',
  // Bill calendar (roadmap B3 / v2.2.0)
  'billCalendarTitle': 'बिल कैलेंडर',
  'billCalendarIntro':
      'इस महीने की EMI, बकाया कार्ड बिल और सक्रिय रिमाइंडर। केवल देखने के लिए।',
  'billCalendarPrevMonth': 'पिछला महीना',
  'billCalendarNextMonth': 'अगला महीना',
  'billCalendarToday': 'आज · {date}',
  'billCalendarOn': '{date} को देय',
  'billCalendarNothingOnDay': 'इस दिन कुछ देय नहीं है।',
  'billCalendarEmptyMonth':
      'इस महीने कोई EMI, कार्ड बिल या रिमाइंडर देय नहीं है।',
  'billCalendarLoadFailed': 'बिल कैलेंडर लोड नहीं हो सका।',
  'billKindEmi': 'लोन EMI',
  'billKindCard': 'कार्ड बिल',
  'billKindReminder': 'रिमाइंडर',
  'billOverdue': 'समय बीत गया',
  'billDayHas': '{n} देय',
  'billDayNone': 'कुछ देय नहीं',
  // UPI autopay / mandate tracker (roadmap B6 / v2.2.0)
  'upiMandatesTitle': 'UPI ऑटोपे',
  'upiMandatesSettingsSubtitle':
      'स्टेटमेंट या मैन्युअल जोड़ से ऑटोपे मैंडेट ट्रैक करें',
  'upiMandatesIntro':
      'अपने UPI ऑटोपे मैंडेट एक जगह ट्रैक करें। सुझाव केवल आयातित स्टेटमेंट में साफ लिखे ऑटोपे शब्दों से आते हैं — आप चुनने तक कुछ भी अपने आप ट्रैक नहीं होता।',
  'upiMandatesAdd': 'मैंडेट जोड़ें',
  'upiMandatesSuggestionsTitle': 'आपके स्टेटमेंट से ({n})',
  'upiMandatesSuggestionsHint':
      'आयातित खर्चों में साफ ऑटोपे शब्द मिले हैं। देखने के लिए ट्रैक करें, या हमेशा के लिए खारिज करें।',
  'upiTrack': 'ट्रैक करें',
  'upiFromStatement': 'स्टेटमेंट से',
  'upiMandatesSummaryActive': 'सक्रिय मैंडेट',
  'upiMandatesSummaryMonthly': 'मासिक बराबर राशि',
  'upiMandatesSummaryNext': 'अगली कटौती',
  'upiMandatesNoneScheduled': 'कुछ निर्धारित नहीं',
  'upiMandatesNextOn': 'अगली कटौती {date}',
  'upiMandatesPausedLabel': 'रोका गया',
  'upiMandatesActiveSection': 'सक्रिय मैंडेट',
  'upiMandatesPausedSection': 'रोके गए',
  'upiMandatesEmptyTitle': 'अभी कोई मैंडेट ट्रैक नहीं',
  'upiMandatesEmptyMessage':
      'ऑटोपे मैंडेट खुद जोड़ें, या ऑटोपे प्रविष्टियों वाला बैंक स्टेटमेंट आयात करके सुझाव देखें। सब कुछ इसी फ़ोन पर रहता है।',
  'upiMandatesLoadFailed': 'मैंडेट लोड नहीं हो सके।',
  'upiMandatesPause': 'रोकें',
  'upiMandatesResume': 'फिर शुरू करें',
  'upiMandatesEdit': 'बदलें',
  'upiMandatesFrequencyMonthly': 'हर महीने',
  'upiMandatesFrequencyQuarterly': 'हर तिमाही',
  'upiMandatesFrequencyHalfYearly': 'हर छह महीने',
  'upiMandatesFrequencyYearly': 'हर साल',
  'upiMandatesEditorNew': 'नया मैंडेट',
  'upiMandatesEditorEdit': 'मैंडेट बदलें',
  'upiMandatesMerchantLabel': 'मर्चेंट या बिलर',
  'upiMandatesMerchantHint': 'जैसे Airtel पोस्टपेड',
  'upiMandatesAmountLabel': 'राशि (वैकल्पिक)',
  'upiMandatesFrequencyLabel': 'आवृत्ति',
  'upiMandatesAnchorLabel': 'पहली / आधार कटौती तिथि',
  'upiMandatesActiveSwitch': 'मैंडेट सक्रिय',
  'upiMandatesActiveOn': 'सक्रिय सूची में दिखेगा',
  'upiMandatesActiveOff': 'रोकी गई सूची में रहेगा',
  'upiMandatesNoteLabel': 'नोट (वैकल्पिक)',
  'upiMandatesNoteHint': 'जैसे 12 महीने का प्लान, मार्च में खत्म',
  'upiMandatesMerchantRequired': 'मैंडेट को मर्चेंट या बिलर का नाम दें',
  'upiMandatesSaveFailed': 'मैंडेट सेव नहीं हो सका। फिर कोशिश करें।',
  'upiMandatesSaved': 'मैंडेट जोड़ा गया',
  'upiMandatesUpdated': 'मैंडेट अपडेट हुआ',
  'upiMandatesDeleted': 'मैंडेट हटाया गया',
  'upiMandatesPausedToast': 'मैंडेट रोका गया',
  'upiMandatesResumedToast': 'मैंडेट फिर शुरू हुआ',
  'upiSuggestionDismissed': 'सुझाव खारिज किया गया',
  'upiMandatesDeleteConfirmTitle': 'मैंडेट हटाएँ?',
  'upiMandatesDeleteConfirmBody':
      'इससे मैंडेट इस फ़ोन से हट जाएगा। आयातित स्टेटमेंट नहीं बदलते।',
  // Settings & Profile localisation (roadmap B5 phase 1)
  'appName': 'Dhan Diary',
  'importSubtitle': 'स्प्रेडशीट एक्सपोर्ट से इम्पोर्ट करें',
  'deleteAll': 'मेरा सारा डेटा हटाएँ',
  'deleteAllSubtitle': 'इस डिवाइस से सब कुछ मिटा देता है',
  'deleteEverythingTitle': 'मेरा सारा डेटा हटाएँ?',
  'deleteEverythingBody':
      'इस डिवाइस पर हर लेन-देन, खाता, लोन, कार्ड और सेटिंग स्थायी रूप से हटा दी जाएगी। इसे वापस नहीं किया जा सकता।',
  'cancel': 'रद्द करें',
  'editProfile': 'प्रोफाइल संपादित करें',
  'name': 'नाम',
  'monthlyIncome': 'मासिक आय',
  'monthStarts': 'महीना शुरू होता है',
  'profileIncome': 'आय {amount} • महीना {day} को शुरू',
  'themeSystem': 'सिस्टम',
  'themeLight': 'लाइट',
  'themeDark': 'डार्क',
  'amoledBlack': 'AMOLED काला',
  'amoledSubtitle': 'डार्क मोड में पूरा काला',
  'accent': 'एक्सेंट',
  'accentOption': 'एक्सेंट {n}: {name}',
  'disabledLabel': 'बंद है',
  'enabledBiometricPin': 'चालू (बायोमेट्रिक/PIN)',
  'amountsHidden': 'रकम छिपी हुई',
  'amountsVisible': 'रकम दिख रही',
  'allDataDeleted': 'इस फोन से सारा डेटा हटा दिया गया।',
  'deleteAllFailed': 'सब कुछ हटाया नहीं जा सका: {error}',
  'couldNotOpenBrowser': 'ब्राउज़र नहीं खुल सका। {url} पर जाएँ',
  'setAppearanceTitle': 'दिखावट',
  'homeWidgetTitle': 'होम-स्क्रीन विजेट',
  'homeWidgetSubtitle': 'इस महीने का खर्च, आय और बचत एक नज़र में देखें',
  'privacySecuritySection': 'गोपनीयता और सुरक्षा',
  'privacyModeSubtitle': 'सभी रकमें •••• के पीछे छिपाएँ',
  'privacyPolicyTitle': 'गोपनीयता नीति',
  'privacyPolicySubtitle':
      'फोन में क्या रहता है, क्या बाहर जाता है और सब कैसे हटाएँ',
  'netWorthTrackerTitle': 'नेट वर्थ ट्रैकर',
  'netWorthTrackerSubtitle': 'महीने के संपत्ति, देनदारी और रुझान',
  'splitBillsTitle': 'बिल बाँटें',
  'splitBillsSubtitle': 'दोस्तों के साथ खर्च साझा करें और हिसाब रखें',
  'taxSaverTitle': 'टैक्स सेवर',
  'taxSaverSubtitle': 'आपके लेन-देन से 80C, 80D और 24(b) कटौतियाँ',
  'automationSection': 'ऑटोमेशन',
  'smsImportTitle': 'SMS इम्पोर्ट',
  'smsCaptureTitle': 'SMS कैप्चर',
  'smsImportSubtitle':
      'बैंक या UPI टेक्स्ट पेस्ट करें, या Dhan Diary को शेयर करें',
  'smsCaptureSubtitle': 'बैंक और UPI टेक्स्ट को ड्राफ्ट बनाएँ — फोन पर ही',
  'smsAccessIsOff': 'केवल Android',
  'smsPermissionRequired':
      'SMS कैप्चर फोन के इनबॉक्स को पढ़ता है, इसलिए यह केवल Android फोन पर उपलब्ध है।',
  'smsPermissionDescription':
      'Dhan Diary बैंक और UPI SMS पढ़कर लेन-देन सुझा सकता है। हर संदेश आप जाँचते हैं — कुछ भी अपने-आप नहीं जुड़ता।',
  'smsNothingFound': 'कोई नया भुगतान संदेश नहीं मिला।',
  'smsScanAgain': 'फिर से स्कैन करें',
  'smsPasteInstead': 'इसके बजाय संदेश पेस्ट करें',
  'smsDays7': 'पिछले 7 दिन',
  'smsDays30': 'पिछले 30 दिन',
  'smsDays90': 'पिछले 90 दिन',
  'smsMessageDismissed': 'संदेश हटाया गया',
  'smsTryAgain': 'फिर कोशिश करें',
  'smsAllow': 'अनुमति दें',
  'smsReadOnly': 'स्कैन नहीं हो सका',
  'smsOnPhone': 'पढ़ना पूरी तरह इसी फोन पर होता है।',
  'smsNothingEntered': 'उस संदेश में भुगतान का कोई विवरण नहीं मिला।',
  'smsBankUpipayment': 'बैंक या UPI भुगतान',
  'smsPrivacyReadOnly': 'केवल पढ़ने की पहुँच — संदेश कभी भेजे या बदले नहीं जाते।',
  'smsParsingOnPhone': 'पार्सिंग पूरी तरह इसी फोन पर होती है।',
  'smsNothingUntilAdd': 'जब तक आप जोड़ें नहीं दबाते, कुछ भी खाते में नहीं जुड़ता।',
  'smsOptionalManual':
      'वैकल्पिक — मैनुअल एंट्री, वॉइस और CSV आयात इसके बिना भी काम करते हैं।',
  'smsBullet1': 'भुगतान के संदेशों को ड्राफ्ट में बदलें',
  'smsBullet2':
      'Dhan Diary बैंक और UPI SMS पढ़कर लेन-देन सुझा सकता है। हर संदेश आप जाँचते हैं — कुछ भी अपने-आप नहीं जुड़ता।',
  'smsBullet3': 'पार्सिंग पूरी तरह इसी फोन पर होती है।',
  'smsBullet4': 'जब तक आप जोड़ें नहीं दबाते, कुछ भी खाते में नहीं जुड़ता।',
  'updated': 'अपडेट किया गया',
  'gstScannerTitle': 'GST इनवॉइस स्कैनर',
  'gstScannerSubtitle':
      'GSTIN, HSN और टैक्स रकम के लिए इनवॉइस फोटो स्कैन करें — फोन पर ही OCR',
  'recurringBillDetectionTitle': 'आवर्ती बिल पहचान',
  'recurringBillDetectionSubtitle':
      'लेन-देन में आवर्ती पैटर्न ढूँढ़ें और रिमाइंडर बनाएँ',
  'subscriptionAuditSettingsSubtitle':
      'सब्सक्रिप्शन ट्रैक करें और कीमत बढ़ने पर अलर्ट पाएँ',
  'autoScanOnOpenTitle': 'ऐप खुलते ही ऑटो-स्कैन',
  'autoScanOnOpenSubtitle':
      'ऐप खोलते समय नए बैंक/UPI SMS चुपचाप जाँचें। ड्राफ्ट इसी फोन में रहते हैं; जोड़ने से पहले आप उन्हें देखते हैं।',
  'backgroundSmsCaptureTitle': 'बैकग्राउंड SMS कैप्चर',
  'backgroundSmsCaptureSubtitle':
      'आने वाले बैंक/UPI SMS को बैकग्राउंड में तुरंत कैप्चर करें (ऐप बंद होने पर भी)। RECEIVE_SMS अनुमति चाहिए। ड्राफ्ट इसी फोन में कतार में रहते हैं; जोड़ने से पहले आप उन्हें देखते हैं।',
  'backgroundSmsPermissionRequired':
      'बैकग्राउंड कैप्चर के लिए RECEIVE_SMS अनुमति ज़रूरी है',
  'dataSectionTitle': 'डेटा',
  'notificationsTitle': 'सूचनाएं',
  'toolsTitle': 'टूल्स',
  'demoDataTitle': 'डेमो डेटा',
  'demoDataSubtitle':
      'चार्ट और रिपोर्ट आज़माने के लिए ₹ जैसी असली नमूना प्रविष्टियाँ जोड़ता है',
  'exportCsvPdfTitle': 'CSV / PDF एक्सपोर्ट करें',
  'exportCsvPdfSubtitle': 'मासिक, सालाना या सर्वकालिक स्टेटमेंट',
  'documentImportTitle': 'दस्तावेज़ इम्पोर्ट',
  'documentImportSubtitle': 'इसी फोन पर लोन कागज़ और रसीदें स्कैन करें',
  'backupSyncTitle': 'बैकअप और सिंक',
  'backupSyncSubtitle': 'एन्क्रिप्टेड क्लाउड सिंक, स्नैपशॉट, रिकवरी की',
  'encryptedBackupTitle': 'एन्क्रिप्टेड बैकअप',
  'encryptedBackupSubtitle':
      'पासफ़्रेज़-लॉक .ambackup फ़ाइल सहेजें या वापस लाएँ',
  'importCsvSubtitle': 'स्प्रेडशीट एक्सपोर्ट से लेन-देन जोड़ें',
  'importPdfSubtitle': 'स्टेटमेंट टेक्स्ट इसी फोन पर पढ़ें — कोई अपलोड नहीं',
  'demoLoadedToast': 'डेमो डेटा लोड हुआ — डैशबोर्ड देखें',
  'demoRemovedToast': 'डेमो डेटा हटाया गया',
  'widgetPinConfirm': 'विजेट जोड़ने के लिए अपनी होम स्क्रीन पर पुष्टि करें',
  'widgetPinPicker': 'Dhan Diary जोड़ने के लिए लॉन्चर का विजेट पिकर खोलें',
  'aboutOfflineBlurb':
      'ऑफ़लाइन-फर्स्ट। कोई विज्ञापन नहीं, कोई ट्रैकिंग नहीं। रिकॉर्ड इस ऐप की निजी स्टोरेज में ही रहते हैं, जब तक आप खुद एक्सपोर्ट या सिंक न करें। एन्क्रिप्टेड बैकअप उपलब्ध हैं।',
  'aboutAppLabel': 'ऐप',
  'aboutFlavorLabel': 'फ़्लेवर',
  'aboutVersionLabel': 'संस्करण',
  'aboutPackageLabel': 'पैकेज',
  'aboutSigningCertLabel': 'साइनिंग सर्ट',
  'copyBuildInfo': 'बिल्ड जानकारी कॉपी करें',
  'buildInfoCopied': 'बिल्ड जानकारी कॉपी हो गई',
  'checkForUpdates': 'अपडेट जाँचें',
  'appLockPinRequired': 'ऐप खोलने के लिए PIN ज़रूरी है',
  'appLockPinBiometricOn': 'PIN + बायोमेट्रिक अनलॉक चालू है',
  'appLockPinOn': '4 अंकों का PIN अनलॉक चालू है',
  'blockScreenshotsTitle': 'स्क्रीनशॉट रोकें',
  'blockScreenshotsSubtitle': 'रीसेंट ऐप्स प्रीव्यू में भी ऐप छिप जाता है',
  'photoUpdated': 'फोटो अपडेट हुई',
  'photoRemoved': 'फोटो हटाई गई',
  'profileSaved': 'प्रोफाइल सहेजा गया',
  'personalProfileTitle': 'निजी प्रोफाइल',
  'nameRequiredLabel': 'नाम *',
  'nameHint': 'आपका पूरा नाम',
  'nameRequiredError': 'नाम ज़रूरी है',
  'nicknameHint': 'दोस्त आपको क्या बुलाते हैं',
  'taglineHint': 'आपको बताने वाली एक पंक्ति',
  'enterValidAmount': 'सही रकम दर्ज करें',
  'choosePhoto': 'फोटो चुनें',
  'chooseEmoji': 'इमोजी चुनें',
  'chooseColour': 'रंग चुनें',
  'chooseEmojiTitle': 'इमोजी चुनें',
  'chooseColourTitle': 'रंग चुनें',
  'yourNamePlaceholder': 'आपका नाम',
  'youFallback': 'आप',
  'healthShort': 'हेल्थ',
  'financialHealthScore': 'वित्तीय हेल्थ स्कोर',
  'healthExcellent': 'बढ़िया! आपकी वित्तीय स्थिति बहुत अच्छी है।',
  'healthGood': 'अच्छी प्रगति — थोड़े बदलाव से स्कोर बढ़ेगा।',
  'healthSetUp': 'प्रोफाइल पूरी करें और लेन-देन दर्ज करके सुधार करें।',
  'weekWarrior': 'सप्ताह योद्धा',
  'monthlyMaster': 'मासिक मास्टर',
  'themeAndAccent': 'थीम और एक्सेंट',
  'privacyTitle': 'गोपनीयता',
  'manageRemindersAlerts': 'रिमाइंडर और अलर्ट प्रबंधित करें',
  'backupRestoreTitle': 'बैकअप और रिस्टोर',
  'backupRestoreSubtitle': 'इसी फोन पर एन्क्रिप्टेड .ambackup फ़ाइल',
  'remindersTitle': 'रिमाइंडर',
  'remindersSubtitle': 'बिल, EMI, SIP रिमाइंडर',
  'overdueAlertsTitle': 'अतिदेय अलर्ट',
  'overdueAlertsSubtitle': 'जब आवर्ती भुगतान देर से हो',
  'milestoneCelebrationsTitle': 'पड़ाव का जश्न',
  'milestoneCelebrationsSubtitle': 'लक्ष्य की प्रगति का जश्न',
  'exportDataSubtitle': 'CSV / PDF स्टेटमेंट',
  'importDataSubtitle': 'CSV / बैंक स्टेटमेंट (PDF)',
  'deleteAllDataSubtitle': 'सब कुछ स्थायी रूप से मिटाएँ',
  'importCsvSheetSubtitle': 'स्प्रेडशीट / बैंक CSV एक्सपोर्ट',
  'importPdfSheetSubtitle': 'इसी फोन पर पढ़ें — कोई अपलोड नहीं',
  'deleteAllDataDetailedBody':
      'इससे इस फोन के हर खाते, लेन-देन, बजट, लोन, लक्ष्य, रसीद, दस्तावेज़ और सेटिंग स्थायी रूप से हट जाएँगे। इसे वापस नहीं किया जा सकता। ज़रूरत पड़ सकती हो तो पहले बैकअप बनाएँ।',

  // B5 phase 1 follow-ups
  'settingsTitle': 'सेटिंग्स',
  'languageEnglish': 'English',
  'languageHindi': 'हिन्दी',
  'languageOdia': 'ଓଡ଼ିଆ',
  'accentIndigo': 'इंडिगो',
  'accentEmerald': 'एमराल्ड',
  'accentOcean': 'ओशन',
  'accentSunrise': 'सनराइज़',
  'accentRose': 'रोज़',
  'accentViolet': 'वायलेट',
  'startupErrorTitle': 'आपका डेटा नहीं खुल सका',
  'startupErrorBody':
      'आपका डेटा इस डिवाइस पर सुरक्षित है — कुछ भी नहीं हटा है। पुनः प्रयास करें दबाएँ। ऐसा बार-बार हो तो ऐप को फिर से शुरू करें, और काम कर रहे बिल्ड से बैकअप एक्सपोर्ट किए बिना फिर से इंस्टॉल न करें।',
  'currencyInr': 'INR (₹)',
  'currencyUsd': 'USD (\$)',
  'appLockSetupOnToast': 'ऐप लॉक चालू है। ऐप खुलने पर आपसे PIN माँगा जाएगा।',
  'appLockPinUpdatedToast': 'PIN अपडेट हो गया।',
  'appLockTurnedOffToast': 'ऐप लॉक बंद कर दिया गया।',
  'appLockManagerSubtitle':
      'बैकग्राउंड में 30 सेकंड बाद या नए सिरे से खोलने पर लॉक हो जाता है।',
  'appLockEnableBiometric': 'बायोमेट्रिक अनलॉक चालू करें',
  'appLockBiometricUnlock': 'बायोमेट्रिक अनलॉक',
  'appLockBiometricSubtitle': 'फ़िंगरप्रिंट या चेहरा, साथ में PIN का विकल्प',
  'appLockBiometricCancelled': 'बायोमेट्रिक जाँच रद्द कर दी गई।',
  'appLockChangePin': 'PIN बदलें',
  'appLockLockNow': 'अभी लॉक करें',
  'appLockTurnOff': 'ऐप लॉक बंद करें',
  'appLockManagerFooter':
      'आपका PIN Android Keystore-आधारित स्टोरेज में सॉल्टेड हैश के रूप में रखा जाता है। इसे वापस नहीं पाया जा सकता — PIN भूल जाने पर ऐप डेटा मिटाना ही वापस आने का एकमात्र तरीका है।',
  'appLockCurrentPinTitle': 'मौजूदा PIN',
  'appLockCreatePinTitle': 'PIN बनाएँ',
  'appLockChooseNewPinTitle': 'नया PIN चुनें',
  'appLockConfirmPinTitle': 'अपना PIN दोबारा दर्ज करें',
  'appLockConfirmNewPinTitle': 'नया PIN दोबारा दर्ज करें',
  'appLockDisablePrompt': 'पुष्टि के लिए अपना 4 अंकों का PIN दर्ज करें।',
  'appLockCurrentPrompt': 'आगे बढ़ने के लिए अपना 4 अंकों का PIN दर्ज करें।',
  'appLockCreatePrompt':
      'ऐसे 4 अंक चुनें जो आपको याद रहें। इसे वापस पाने का कोई तरीका नहीं है।',
  'appLockChooseNewPrompt':
      '4 नए अंक चुनें। इन्हें वापस पाने का कोई तरीका नहीं है।',
  'appLockConfirmPrompt': 'वही 4 अंक दोबारा दर्ज करें।',
  'appLockWrongPin': 'गलत PIN। फिर कोशिश करें।',
  'appLockPinMismatch': 'PIN मेल नहीं खाए। दोबारा चुनें।',
  'appLockSavePinFailed': 'PIN सेव नहीं हो सका। फिर कोशिश करें।',
  'appLockSetupBiometricSubtitle': 'चालू करने के लिए एक बार पुष्टि करें',
  'appLockSetupFooter':
      'अगर आप यह PIN भूल जाते हैं तो ऐप डेटा मिटाना पड़ेगा। लॉक चालू करने के बाद एन्क्रिप्टेड बैकअप सेट करें।',
  'lockBiometricIncomplete': 'बायोमेट्रिक अनलॉक पूरा नहीं हुआ',
  'lockTooManyAttempts': 'बहुत ज़्यादा प्रयास। {s} सेकंड बाद फिर कोशिश करें',
  'lockTryAgainIn': '{s} सेकंड में फिर कोशिश करें',
  'lockWelcomeBack': 'फिर से स्वागत है',
  'lockEnterPin': 'अपना 4 अंकों का PIN दर्ज करें',
  'lockForgotPin': 'PIN भूल गए?',
  'lockResetTitle': 'अपना PIN भूल गए?',
  'lockResetBody':
      'PIN Android में रखी एक एन्क्रिप्शन कुंजी की रक्षा करता है और इसे वापस नहीं पाया जा सकता। वापस आने का एकमात्र तरीका इस फ़ोन के हर लेन-देन, खाते और सेटिंग को मिटाकर नए सिरे से शुरू करना है।\n\nअगर आपने एन्क्रिप्टेड बैकअप बनाया है, तो ऐप दोबारा सेट करने के बाद उसे रिस्टोर कर सकते हैं — इसके लिए आपको उसका पासफ़्रेज़ ज़रूरी होगा।',
  'lockResetErase': 'सब कुछ मिटाएँ और रीसेट करें',
  'lockResetBack': 'PIN पर वापस जाएँ',
  'lockResetFailed': 'रीसेट नहीं हो सका: {error}',

  // Quick Entry (B5 Phase 3)
  'quickMove': 'ट्रांसफर',
  'quickSaved': 'सहेजा गया!',
  'quickEnterAmount': 'राशि दर्ज करें',
  'quickTapToSet': 'टैप करके सेट करें · जोड़ने के लिए देर तक दबाएँ',
  'quickContinueOrEnter': 'आगे बढ़ें या राशि दर्ज करें',
  'quickNoCategories': 'कोई श्रेणी नहीं मिली। सेटिंग्स में जोड़ें।',
  'quickNoAccounts': 'कोई खाता नहीं मिला। सेटिंग्स में एक जोड़ें।',
  'quickCategoryLabel': 'श्रेणी',
  'quickDateLabel': 'तारीख',
  'quickNoteLabel': 'नोट',
  'quickNoteFieldSemantic': 'नोट फ़ील्ड',
  'quickTemplates': 'तुरंत टेम्पलेट',
  'quickReviewAndTapSave': 'समीक्षा करें और सहेजें पर टैप करें',
  'quickExpense': 'खर्च',
  'entryRemoved': 'प्रविष्टि हटा दी गई',
  'pinBackspace': 'बैकस्पेस',
  'budgetsSectionHeader': 'श्रेणी लिफाफे',
  'addEnvelope': 'जोड़ें',
  'noEnvelopesYet':
      'अभी कोई लिफाफा नहीं — भोजन या परिवहन जैसी श्रेणी पर सीमा तय करें और उसे ट्रैक करें।',
  'setMonthlyBudget': 'मासिक बजट सेट करें',
  'aCapForEverythingYouSpend': 'आपके हर खर्च की एक सीमा',
  'addAnEnvelope': 'लिफाफा जोड़ें',
  'capOneCategory': 'भोजन या परिवहन जैसी एक श्रेणी पर सीमा लगाएं',
  'rollOverUnusedBudget': 'बचा हुआ बजट अगले महीने ले जाएं',
  'rollOverUnusedBudgetSubtitle':
      'इस महीने जो बचता है वह अगले महीने में जुड़ जाता है',
  'overallMonthlyBudget': 'कुल मासिक बजट',
  'budgetEnvelopeHint':
      'सीमा के करीब पहुंचने पर लिफाफे का खर्च लाल हो जाता है, और बचा हुआ बजट अगले महीने में जा सकता है।',
  'liabilities': 'देनदारियाँ',
  'nothingToShowYet': 'अभी दिखाने के लिए कुछ नहीं',
  'nothingToShowYetMsg':
      'अपनी नेट वर्थ को अपने आप बढ़ते देखने के लिए एसेट्स में FD, स्टॉक या प्रॉपर्टी जोड़ें।',
  'done': 'हो गया',
  'couldNotLoadCard': 'कार्ड लोड नहीं हो सका',
  'cardNotFound': 'कार्ड नहीं मिला',
  'cardDeleted': 'इसे हटाया जा चुका हो सकता है।',
  'thisCycle': 'यह चक्र',
  'pastStatements': 'पिछले स्टेटमेंट',
  'payBill': 'बिल भरें',
  // Localised date formatting (B5 phase 6)
  'monthShortJan': 'जन',
  'monthShortFeb': 'फ़र',
  'monthShortMar': 'मार्च',
  'monthShortApr': 'अप्रै',
  'monthShortMay': 'मई',
  'monthShortJun': 'जून',
  'monthShortJul': 'जुल',
  'monthShortAug': 'अग',
  'monthShortSep': 'सित',
  'monthShortOct': 'अक्टू',
  'monthShortNov': 'नव',
  'monthShortDec': 'दिस',
  'monthLongJan': 'जनवरी',
  'monthLongFeb': 'फ़रवरी',
  'monthLongMar': 'मार्च',
  'monthLongApr': 'अप्रैल',
  'monthLongMay': 'मई',
  'monthLongJun': 'जून',
  'monthLongJul': 'जुलाई',
  'monthLongAug': 'अगस्त',
  'monthLongSep': 'सितंबर',
  'monthLongOct': 'अक्टूबर',
  'monthLongNov': 'नवंबर',
  'monthLongDec': 'दिसंबर',
  'weekdayMon': 'सोम',
  'weekdayTue': 'मंगल',
  'weekdayWed': 'बुध',
  'weekdayThu': 'गुरु',
  'weekdayFri': 'शुक्र',
  'weekdaySat': 'शनि',
  'weekdaySun': 'रवि',
  // Reminders (B5 phase 7)
  'reminderShowList': 'सूची दिखाएँ',
  'reminderShowCalendar': 'कैलेंडर दिखाएँ',
  'reminderMore': 'और',
  'reminderNew': 'नया रिमाइंडर',
  'reminderLoadFailed': 'रिमाइंडर लोड नहीं हो सके: {error}',
  'reminderEmptyTitle': 'अभी कोई रिमाइंडर नहीं',
  'reminderEmptyMessage':
      'किराया, EMI, कार्ड बिल या नवीनीकरण जोड़ें। ये ऑफ़लाइन भी समय पर याद दिलाते हैं, रीबूट के बाद भी।',
  'reminderAdd': 'रिमाइंडर जोड़ें',
  'reminderNoneTitle': 'कोई रिमाइंडर नहीं',
  'reminderNoneMessage': 'देय होने से पहले याद दिलाने के लिए एक जोड़ें।',
  'reminderNext7Days': 'अगले 7 दिन',
  'reminderLater': 'बाद में',
  'reminderSnoozedUntil': '{time} तक स्नूज़ किया गया',
  'reminderReopen': 'फिर खोलें',
  'reminderMarkPaidDone': 'चुकाया / पूरा हुआ चिह्नित करें',
  'reminderMarkedDone': 'पूरा हुआ चिह्नित',
  'reminderMarkedPaidNext': 'चुकाया गया — अगला चक्र निर्धारित',
  'reminderNotificationsOffTitle': 'सूचनाएँ बंद हैं',
  'reminderNotificationsOffBody':
      'रिमाइंडर सूचना नहीं देंगे। Dhan Diary के लिए सूचनाएँ चालू करें।',
  'reminderNotificationsOffSettings':
      'अगर कोई प्रॉम्प्ट नहीं आया, तो Settings → Apps → Dhan Diary → Notifications खोलकर अनुमति दें।',
  'reminderExactAlarmTitle': 'सटीक अलार्म की अनुमति दें',
  'reminderExactAlarmBody':
      'Android रिमाइंडर को कुछ मिनट देर कर सकता है। इस ऐप के लिए "Alarms & reminders" की अनुमति दें।',
  'reminderExactAlarmSettings':
      'Android 14+ में डायलॉग न दिखे तो: Settings → Apps → Dhan Diary → Alarms & reminders खोलें, फिर यहाँ लौटें।',
  'reminderEnable': 'चालू करें',
  'reminderAllow': 'अनुमति दें',
  'reminderGuideTitle': 'रिमाइंडर भरोसेमंद रखें',
  'reminderGuideIntro':
      'Dhan Diary आपके फ़ोन पर अलार्म सेट करता है — इसमें इंटरनेट या खाता नहीं लगता। फिर भी Android बैटरी सेविंग तेज़ होने पर इन्हें देर कर सकता है।',
  'reminderTipAllowNotifications': 'सूचनाओं की अनुमति दें',
  'reminderTipAllowNotificationsBody':
      'Android 13+: Settings → Apps → Dhan Diary → Notifications खोलें और अनुमति दें।',
  'reminderTipAllowAlarms': 'अलार्म और रिमाइंडर की अनुमति दें',
  'reminderTipAllowAlarmsBody':
      'Android 12+: Settings → Apps → Special access → Alarms & reminders खोलें और अनुमति दें।',
  'reminderTipBattery': 'बैटरी: अप्रतिबंधित',
  'reminderTipBatteryBody':
      'Settings → Apps → Dhan Diary → Battery → Unrestricted (या Don\'t optimize) चुनें।',
  'reminderGuideBrands': 'आक्रामक बैटरी वाले फ़ोन ब्रांड',
  'reminderTipXiaomiTitle': 'Xiaomi / Redmi / POCO',
  'reminderTipXiaomiBody':
      'Security → Autostart → allow चुनें। Battery saver → No restrictions। Dhan Diary को recent-apps स्क्रीन में लॉक करें।',
  'reminderTipSamsungTitle': 'Samsung',
  'reminderTipSamsungBody':
      'Battery → Background usage limits → Never sleeping apps में Dhan Diary जोड़ें।',
  'reminderTipOppoTitle': 'Oppo / Vivo / Realme / OnePlus',
  'reminderTipOppoBody':
      'Auto-start और background activity की अनुमति दें; बैटरी को Don\'t optimize / Unrestricted पर सेट करें।',
  'reminderGotIt': 'समझ गया',
  'reminderNameRequired': 'रिमाइंडर को एक नाम दें',
  'reminderUpdated': 'रिमाइंडर अपडेट हुआ',
  'reminderAdded': 'रिमाइंडर जोड़ा गया',
  'reminderDeleted': 'रिमाइंडर हटाया गया',
  'reminderTestSent': 'परीक्षण सूचना भेजी गई',
  'reminderEdit': 'रिमाइंडर संपादित करें',
  'reminderNameLabel': 'क्या है?',
  'reminderNameHint': 'जैसे HDFC क्रेडिट कार्ड बिल',
  'reminderDueDate': 'देय तिथि',
  'reminderRemindAt': 'कब याद दिलाएँ',
  'reminderRemindMe': 'मुझे याद दिलाएँ',
  'reminderOnDay': 'उसी दिन',
  'reminderOneDayBefore': '1 दिन पहले',
  'reminderDaysBefore': '{days} दिन पहले',
  'reminderRepeat': 'दोहराएँ',
  'reminderUntilPaidHint':
      'देय तिथि के बाद हर दिन याद दिलाता है जब तक आप इसे चुकाया हुआ चिह्नित नहीं करते।',
  'reminderActive': 'रिमाइंडर सक्रिय',
  'reminderActiveOn': '{time} पर सूचना देंगे',
  'reminderActiveOff': 'सूची में रहेगा, पर चुप',
  'reminderTest': 'परीक्षण',
  'reminderAddButton': 'रिमाइंडर जोड़ें',
  'repeatOnce': 'एक बार',
  'repeatOneTime': 'एकबारगी',
  'repeatEveryMonth': 'हर महीने',
  'repeatUntilPaid': 'चुकाने तक',
  'reminderKindCreditCardBill': 'क्रेडिट कार्ड बिल',
  'reminderKindCardStatement': 'कार्ड स्टेटमेंट',
  'reminderKindRent': 'किराया',
  'reminderKindBill': 'बिल',
  'reminderKindSubscription': 'सदस्यता',
  'reminderKindInsurance': 'बीमा',
  'reminderKindSip': 'SIP / निवेश',
  'reminderOverdueByOne': '1 दिन से अतिदेय',
  'reminderOverdueByDays': '{days} दिन से अतिदेय',
  'reminderDueTomorrow': 'कल देय',
  'reminderDueInDays': '{days} दिन में देय',
  'reminderDueInOneDay': '1 दिन में देय',
  'timeAm': 'पूर्वाह्न',
  'timePm': 'अपराह्न',
  'reminderChannelName': 'भुगतान रिमाइंडर',
  'reminderChannelDesc':
      'बिल, EMI, किराया और नवीनीकरण की देय तिथि के अलर्ट। सब कुछ स्थानीय।',
  'reminderSnooze1h': '1 घंटा स्नूज़ करें',
  'reminderOpen': 'खोलें',
  'reminderTestLabel': 'परीक्षण रिमाइंडर',
  'splitLoadError': 'बिल स्प्लिट लोड नहीं हो सके: {error}',
  'splitEmptyTitle': 'अभी कोई बिल स्प्लिट नहीं',
  'splitEmptyMessage':
      'दोस्तों के साथ रेस्टोरेंट का बिल, यात्रा का खर्च या साझा सब्सक्रिप्शन बाँटें।',
  'splitCreateFirst': 'पहला स्प्लिट बनाएँ',
  'splitNew': 'नया स्प्लिट',
  'splitYourSplits': 'आपके स्प्लिट',
  'splitMembersLoadError': 'सदस्य लोड नहीं हो सके',
  'splitPaidOfTotal': '{total} में से {paid} ने चुकाया',
  'splitEditTitle': 'स्प्लिट संपादित करें',
  'splitTitleLabel': 'शीर्षक',
  'splitTitleHelper': 'जैसे "टाज में डिनर", "गोवा ट्रिप"',
  'splitDateLabel': 'तारीख',
  'splitTotalLabel': 'कुल राशि',
  'splitTotalHelper': 'बाँटने के लिए कुल बिल राशि',
  'splitPaidByOptional': 'किसने चुकाया (वैकल्पिक)',
  'splitSelectPayer': 'भुगतान करने वाला खाता चुनें',
  'splitUnknownAccount': 'अज्ञात खाता',
  'splitNoteHelper': 'कोई अतिरिक्त विवरण',
  'splitMembers': 'सदस्य',
  'splitSharesTotal': 'हिस्सों का कुल: ',
  'splitBalanced': '✓ मिलान सही',
  'splitMismatch': '⚠ मिलान नहीं',
  'splitCreate': 'स्प्लिट बनाएँ',
  'splitNoneCash': 'कोई नहीं (नकद)',
  'splitShare': 'हिस्सा',
  'splitMarkPaid': 'चुकाया हुआ चिह्नित करें',
  'splitMarkUnpaid': 'बकाया चिह्नित करें',
  'splitPaid': 'चुकाया',
  'splitUnpaid': 'बकाया',
  'splitRemove': 'हटाएँ',
  'splitUpdated': 'स्प्लिट अपडेट हुआ',
  'splitCreated': 'स्प्लिट बन गया',
  'splitDeleted': 'स्प्लिट हटाया गया',
  'sharedExpensesTitle': 'साझा खर्च',
  'sharedExpensesSubtitle': 'ऑफ़लाइन स्प्लिट हिसाब और निपटान ट्रैक करें',
  'sharedExpenseCreate': 'नया साझा खर्च',
  'sharedExpenseEdit': 'साझा खर्च संपादित करें',
  'sharedExpenseMembers': 'सदस्य',
  'sharedExpenseTotal': 'कुल',
  'sharedExpenseShare': 'हिस्सा',
  'sharedExpenseNetOwed': 'नेट बकाया',
  'sharedExpenseSettled': 'निपटाया गया',
  'sharedExpenseSettleUp': 'निपटाएं',
  'sharedExpenseImport': 'आयात करें',
  'sharedExpenseExport': 'निर्यात करें',
  'sharedExpenseImportError': 'आयात त्रुटि',
  'sharedExpenseExportSuccess': 'साझा खर्च फ़ाइल निर्यात किया गया',
  'sharedExpenseNoSplits': 'निर्यात करने के लिए कोई स्प्लिट नहीं',
  'sharedExpenseAllSettled': 'सब निपट गया',
  'sharedExpenseOwes': 'बकाया',
  'sharedExpenseNoMembers': 'इस स्प्लिट में कोई सदस्य नहीं',
  'sharedExpenseSettleAll': 'सब निपटाएं',
  'sharedExpensePassphrase': 'फ़ाइल पासफ़्रेज़',
  'sharedExpenseReenterPassphrase': 'पासफ़्रेज़ दोबारा डालें',
  'sharedExpensePassphraseHint':
      'कम से कम 8 अक्षर रखें। पासफ़्रेज़ दूसरे व्यक्ति को अलग से बताएं।',
  'sharedExpensePassphraseRequired': 'फ़ाइल का पासफ़्रेज़ डालें।',
  'sharedExpensePassphraseShort':
      'कम से कम 8 अक्षरों का पासफ़्रेज़ इस्तेमाल करें।',
  'sharedExpensePassphraseMismatch': 'पासफ़्रेज़ मेल नहीं खा रहे।',
  'sharedExpenseImportDone':
      '{added} नए आयात हुए और {merged} साझा खर्च जोड़े गए।',
  'sharedExpenseImportInvalid':
      'Dhan Diary की साझा खर्च फ़ाइल (.dhanShare) चुनें।',
  'sharedExpenseExportError': 'निर्यात त्रुटि',
  'accTypeCash': 'नकद',
  'accTypeBank': 'बैंक',
  'accTypeUpi': 'UPI',
  'accTypeWallet': 'वॉलेट',
  'accTypeCard': 'कार्ड',
  'accTypeOther': 'अन्य',
  'taxFyTooltip': 'वित्त वर्ष',
  'taxFyLabel': 'वित्त वर्ष {fy}',
  'taxLoadError': 'कर अनुमान की गणना नहीं हो सकी: {error}',
  'taxYourDeductions': 'आपकी कटौतियाँ',
  'taxTotalDeduction': 'कुल कटौती',
  'taxSummaryOfTotal': '80C, 80D और 24(b) के कुल {limit} में से',
  'taxHeadroomUsed': 'कुल उपलब्ध सीमा का {percent}% उपयोग',
  'taxAddEntriesHint': 'कर-बचत प्रविष्टियाँ जोड़ें ताकि वे यहाँ दिखें',
  'taxSection80cTitle': 'निवेश और बचत',
  'taxSection80dTitle': 'स्वास्थ्य बीमा',
  'taxSection24bTitle': 'गृह-ऋण ब्याज',
  'taxOverCap':
      '{section} की सीमा से अधिक — अतिरिक्त राशि आपकी कटौती में नहीं जुड़ेगी',
  'taxRemainingHeadroom': 'बची हुई सीमा: ',
  'taxOfLimit': '{limit} में से',
  'taxContributionOther': 'अन्य',
  'taxEmptyTitle': 'अभी कर-संबंधित प्रविष्टियाँ नहीं',
  'taxEmptyBody':
      'PPF, LIC, ELSS या स्वास्थ्य बीमा जैसी श्रेणियों के साथ निवेश या प्रीमियम जोड़ें, वे यहाँ दिखेंगे।',
  'taxDisclaimer':
      'अनुमान आपके लेन-देन और मानक 80C / 80D / 24(b) सीमाओं से निकाले जाते हैं। दाखिल करने से पहले अपने CA से आँकड़े जाँच लें।',
  'gstRescan': 'फिर से स्कैन करें',
  'gstPickImageError': 'छवि चुन नहीं सके: {error}',
  'gstScanFailed': 'स्कैन विफल: {error}',
  'gstDraftFailed': 'इस इनवॉइस से ड्राफ्ट नहीं बना सके।',
  'gstReadingInvoice': 'इनवॉइस पढ़ा जा रहा है…',
  'gstScanTitle': 'GST इनवॉइस स्कैन करें',
  'gstScanIntro':
      'फ़ोटो लें या छवि चुनें। ऐप टेक्स्ट इसी फ़ोन पर पढ़ता है — कुछ भी अपलोड नहीं होता।',
  'gstCamera': 'कैमरा',
  'gstGallery': 'गैलरी',
  'gstRetake': 'फिर से खींचें',
  'gstRechoose': 'दूसरी चुनें',
  'gstCouldNotScan': 'स्कैन नहीं हो सका',
  'gstClearerPhotoHint':
      'अच्छी रोशनी में साफ़ फ़ोटो आज़माएँ, या कोई दूसरी छवि चुनें।',
  'gstFieldGstin': 'GSTIN',
  'gstFieldHsn': 'HSN/SAC',
  'gstFieldInvoiceNo': 'इनवॉइस #',
  'gstFieldDate': 'तारीख',
  'gstFieldSupply': 'आपूर्ति',
  'gstSupplyIntra': 'राज्य के भीतर',
  'gstSupplyInter': 'अंतर-राज्यीय',
  'gstFieldTaxable': 'कर योग्य',
  'gstFieldCgst': 'CGST',
  'gstFieldSgst': 'SGST',
  'gstFieldIgst': 'IGST',
  'gstFieldTotalGst': 'कुल GST',
  'gstFieldGrandTotal': 'कुल योग',
  'gstParsedFields': 'पढ़े गए फ़ील्ड',
  'gstNoFields':
      'कोई GST फ़ील्ड नहीं पहचानी गई। छवि बहुत धुंधली हो सकती है या यह इनवॉइस नहीं है।',
  'gstAddAsExpense': 'खर्च के रूप में जोड़ें',
  'gstEmptyTitle': 'कोई इनवॉइस डेटा नहीं मिला',
  'gstEmptyBody':
      'छवि पढ़ी गई, लेकिन कोई GSTIN, HSN या कर राशि नहीं मिली। इनवॉइस हेडर की साफ़ फ़ोटो आज़माएँ।',
  'gstInfoBanner':
      'सारा OCR Google ML Kit से इसी डिवाइस पर होता है। छवि कभी फ़ोन नहीं छोड़ती। सेव होने से पहले पढ़ी गई राशियाँ समीक्षा के लिए दिखाई जाती हैं।',
  'gstNoTextFound': 'उस छवि में कोई टेक्स्ट नहीं मिला।',
  'gstOcrMobileOnly': 'OCR केवल Android और iOS पर उपलब्ध है।',
  'gstOcrReadFailed': 'छवि पढ़ नहीं सके: {error}',
  'syncTitle': 'बैकअप और सिंक',
  'syncEnable': 'बैकअप और सिंक सक्षम करें',
  'syncConsentTitle': 'बैकअप और सिंक',
  'syncConsentBody': 'वैकल्पिक एंड-टू-एंड एन्क्रिप्टेड सिंक और बैकअप। आपका वित्तीय डेटा निजी रहता है: पासफ़्रेज़ से बनी कुंजी इस डिवाइस से निकलने से पहले सब कुछ एन्क्रिप्ट कर देती है। कोई भी — न हम, न आपका क्लाउड प्रदाता — इसे पढ़ नहीं सकता।',
  'syncConsentFeatures': '• AES-256-GCM एन्क्रिप्शन, Argon2id कुंजी व्युत्पत्ति के साथ\n• आपदा रिकवरी के लिए 24-शब्दों की रिकवरी कुंजी\n• दैनिक, साप्ताहिक, मासिक एन्क्रिप्टेड स्नैपशॉट (7/4/6 रखे जाते हैं)\n• चुपचाप ओवरराइट के बजाय टकराव की समीक्षा\n• किसी भी फ़ोल्डर के साथ काम करता है (स्थानीय, SD कार्ड, क्लाउड-सिंक फ़ोल्डर)\n• गेस्ट/ऑफ़लाइन मोड डिफ़ॉल्ट है — जब तक आप इसे सक्षम नहीं करते, कुछ नहीं होता',
  'syncConsentPrivacy': 'गोपनीयता: कोई एनालिटिक्स नहीं, कोई विज्ञापन नहीं, कोई ट्रैकिंग नहीं। डेटा आपका है। कार्ड नंबर, CVV, PAN, आधार, पासवर्ड और SMS सामग्री कभी अपलोड नहीं होती। विवरण के लिए गोपनीयता नीति देखें।',
  'syncCreateVault': 'वॉल्ट पासफ़्रेज़ बनाएँ',
  'syncVaultInfo': 'यह पासफ़्रेज़ सिंक करने से पहले आपके डेटा को स्थानीय रूप से एन्क्रिप्ट करता है। मज़बूत पासफ़्रेज़ चुनें (कम से कम 8 अक्षर)।',
  'syncPassphrase': 'पासफ़्रेज़',
  'syncConfirmPassphrase': 'पासफ़्रेज़ की पुष्टि करें',
  'syncErrMinChars': 'कम से कम 8 अक्षर',
  'syncErrMatch': 'पासफ़्रेज़ मेल नहीं खाते',
  'syncCancel': 'रद्द करें',
  'syncContinue': 'जारी रखें',
  'syncSaveKeyTitle': 'अपनी रिकवरी कुंजी सहेजें',
  'syncSaveKeyInfo': 'यदि आप अपना पासफ़्रेज़ भूल जाते हैं या यह डिवाइस खो देते हैं, तो यह 24-शब्दों की रिकवरी कुंजी आपके डेटा को पुनर्प्राप्त करने का एकमात्र तरीका है।',
  'syncKeySaved': 'मैंने अपनी रिकवरी कुंजी सहेज ली है',
  'syncFailedSetup': 'सिंक सेटअप विफल: {error}',
  'syncNow': 'अभी सिंक करें',
  'syncSynced': 'सिंक हुआ: {pushed} भेजे गए, {applied} प्राप्त हुए, {conflicts} टकराव',
  'syncFailed': 'सिंक विफल: {error}',
  'syncUnlockTitle': 'सिंक अनलॉक करें',
  'syncUnlockBody': 'अपना पासफ़्रेज़ दर्ज करें या 24-शब्दों की रिकवरी कुंजी का उपयोग करें।',
  'syncUnlock': 'अनलॉक करें',
  'syncUseRecoveryKey': 'इसके बजाय रिकवरी कुंजी का उपयोग करें',
  'syncRecoveryTitle': 'रिकवरी कुंजी',
  'syncRecoveryHint': 'स्पेस से अलग 24 शब्द दर्ज करें',
  'syncRecoveryLabel': 'रिकवरी वाक्यांश',
  'syncErrUnlock': 'अनलॉक विफल: {error}',
  'syncStatus': 'सिंक स्थिति',
  'syncNoSync': 'अभी तक कोई सिंक नहीं। शुरू करने के लिए "अभी सिंक करें" दबाएँ।',
  'syncLastSync': 'अंतिम सिंक: {date}',
  'syncSent': 'भेजे गए',
  'syncReceived': 'प्राप्त',
  'syncConflicts': 'टकराव',
  'syncSkipped': 'छोड़े गए',
  'syncActionsTitle': 'कार्य',
  'syncChangeFolder': 'सिंक फ़ोल्डर बदलें',
  'syncFolderLabel': 'सिंक फ़ोल्डर: {folder}',
  'syncFolderDefault': 'डिफ़ॉल्ट (Documents/sync/remote)',
  'syncFolderSet': 'सिंक फ़ोल्डर {path} पर सेट किया गया',
  'syncFolderPickFailed': 'फ़ोल्डर चुनने में विफल: {error}',
  'syncChooseFolderTitle': 'सिंक फ़ोल्डर चुनें',
  'syncSnapshotsTitle': 'स्नैपशॉट्स',
  'syncCreateSnapshot': 'बनाएँ',
  'syncSnapshotsSubtitle': 'स्वचालित: दैनिक (7 रखे जाते हैं), सोमवार को साप्ताहिक (4 रखे जाते हैं), मासिक 1 को (6 रखे जाते हैं)। मैनुअल स्नैपशॉट कभी स्वतः हटते नहीं।',
  'syncNoSnapshots': 'अभी तक कोई स्नैपशॉट नहीं।',
  'syncDevicesTitle': 'डिवाइस',
  'syncDevicesSubtitle': 'सिंक रोकने के लिए किसी डिवाइस को रद्द करें। उस डिवाइस का डेटा वहीं रहेगा लेकिन अब मर्ज नहीं होगा।',
  'syncDeviceLastSeen': 'अंतिम बार देखा गया: {date}',
  'syncRevokeDeviceTitle': '"{name}" रद्द करें?',
  'syncRevokeDeviceBody': 'यह डिवाइस अब सिंक नहीं कर पाएगा। इसका स्थानीय डेटा प्रभावित नहीं होगा।',
  'syncRevoke': 'रद्द करें',
  'syncSecurityTitle': 'सुरक्षा',
  'syncChangePassphrase': 'पासफ़्रेज़ बदलें',
  'syncNewRecoveryKey': 'नई रिकवरी कुंजी',
  'syncSecuritySubtitle': 'आपका पासफ़्रेज़ वॉल्ट खोलता है। यदि आप पासफ़्रेज़ भूल जाते हैं या ऐप फिर से इंस्टॉल करते हैं तो 24-शब्दों की रिकवरी कुंजी सब कुछ बहाल कर सकती है। इसे ऑफ़लाइन सुरक्षित रखें।',
  'syncCurrentPassphrase': 'वर्तमान पासफ़्रेज़',
  'syncNewPassphrase': 'नया पासफ़्रेज़',
  'syncConfirmNewPassphrase': 'नया पासफ़्रेज़ पुष्टि करें',
  'syncAtLeast8Chars': 'कम से कम 8 अक्षर',
  'syncMustMatch': 'मेल खाना चाहिए',
  'syncPassphraseChanged': 'पासफ़्रेज़ बदला गया',
  'syncNewRecoveryKeyTitle': 'नई रिकवरी कुंजी — इसे सहेजें!',
  'syncSavedRecoveryKey': 'मैंने इसे सहेज लिया है',
  'syncDangerZoneTitle': 'खतरा क्षेत्र',
  'syncDangerZoneSubtitle': 'ये क्रियाएँ अपरिवर्तनीय हैं। क्लाउड डेटा हटाने से सिंक फ़ोल्डर से एन्क्रिप्टेड ब्लॉब हट जाते हैं। खाता हटाने से स्थानीय वॉल्ट भी मिट जाता है और वैकल्पिक रूप से सभी स्थानीय वित्तीय डेटा मिट सकते हैं।',
  'syncDeleteCloudData': 'क्लाउड डेटा हटाएँ',
  'syncDeleteAccount': 'खाता हटाएँ (DPDP)',
  'syncDeleteCloudDataConfirm': 'यह सिंक फ़ोल्डर से सभी एन्क्रिप्टेड सिंक डेटा हटा देता है। आपका स्थानीय वित्तीय डेटा प्रभावित नहीं होगा। सिंक अक्षम हो जाएगा। आप बाद में नया वॉल्ट सेट करके इसे फिर से सक्षम कर सकते हैं।',
  'syncCloudDataDeleted': 'क्लाउड डेटा हटाया गया। सिंक अक्षम।',
  'syncDeleteAccountConfirm1': 'यह क्लाउड डेटा और स्थानीय सिंक वॉल्ट दोनों हटाता है। वैकल्पिक रूप से, यह सभी स्थानीय वित्तीय डेटा (लेनदेन, खाते, ऋण, संपत्ति आदि) भी मिटा सकता है। यह DPDP अधिनियम का "भूलने का अधिकार" ऑपरेशन है।',
  'syncWipeLocalDataTitle': 'स्थानीय वित्तीय डेटा भी मिटाएँ?',
  'syncWipeLocalDataConfirm': 'यदि आप पुष्टि करते हैं, तो इस डिवाइस पर सब कुछ मिट जाएगा: लेनदेन, खाते, ऋण, संपत्ति, लक्ष्य आदि। इसे पूर्ववत नहीं किया जा सकता। स्थानीय डेटा रखने के लिए "नहीं" चुनें लेकिन सिंक/खाता हटाएँ।',
  'syncAccountDeletedAll': 'खाता हटाया गया। सभी डेटा मिट गया।',
  'syncAccountDeletedLocal': 'खाता हटाया गया। स्थानीय डेटा रखा गया।',
  'syncAreYouSure': 'क्या आप पूरी तरह आश्वस्त हैं?',
  'syncTypeDeleteToConfirm': 'पुष्टि करने के लिए "DELETE" टाइप करें।',
  'syncConfirm': 'पुष्टि करें',
  'syncDelete': 'DELETE',
  'syncChange': 'बदलें',
  'syncErrorDetails': 'त्रुटि: {error}',
  'syncChipNotSynced': 'सिंक नहीं हुआ',
  'syncFailedLabel': 'विफल',
  'syncChipSynced': 'सिंक हुआ',
  'syncChipIdle': 'निष्क्रिय',
  'syncChipLoading': 'लोड हो रहा है...',
  'syncSnapshotCreated': 'स्नैपशॉट बनाया गया: {file}',
  'syncActionFailed': 'विफल: {error}',
  'syncTransactionsCount': '{count} लेनदेन',
  'syncRestore': 'पुनर्स्थापित करें',
  'syncExportFile': 'फ़ाइल निर्यात करें',
  'syncDeleteAction': 'हटाएँ',
  'syncRestoredFromSnapshot': 'स्नैपशॉट से पुनर्स्थापित किया गया',
  'syncSaveSnapshot': 'स्नैपशॉट सहेजें',
  'syncSnapshotExported': 'स्नैपशॉट निर्यात किया गया',
  'syncExportCancelled': 'निर्यात रद्द किया गया',
  'syncSnapshotDeleted': 'स्नैपशॉट हटाया गया',
  'syncDeleteSnapshotTitle': 'स्नैपशॉट हटाएँ?',
  'syncDeleteSnapshotBody': 'इसे पूर्ववत नहीं किया जा सकता।',
  'syncThisDeviceSuffix': ' (यह डिवाइस)',
  'syncDeviceRevoked': 'डिवाइस रद्द किया गया',
  'syncKindDaily': 'दैनिक',
  'syncKindWeekly': 'साप्ताहिक',
  'syncKindMonthly': 'मासिक',
  'syncKindManual': 'मैनुअल',
  'syncPairTitle': 'इस डिवाइस को जोड़ें',
  'syncPairBody': 'क्या आपके पास दूसरे फ़ोन पर पहले से धन डायरी है? अपने पासफ़्रेज़ या 24-शब्दों की रिकवरी कुंजी से इस डिवाइस को उसी एन्क्रिप्टेड बैकअप से जोड़ें।',
  'syncPairButton': 'मौजूदा डिवाइस से जोड़ें',
  'syncPairFolderLabel': 'बैकअप फ़ोल्डर',
  'syncPairFolderHint': 'वह फ़ोल्डर चुनें जिसमें आपका एन्क्रिप्टेड बैकअप (vault.json) है',
  'syncPairFolderPick': 'फ़ोल्डर चुनें',
  'syncPairFolderPicked': 'फ़ोल्डर: {path}',
  'syncPairUseRecovery': 'इसके बजाय रिकवरी कुंजी का उपयोग करें',
  'syncPairUnlock': 'जोड़ें और सिंक करें',
  'syncPairSuccess': 'डिवाइस जुड़ गया! आपका डेटा लाया जा रहा है…',
  'syncPairFailed': 'जोड़ने में विफल: {error}',
  'syncPairErrNoVault': 'उस फ़ोल्डर में कोई एन्क्रिप्टेड बैकअप नहीं मिला। वह फ़ोल्डर चुनें जिसमें आपका vault.json है।',
  'syncPairFolderRequired': 'पहले बैकअप फ़ोल्डर चुनें।',
  'importPickerFailed': 'फ़ाइल पिकर नहीं खोल सके: {error}',
  'importReadFileFailed': 'वह फ़ाइल पढ़ नहीं सके: {error}',
  'importImportFailed': 'वे लेनदेन आयात नहीं कर सके: {error}',
  'importComplete': 'आयात पूरा',
  'importSnackImported': '{count} लेनदेन आयात किए',
  'importSnackNewCategories': '{count} नई श्रेणियाँ',
  'importSnackDuplicatesSkipped': '{count} डुप्लिकेट छोड़े गए',
  'importSnackAddedCount': '{count} लेनदेन जोड़े गए',
  'importSnackAddedCategories': '{count} श्रेणियाँ बनाई गईं',
  'importRemovedCount': '{count} आयातित लेनदेन हटाए गए।',
  'importUndoImport': 'आयात पूर्ववत करें',
  'importCustomSuffix': ' (कस्टम)',
  'importTapBrowse': 'फ़ोन ब्राउज़ करने के लिए टैप करें',
  'importTapDifferentFile': 'दूसरी फ़ाइल चुनने के लिए टैप करें',
  'importReading': 'आपका विवरण पढ़ रहे हैं…',
  'importReadyCount': '{count} लेनदेन तैयार',
  'importNothingToImport': 'आयात करने के लिए कुछ नहीं',
  'importAlreadyInApp': 'पहले से ऐप में है',
  'importSkippedCount': '{count} छोड़े गए',
  'importSkipDuplicates': 'डुप्लिकेट छोड़ें',
  'importSkipDuplicatesSubtitle':
      'पहले से मौजूद लेनदेन से मेल खाने वाली पंक्तियाँ नज़रअंदाज़ करें',
  'importOneTransaction': '1 लेनदेन आयात करें',
  'importNTransactions': '{count} लेनदेन आयात करें',
  'csvImportIntro':
      'CSV फ़ाइल से लेनदेन लाएँ। कॉलम अपने आप पहचाने जाते हैं '
      '(अलग डेबिट/क्रेडिट राशि सहित) या आप प्रीसेट चुन सकते हैं। '
      'कुछ भी अपलोड नहीं होता।',
  'csvImportPickerTitle': 'CSV विवरण चुनें',
  'csvImportReadCsvFailed': 'वह CSV पढ़ नहीं सके: {error}',
  'csvImportEmptyFile': 'वह फ़ाइल खाली है।',
  'csvImportChooseBeforeMap': 'कॉलम मैप करने से पहले CSV फ़ाइल चुनें।',
  'csvImportPresetLabel': 'CSV फ़ॉर्मेट प्रीसेट',
  'csvImportPresetHelper':
      'ऐसा प्रीसेट चुनें जो आपके CSV निर्यात फ़ॉर्मेट से मेल खाए',
  'csvImportAutoDetect': 'कॉलम अपने आप पहचानें',
  'csvImportEditMapping': 'कॉलम मैपिंग संपादित करें',
  'csvImportCustomiseColumns': 'कॉलम अनुकूलित करें',
  'csvImportChooseFile': 'CSV फ़ाइल चुनें',
  'csvImportRowsInFile': 'फ़ाइल में पंक्तियाँ',
  'csvImportRowsNeedFix': 'ठीक करने योग्य पंक्तियाँ',
  'csvImportNewCategories': 'नई श्रेणियाँ',
  'csvImportUnknownAccountRows': 'अज्ञात खाते वाली पंक्तियाँ',
  'csvImportFooter':
      'खाते और श्रेणियाँ नाम से मिलान की जाती हैं। अज्ञात खाते '
      'आपके पहले खाते पर आते हैं; अज्ञात श्रेणियाँ बनाई जाती हैं। '
      'राशियाँ फ़ाइल में लिखे अनुसार ही आयात होती हैं।',
  'pdfImportTitle': 'बैंक स्टेटमेंट आयात करें',
  'pdfImportIntro':
      'ऐप स्टेटमेंट की टेक्स्ट परत इसी फ़ोन पर पढ़ता है। कुछ भी '
      'अपलोड नहीं होता। स्कैन किए गए केवल-छवि PDF समर्थित नहीं हैं '
      '— उनके लिए अपने बैंक से CSV निर्यात करें।',
  'pdfImportPickerTitle': 'स्टेटमेंट PDF चुनें',
  'pdfImportCreateAccount':
      'स्टेटमेंट आयात करने से पहले कम से कम एक खाता बनाएँ।',
  'pdfImportPasswordRequired': 'इस PDF को पढ़ने के लिए पासवर्ड आवश्यक है।',
  'pdfImportReadFailed': 'वह स्टेटमेंट पढ़ नहीं सके: {error}',
  'pdfImportPasswordTitle': 'PDF पासवर्ड से सुरक्षित है',
  'pdfImportPasswordBody':
      'इस स्टेटमेंट को आयात करने के लिए कृपया PDF पासवर्ड दर्ज करें।',
  'pdfImportPasswordLabel': 'पासवर्ड',
  'pdfImportUnlock': 'अनलॉक करें',
  'pdfImportStatementAccount': 'स्टेटमेंट खाता',
  'pdfImportBankLayout': 'बैंक लेआउट',
  'pdfImportBankLayoutHelper':
      'ऐसा प्रीसेट चुनें जो आपके स्टेटमेंट फ़ॉर्मेट से मेल खाए',
  'pdfImportChooseFile': 'स्टेटमेंट PDF चुनें',
  'pdfImportRowsInStatement': 'स्टेटमेंट में पंक्तियाँ',
  'pdfImportRowsCouldNotRead': 'जो पंक्तियाँ पढ़ी नहीं जा सकीं',
  'pdfImportFooter':
      'राशियाँ, तारीख़ें और विवरण PDF से पढ़े जाते हैं और कुछ भी '
      'सहेजने से पहले ऊपर दिखाए जाते हैं। अज्ञात विवरण नोट के रूप '
      'में रहते हैं; आप उन्हें बाद में पुनर्वर्गीकृत कर सकते हैं।',
  'csvMappingTitle': 'कॉलम मैपिंग',
  'csvMappingIntro':
      'ऐप को बताएँ कि कौन सा कॉलम किस फ़ील्ड के लिए है, फिर '
      'मैपिंग सहेजें ताकि अगला आयात एक टैप में हो।',
  'csvMappingPresetName': 'प्रीसेट नाम',
  'csvMappingPresetNameHint': 'उदा. HDFC बचत CSV',
  'csvMappingFirstRowHeader': 'पहली पंक्ति हेडर है',
  'csvMappingFirstRowHeaderSub':
      'जब पहली पंक्ति में कॉलम नाम हों तो उसे छोड़ दें',
  'csvMappingTooFewColumns':
      'इस फ़ाइल में चार से कम कॉलम हैं, इसलिए इसे तारीख़, प्रकार, '
      'राशि और खाते से मैप नहीं किया जा सकता।',
  'csvMappingDateColumn': 'तारीख़ कॉलम',
  'csvMappingTypeColumn': 'प्रकार कॉलम',
  'csvMappingAmountColumn': 'राशि कॉलम',
  'csvMappingAccountColumn': 'खाता कॉलम',
  'csvMappingCategoryColumn': 'श्रेणी कॉलम',
  'csvMappingToAccountColumn': 'प्राप्ति खाता कॉलम (ट्रांसफ़र)',
  'csvMappingNoteColumn': 'नोट कॉलम',
  'csvMappingMerchantColumn': 'व्यापारी कॉलम',
  'csvMappingDateFormat': 'तारीख़ फ़ॉर्मेट',
  'csvMappingTypeNote':
      'प्रकार में Expense, Income या Transfer लिखा होना चाहिए। '
      'राशियाँ धनात्मक संख्याएँ होती हैं; प्रकार कॉलम दिशा तय करता है।',
  'csvMappingSavePreset': 'प्रीसेट सहेजें',
  'csvMappingDeletePreset': 'प्रीसेट हटाएँ',
  'csvMappingDeleteTitle': 'प्रीसेट हटाएँ?',
  'csvMappingDeleteBody': '“{name}” इस डिवाइस से हटा दिया जाएगा।',
  'csvMappingNone': 'कोई नहीं',
  'csvMappingColumnN': 'कॉलम {n}',
  'csvMappingSaveFailed': 'यह प्रीसेट सहेज नहीं सके: {error}',
  'csvMappingDeleteFailed': 'यह प्रीसेट हटा नहीं सके: {error}',
  'textImportTitle': 'भुगतान संदेश पेस्ट करें',
  'textImportSubtitle': 'संदेश आप चुनते हैं। इसे इसी फ़ोन पर पार्स किया जाता है।',
  'textImportHint':
      'उदा. Rs.500.00 debited from A/c XX1234 to VPA '
      'swiggy@ybl on 12-11-26',
  'textImportPasteTooltip': 'क्लिपबोर्ड से पेस्ट करें',
  'textImportPrivacy':
      'कुछ भी अपलोड नहीं होता। OTP, असफल भुगतान और प्रचार संदेश '
      'नज़रअंदाज़ किए जाते हैं।',
  'textImportClipboardEmpty': 'आपका क्लिपबोर्ड खाली है।',
  'textImportPasteFirst': 'पहले बैंक या UPI संदेश पेस्ट करें।',
  'textImportNoMatch':
      'कोई स्पष्ट डेबिट या क्रेडिट नहीं मिला। संदेश जाँचें और फिर '
      'कोशिश करें, या प्रविष्टि मैन्युअल रूप से जोड़ें।',
  'textImportPaste': 'पेस्ट करें',
  'textImportFind': 'लेनदेन खोजें',
  'textImportReviewAdd': 'समीक्षा करें और जोड़ें',
  'voiceTitle': 'वॉइस एंट्री',
  'voiceListening': 'सुन रहा है…',
  'voiceSpeakNow': 'अब बोलिए…',
  'voiceFinalResult': 'अंतिम परिणाम',
  'voiceKindExpense': 'खर्च',
  'voiceKindIncome': 'आय',
  'voiceKindTransfer': 'ट्रांसफ़र',
  'voiceCategoryLabel': 'श्रेणी',
  'voiceToAccountLabel': 'प्राप्ति खाता',
  'voiceNoteLabel': 'नोट',
  'voiceSpeechUnavailable':
      'वाक् पहचान उपलब्ध नहीं है। माइक्रोफ़ोन अनुमति जाँचें और '
      'भाषा पैक इंस्टॉल करें।',
  'voiceTrySaying': 'ऐसा कहकर देखें:',
  'voiceTapMicSay': 'माइक पर टैप करें और कहें:',
  'voiceTapToStop': 'रोकने के लिए टैप करें',
  'voiceTapToSpeak': 'बोलने के लिए टैप करें',
  'voiceEdit': 'संपादित करें',
  'voiceSaveAmount': '{amount} सहेजें',
  'voiceOpenQuickEntry': 'क्विक एंट्री में खोलें',
  'voiceNoAccount': 'पहले एक खाता जोड़ें',
  'voiceSecondAccount': 'ट्रांसफ़र के लिए दूसरा खाता जोड़ें',
  'voicePickCategory': 'कृपया पहले एक श्रेणी चुनें',
  'voiceSaved': '{kind} {amount} सहेजा गया',
  'csvInvalid':
      'यह फ़ाइल CSV के रूप में पढ़ी नहीं जा सकी। ऐप से स्टेटमेंट निर्यात '
      'करें और उस फ़ाइल को आज़माएँ।',
  'csvEmpty': 'CSV फ़ाइल खाली है।',
  'csvMissingColumns':
      'इस CSV में तारीख़, खाता और राशि का कॉलम चाहिए। ऐप के अपने CSV निर्यात, '
      'प्रीसेट का उपयोग करें, या कॉलम स्वयं मैप करें।',
  'csvNoAccounts':
      'लेनदेन आयात करने से पहले कम से कम एक खाता बनाएँ।',
  'pdfEmpty': 'वह फ़ाइल खाली है।',
  'pdfNotPdf': 'वह फ़ाइल PDF नहीं है।',
  'pdfNoText':
      'कोई चयन-योग्य टेक्स्ट नहीं मिला। अगर यह स्कैन किया गया PDF है, तो अपने '
      'बैंक से CSV निर्यात करें और उसे आयात करें।',
  'pdfFontEncoding':
      'यह स्टेटमेंट ऐसी फ़ॉन्ट एन्कोडिंग का उपयोग करता है जिसे ऐप अभी नहीं पढ़ '
      'सकता। अपने बैंक से CSV निर्यात करें और उसे आयात करें।',
  'pdfPassword':
      'यह PDF पासवर्ड से सुरक्षित है। इसे आयात करने के लिए कृपया पासवर्ड दें।',
  'pdfReadError': 'PDF पढ़ नहीं सके: {error}',
  'pdfNoAccount': 'इस स्टेटमेंट के लिए एक खाता चुनें।',
  'pdfNoRows':
      'इस स्टेटमेंट की पंक्तियों से कोई लेनदेन मेल नहीं खाया। अगर लेआउट असामान्य '
      'है, तो अपने बैंक से CSV निर्यात करें और उसे आयात करें।',
  'smsAccessNotGranted': 'SMS पहुँच नहीं दी गई।',
  'smsReadFailed': 'SMS पढ़ नहीं सके: {error}',
  'smsReadPermissionDenied':
      'SMS पहुँच की अनुमति नहीं है। भुगतान संदेश स्कैन करने के लिए इसे दें।',
  'smsReadUnsupported': 'इस बिल्ड में SMS कैप्चर उपलब्ध नहीं है।',
  'smsReadFailedCode': 'SMS पढ़ नहीं सके ({code})।',
  'smsScanWindow': 'स्कैन अवधि',
  'smsAllCaughtUp': 'सब कुछ देख लिया',
  'smsNoNewMessages':
      'पिछले {days} दिनों में कोई नया बैंक या UPI भुगतान संदेश नहीं मिला।',
  'smsImportMessageTitle': 'भुगतान संदेश आयात करें',
  'smsPasteOnlyBody':
      'बैंक या UPI संदेश कॉपी करें, फिर उसे यहाँ पेस्ट करें — या Messages या '
      'WhatsApp से सीधे Dhan Diary पर शेयर करें। ऐप केवल आपके चुने हुए संदेश को '
      'पढ़ता है, उसे इसी फ़ोन पर पार्स करता है, और सहेजने से पहले पुष्टि माँगता है।',
  'smsPasteMessage': 'संदेश पेस्ट करें',
  'smsNoPermissionRequested': 'इस बिल्ड में कोई SMS अनुमति नहीं माँगी जाती।',
  'smsAccessOffDrafts':
      'SMS पहुँच बंद है। ये सहेजे गए ड्राफ़्ट अभी भी इसी फ़ोन पर हैं।',
  'smsMessagesFoundOne': '{count} भुगतान संदेश मिला',
  'smsMessagesFoundMany': '{count} भुगतान संदेश मिले',
  'smsLastDaysParsed':
      'पिछले {days} दिन · डिवाइस पर पार्स और सहेजा गया · कुछ अपलोड नहीं',
  'smsReadOnlyBullet': 'केवल-पठन पहुँच — संदेश कभी भेजे या बदले नहीं जाते।',
  'smsBlockedPermissionHelp':
      'अगर आपने पहले अनुमति रोक दी थी, तो Android सेटिंग्स → ऐप्स → अनुमतियाँ '
      'में Dhan Diary के लिए SMS चालू करें।',
  'smsRequesting': 'अनुरोध किया जा रहा है…',
  'smsAllowAccess': 'SMS पहुँच की अनुमति दें',
  'smsRevokeAnytime': 'आप Android सेटिंग्स में कभी भी पहुँच हटा सकते हैं।',
  'smsSpent': 'खर्च',
  'smsReceived': 'प्राप्त',
  'smsSenderNotVerified':
      'प्रेषक पहचाना नहीं गया — कृपया इस संदेश की पुष्टि करें।',
  'smsSenderTrusted':
      'प्रेषक पर भरोसा कर लिया गया। आगे के संदेश सत्यापित किए जाएँगे।',
  'smsTrustSender': 'प्रेषक पर भरोसा करें',
  'smsTrustRemoved': 'प्रेषक पर भरोसा हटाया गया।',
  'smsRemoveTrust': 'भरोसा हटाएँ',
  'smsSenderBlocked':
      'प्रेषक ब्लॉक कर दिया गया। आगे के संदेश नज़रअंदाज़ किए जाएँगे।',
  'smsBlockSender': 'प्रेषक ब्लॉक करें',
  'smsSenderUnblocked': 'प्रेषक अनब्लॉक किया गया।',
  'smsUnblockSender': 'प्रेषक अनब्लॉक करें',
  'smsDismiss': 'हटाएँ',
  'smsAdd': 'जोड़ें',
  // Safe-to-spend breakdown sheet
  'breakdownTitle': 'सेफ-टू-स्पेंड विवरण',
  'breakdownExplain': 'इस महीने में {daysLeft} दिन बचे हैं ({monthLabel})। यहाँ दैनिक संख्या की गणना है:',
  'breakdownIncome': 'आय',
  'breakdownOpeningBalance': 'प्रारंभिक शेष',
  'breakdownSpent': 'अब तक खर्च',
  'breakdownCommitted': 'प्रतिबद्ध बहिर्वाह (EMI, कार्ड बकाया, रिमाइंडर)',
  'breakdownSavingsTarget': 'बचत लक्ष्य',
  'breakdownLeftToSpend': 'खर्च करने के लिए शेष',
  'breakdownPerDay': '{daysLeft} दिन बचे → /दिन',
  'belowZeroWarning': 'शून्य से नीचे — आपके पास जितना बचा है उससे अधिक खर्च कर रहे हैं।',
  'belowZeroAction': 'बजट की समीक्षा करें, विवेकाधीन खर्च घटाएँ, या आय जोड़ें।',
  // Manage categories & accounts
  'manageEntitiesTitle': 'श्रेणियाँ और खाते',
  'manageEntitiesSubtitle': 'श्रेणियाँ और खाते जोड़ें, संपादित करें या संग्रहीत करें',
  'manageCategoriesTab': 'श्रेणियाँ',
  'manageAccountsTab': 'खाते',
  'newCategoryTitle': 'नई श्रेणी',
  'editCategoryTitle': 'श्रेणी संपादित करें',
  'newAccountTitle': 'नया खाता',
  'editAccountTitle': 'खाता संपादित करें',
  'categoryKindLabel': 'प्रकार',
  'categoryKindExpense': 'खर्च',
  'categoryKindIncome': 'आय',
  'accountTypeLabel': 'खाते का प्रकार',
  'entityNameLabel': 'नाम',
  'entityNameRequired': 'इसे कोई नाम दें',
  'entityEmojiLabel': 'आइकन',
  'entityColorLabel': 'रंग',
  'entitySaveAction': 'सहेजें',
  'entityCreateAction': 'बनाएँ',
  'categoryCreated': 'श्रेणी जोड़ी गई',
  'categoryUpdated': 'श्रेणी अपडेट हुई',
  'accountCreated': 'खाता जोड़ा गया',
  'accountUpdated': 'खाता अपडेट हुआ',
  'archiveAction': 'संग्रह करें',
  'unarchiveAction': 'पुनर्स्थापित करें',
  'archivedBadge': 'संग्रहीत',
  'categoryArchived': 'श्रेणी संग्रहीत',
  'accountArchived': 'खाता संग्रहीत',
  'entityRestored': 'पुनर्स्थापित',
  'manageCategoriesEmpty':
      'अभी कोई श्रेणी नहीं। अपने खर्चों को व्यवस्थित करने के लिए एक जोड़ें।',
  'manageAccountsEmpty': 'अभी कोई खाता नहीं। जहाँ आपका पैसा है वह जोड़ें।',
  'accountTypeCash': 'नकद',
  'accountTypeBank': 'बैंक',
  'accountTypeUpi': 'यूपीआई',
  'accountTypeWallet': 'वॉलेट',
  'accountTypeCard': 'क्रेडिट कार्ड',
  'accountTypeOther': 'अन्य',
};

const _odia = <String, String>{
  'quickAddTooltip': 'ତୁରନ୍ତ ଯୋଡ଼ନ୍ତୁ (3 ଟ୍ୟାପ୍, ଦୀର୍ଘ ଦବାନ୍ତୁ ଭଏସ୍ ପାଇଁ)',
  'navHome': 'ହୋମ୍',
  'navTransactions': 'ଲେନଦେନ',
  'navBudgets': 'ବଜେଟ୍',
  'navLoans': 'ଋଣ',
  'navAssets': 'ସମ୍ପତ୍ତି',
  'navReports': 'ରିପୋର୍ଟ',
  'navGoals': 'ଲକ୍ଷ୍ୟଗୁଡିକ',
  'navCards': 'କାର୍ଡଗୁଡିକ',
  'transactionsTitle': 'ସମସ୍ତ ଏଣ୍ଟ୍ରି',
  'loadMore': 'ଅଧିକ ଲୋଡ୍ କରନ୍ତୁ',
  'monthly': 'ମାସିକ',
  'yearly': 'ବାର୍ଷିକ',
  'allYears': 'ସବୁ ବର୍ଷ',
  'clearFilters': 'ଫିଲ୍ଟର ସାଫ୍ କରନ୍ତୁ',
  'pdf': 'PDF',
  'csv': 'CSV',
  'range': 'ଶ୍ରେଣୀ',
  'exportMonth': 'ମାସ',
  'exportYear': 'ବର୍ଷ',
  'exportEverything': 'ସବୁ କିଛି',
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
  'safeToSpend': 'ଖର୍ଚ୍ଚ କରିବାକୁ ସୁରକ୍ଷିତ',
  'welcomeBack': 'ପୁଣି ସ୍ୱାଗତ',
  'seeAll': 'ସବୁ ଦେଖନ୍ତୁ',
  'savings': 'ସଞ୍ଚୟ',
  'budgetLeft': 'ବଜେଟ ବାକି',
  'perDay': '/ଦିନ',
  'daysLeft': '{days, plural, one{{days} ଦିନ ବାକି} other{{days} ଦିନ ବାକି}}',
  'addExpense': 'ଖର୍ଚ୍ଚ ଯୋଡ଼ନ୍ତୁ',
  'addIncome': 'ଆୟ ଯୋଡ଼ନ୍ତୁ',
  'scanSms': 'SMS ସ୍କାନ୍ କରନ୍ତୁ',
  'importSms': 'SMS ଇମ୍ପୋର୍ଟ କରନ୍ତୁ',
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
  'saveFailed': 'ସେବ ବାହେଲ ନहीं',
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
  'taxPackTitle': 'ଟ୍ୟାକ୍ସ ପ୍ୟାକ୍ ଏକ୍ସପୋର୍ଟ',
  'taxPackExport': 'ଟ୍ୟାକ୍ସ ପ୍ୟାକ୍ ଏକ୍ସପୋର୍ଟ',
  'taxPackDeductionsSection': 'ଟ୍ୟାକ୍ସ ପ୍ୟାକ୍ ଛାଡ଼',
  'taxPackSection80c': 'ଧାରା 80C',
  'taxPackSection80d': 'ଧାରା 80D',
  'taxPackSection24b': 'ଧାରା 24(b)',
  'taxPackTotalDeductions': 'ମୋଟ ଛାଡ଼',
  'taxPackExportSuccess': 'ଟ୍ୟାକ୍ସ ପ୍ୟାକ୍ ସଫଳତାର ସହ ଏକ୍ସପୋର୍ଟ ହେଲା',
  'taxPackError': 'ଟ୍ୟାକ୍ସ ପ୍ୟାକ୍ ଏକ୍ସପୋର୍ଟ ତ୍ରୁଟି',
  // Gold Tracker
  'goldTracker': 'ସୁନା ଟ୍ରାକର୍',
  'goldSummaryTitle': 'ସୁନା ସାରାଂଶ',
  'goldPurity': 'ଶୁଦ୍ଧତା',
  'goldRate': '24K ହାର',
  'goldUpdated': '{date} ରେ ଅପଡେଟ୍ ହୋଇଛି',
  'goldReturn': 'ରିଟର୍ଣ୍ଣ',
  'goldHoldings': 'ସୁନା ହୋଲ୍ଡିଂସ',
  'noGoldHoldingsTitle': 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ସୁନା ହୋଲ୍ଡିଂ ନାହିଁ',
  'noGoldHoldingsMessage':
      'ଆପଣଙ୍କର ସୁନା ଅଳଙ୍କାର, ମୁଦ୍ରା ଏବଂ ବାର୍ ଟ୍ରାକ୍ କରନ୍ତୁ। ଆପଣ ସେଟ୍ କରିଥିବା 24K ହାରରୁ ମୂଲ୍ୟ ଗଣନା କରାଯାଏ — ଆପ୍ ସମ୍ପୂର୍ଣ୍ଣ ଅଫଲାଇନରେ କାମ କରେ।',
  'goldPricePerGramLabel': 'ଗ୍ରାମ ପ୍ରତି ମୂଲ୍ୟ (24K)',
  'goldRateStaleManual': 'ଆପଣ ହାର ସେଟ୍ ନକରିବା ପର୍ଯ୍ୟନ୍ତ ₹6,500/ଗ୍ରାମ ବ୍ୟବହାର କରାଯାଉଛି।',
  'goldRateStaleHours': 'ଆପଣଙ୍କର ସେଭ୍ ହୋଇଥିବା ହାର {hours} ଘଣ୍ଟାରୁ ଅଧିକ ପୁରୁଣା।',
  'rateStaleHours': '{hours} ଘଣ୍ଟା ପୁରୁଣା',
  'rateFreshHours': '{hours} ଘଣ୍ଟା ପୁରୁଣା',
  'rateNeverSet': 'କୌଣସି ସେଟ୍ କରାଗଲା ନାହିଁ',
  'setTodaysRate': 'ଆଜିର ହାର ସେଟ୍ କରନ୍ତୁ',
  'enterRateGreaterThanZero': 'ଶୂନ୍ୟରୁ ଅଧିକ ହାର ଦିଅନ୍ତୁ',
  'goldRateUpdated': 'ସୁନା ହାର ଅପଡେଟ୍ ହୋଇଛି',
  'cannotFetchLiveBullionRates': 'ଲାଇଭ୍ ବୁଲିଅନ୍ ହାର ସଂଗ୍ରହ କରିପାରିବେ ନାହିଁ — ଆପଣ ଏହାକୁ ପରିବର୍ତ୍ତନ ନକରିବା ପର୍ଯ୍ୟନ୍ତ ଏହି ମୂଲ୍ୟ ସମସ୍ତ ସୁନା ମୂଲ୍ୟାୟନକୁ ପରିଚାଳିତ କରେ।',
  'portfolioValue': 'ପୋର୍ଟଫୋଲିଓ ମୂଲ୍ୟ',
  'totalInvested': 'କୁଳ ନିବେଶ',
  'gainLoss': 'ଲାଭ / କ୍ଷତି',
  'returnLabel': 'ରିଟର୍ଣ୍ଣ',
  'xirr': 'XIRR',
  'pnl': 'ଲାଭ ଏବଂ କ୍ଷତି',
  'soldHoldings': 'ବିକ୍ରି ହୋଇଥିବା ହୋଲ୍ଡିଂସ',
  'itemsCount': '{count} {items}',
  'soldFor': 'ଏତିକିରେ ବିକ୍ରି ହେଲା',
  'salePricePerGramLabel': 'ବିକ୍ରୟ ମୂଲ୍ୟ ପ୍ରତି ଗ୍ରାମ (₹)',
  'holdingDeleted': 'ହୋଲ୍ଡିଂ ଡିଲିଟ୍ ହୋଇଛି',
  // Gold Editor
  'editGoldHolding': 'ସୁନା ହୋଲ୍ଡିଂ ସଂଶୋଧନ କରନ୍ତୁ',
  'addGoldHolding': 'ସୁନା ହୋଲ୍ଡିଂ ଯୋଡ଼ନ୍ତୁ',
  'weightGrams': 'ଓଜନ (ଗ୍ରାମ)',
  'weightHint': 'ଯେପରିକି, 10.5',
  'enterValidWeight': 'ସଠିକ୍ ଓଜନ ଦିଅନ୍ତୁ',
  'purchasePricePerGram': 'କିଣା ମୂଲ୍ୟ ପ୍ରତି ଗ୍ରାମ (₹)',
  'purchasePriceHint': 'ଆପଣ ଗ୍ରାମ ପ୍ରତି ଦେଇଥିବା ହାର',
  'enterValidPrice': 'ସଠିକ୍ ମୂଲ୍ୟ ଦିଅନ୍ତୁ',
  'makingChargesLabel': 'ଗଢ଼ା / ଅପଚୟ ଚାର୍ଜ (₹)',
  'makingChargesHint': 'ମୋଟ ଦିଆଯାଇଥିବା ଚାର୍ଜ (ଗ୍ରାମ ପ୍ରତି ନୁହେଁ)',
  'vendorJeweller': 'ବିକ୍ରେତା / ସୁନା ଦୋକାନୀ',
  'vendorHint': 'ଯେପରିକି, ତନିସ୍କ, MMTC-PAMP',
  'notesHintGold': 'ଯେପରିକି, ବାହାଘର ହାର, 5 ଗ୍ରାମ ମୁଦ୍ରା',
  'preview': 'ପୂର୍ବାବଲୋକନ',
  'goldValueCalc': 'ସୁନା ମୂଲ୍ୟ ({grams} ଗ୍ରାମ × ₹{price})',
  'makingCharges': 'ଗଢ଼ା ଚାର୍ଜ',
  'purityAdjustedRate': 'ଶୁଦ୍ଧତା-ସମାୟୋଜିତ ହାର: 24K ହାରର {percent}%',
  'holdingUpdated': 'ହୋଲ୍ଡିଂ ଅପଡେଟ୍ ହୋଇଛି',
  'holdingAdded': 'ହୋଲ୍ଡିଂ ଯୋଡ଼ାଯାଇଛି',
  // Wealth Hub
  'totalAssets': 'ମୋଟ ସମ୍ପତ୍ତି',
  'overviewTab': 'ଓବିକ୍ଷଣ',
  'netWorthTab': 'ନେଟ୍ ବୋର୍ଣ',
  'howTotalAssetsCalculated': 'ମୋଟ ସମ୍ପତ୍ତି କିପରି ଗଣନା କରାଯାଏ',
  'navWealth': 'ସୁମିତ',
  'wealthTitle': 'ସୁମିତ',
  'totalAssetsFormula':
      'ମୋଟ ସମ୍ପତ୍ତି = ନଗଦ ଏବଂ ବ୍ୟାଙ୍କ ବାଲାନ୍ସ + ସୁନା (ଗ୍ରାମ × ହାର × ଶୁଦ୍ଧତା) + "ନେଟ୍ ବୈଭବରେ ଅନ୍ତର୍ଭୁକ୍ତ କରନ୍ତୁ" ଭାବରେ ଚିହ୍ନିତ ପ୍ରତ୍ୟେକ ହୋଲ୍ଡିଂ।\n\nXIRR ବାର୍ଷିକ ହାର r ପାଇଁ ନିମ୍ନଲିଖିତ କ୍ୟାଶ୍-ଫ୍ଲୋ ସମୀକରଣକୁ ସମାଧାନ କରେ:\nΣ CFₜ / (1 + r)^(daysₜ/365) = 0',
  'goldPurityNote':
      'ସୁନାର ଶୁଦ୍ଧତା 22K = 91.6%, 18K = 75%, 24K = 99.9% ଭାବରେ ପ୍ରୟୋଗ କରାଯାଏ।',
  'holdingsCounted': 'ଗଣନା କରାଯାଇଥିବା ହୋଲ୍ଡିଂସ',
  'addAsset': 'ସମ୍ପତ୍ତି ଯୋଡ଼ନ୍ତୁ',
  'addHolding': 'ହୋଲ୍ଡିଂ ଯୋଡ଼ନ୍ତୁ',
  'holdingsTab': 'ହୋଲ୍ଡିଂସ',
  'goalsTab': 'ଲକ୍ଷ୍ୟ',
  'goalAchievedTitle': 'ଲକ୍ଷ୍ୟ ପୂରଣ ହେଲା!',
  'setGoldRate': 'ସୁନା ହାର ସେଟ୍ କରନ୍ତୁ',
  'couldNotLoadHoldings': 'ହୋଲ୍ଡିଂସ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ',
  'error': 'ତ୍ରୁଟି',
  'add': 'ଯୋଡ଼ନ୍ତୁ',
  'allocation': 'ଆଲୋକେସନ',
  'groups': 'ସମୂହ',
  'topMovers': 'ଟପ୍ ମୁଭର୍ସ',
  'notUpdated': 'ଅପଡେଟ୍ ହୋଇନାହିଁ',
  'wealthHubEmptyTitle': 'ଆପଣଙ୍କର ଧନ, ଗୋଟିଏ ସ୍ଥାନରେ',
  'wealthHubEmptyMessage':
      'ଫିକ୍ସଡ୍ ଡିପୋଜିଟ୍, ଷ୍ଟକ୍, ମ୍ୟୁଚୁଆଲ୍ ଫଣ୍ଡ୍, PPF, ସମ୍ପତ୍ତି — ଆପଣଙ୍କ ପାଖରେ ଥିବା ସବୁକିଛି ଯୋଡ଼ନ୍ତୁ। ନେଟ୍ ବୈଭବ ଆପେ ଆପେ ଅପଡେଟ୍ ହୁଏ।',
  'holdingsCount': '{count} ହୋଲ୍ଡିଂସ',
  'assetGroupGoldSilver': 'ସୁନା ଏବଂ ରୂପା',
  'assetGroupDeposits': 'ଡିପୋଜିଟ୍',
  'assetGroupMarket': 'ମାର୍କେଟ୍',
  'assetGroupSmallSavings': 'କ୍ଷୁଦ୍ର ସଞ୍ଚୟ',
  'assetGroupOther': 'ଅନ୍ୟାନ୍ୟ',
  'assetGroupCashBank': 'ନଗଦ ଏବଂ ବ୍ୟାଙ୍କ',
  'editHolding': 'ହୋଲ୍ଡିଂ ସମ୍ପାଦନ କରନ୍ତୁ',
  'markAsSold': 'ବିକ୍ରୀ ହୋଇଛି ଭାବରେ ଚିହ୍ନିତ କରନ୍ତୁ',
  'deleteHolding': 'ହୋଲ୍ଡିଂ ମୁସିବା',
  'confirmDeleteHolding': 'ହୋଲ୍ଡିଂ ମୁସିବା?',
  'confirmDeleteHoldingBody': 'ଏହା ହୋଲ୍ଡିଂକୁ ସ୍ଥାୟୀଭାବରେ ମୁସିଦେବ।',
  'confirmMarkSold': 'ବିକ୍ରୀ ହୋଇଛି ଭାବରେ ଚିହ୍ନିତ କରିବା?',
  'confirmMarkSoldBody': 'ଏହା ଏସେଟକୁ ବିକ୍ରୀ ଇତିହାସରେ ନେବ।',
  // Asset Editor
  'assetName': 'ନାମ',
  'assetNameHint': 'ଉଦାହରଣ: {type} ଏସବିଆଇରେ',
  'invested': 'ବିନିଯୋଗ କରାଯାଇଛି',
  'currentValue': 'ବର୍ତ୍ତମାନ ମୂଲ୍ୟ',
  'startDate': 'ଆରମ୍ଭ',
  'maturityDate': 'ପରିପକ୍ୱତା',
  'returnPct': 'ପ୍ରତିଫଳ % ବାର୍ଷିକ',
  'tenureMonths': 'ଅବଧି (ମାସ)',
  'monthlyInstallment': 'ମାସିକ କିସ୍ତି',
  'units': 'ଯୁନିଟ୍ସ / ପରିମାଣ (ବିକଳ୍ପକ)',
  'notes': 'ନୋଟ୍ସ (ବିକଳ୍ପକ)',
  'notesHint': 'ବ୍ୟାଙ୍କ, ଫୋଲିଓ, ଲକର, ଯିଏ ଉପଯୋଗୀ',
  'includeInNetWorth': 'ନେଟ ବୈଭବରେ ସମାମେଲ କରନ୍ତୁ',
  'maturityReminder': 'ପରିପକ୍ୱତା / ନବୀକରଣରେ ସ୍ମରଣ କରନ୍ତୁ',
  'liveCalculation': 'ଲାଇଭ ଗଣନା',
  'useCalculated': 'ଗଣିତ କରାଯାଇଥିବା ବ୍ୟବହାର କରନ୍ତୁ {amount}',
  // Asset Detail
  'assetDetailTitle': 'ଏସେଟ',
  'valueGain': 'ମୂଲ୍ୟ / ଲାଭ',
  'infoRows': 'ସୂଚନା',
  // Net Worth
  'netWorthTitle': 'ନେଟ ବୈଭବ',
  'netWorthChange': 'ଗତ ମାସ ସହିତ ତୁଳନାରେ ପରିବର୍ତ୍ତନ',
  'netWorthPreset': 'ପ୍ରିସେଟ',
  'netWorthLiquid': 'ଲିକ୍ୱିଡ',
  'netWorthTotal': 'ମୋଟ',
  'netWorthCustom': 'କଷ୍ଟମ',
  'netWorthCustomise': 'କଷ୍ଟମାଇଜ୍ କରନ୍ତୁ',
  'netWorthDebtToAsset': 'ଋଣ-ପରିସମ୍ପତ୍ତି ଅନୁପାତ',
  'netWorthLiquidRatio': 'ଲିକ୍ୱିଡ ଅନୁପାତ',
  'netWorthBreakdown': 'ବ୍ରେକଡାଉନ',
  'netWorthTrend': 'ଟ୍ରେଣ୍ଡ',
  'netWorthTimeframe1M': '1M',
  'netWorthTimeframe6M': '6M',
  'netWorthTimeframe1Y': '1Y',
  'netWorthTimeframeAll': 'ସବୁ',
  // Goals
  'goalsTitle': 'ଲକ୍ଷ୍ୟ',
  'newGoal': 'ନୂତନ ଲକ୍ଷ୍ୟ',
  'createCustomGoal': 'କଷ୍ଟମ ଲକ୍ଷ୍ୟ ସୃଷ୍ଟି କରନ୍ତୁ',
  'goalTemplates': 'ଟେମ୍ପଲେଟ୍ସ',
  'goalName': 'ଆପଣ କିପାଇଁ ସଂରକ୍ଷଣ କରୁଛନ୍ତି?',
  'goalTargetAmount': 'ଲକ୍ଷ୍ୟ ରାଶି',
  'goalDeadline': 'କେତେବେଳେ ପର୍ଯ୍ୟନ୍ତ, କେତେ ପ୍ରତିଫଳରେ?',
  'goalReturn': 'ଅପେକ୍ଷିତ ପ୍ରତିଫଳ % ବାର୍ଷିକ',
  'goalInflation': 'ମୂଲ୍ୟବୃଦ୍ଧି % ବାର୍ଷିକ',
  'goalMonthly': 'ମାସିକ ଅଂଶଦାନ',
  'goalReview': 'ସମୀକ୍ଷା',
  'goalProgress': 'ପ୍ରଗତି',
  'goalStatusOnTrack': 'ପଥରେ',
  'goalStatusSlightlyBehind': 'ଥୋଡ଼ା ପଛରେ',
  'goalStatusBehind': 'ପଛରେ',
  'goalStatusAchieved': 'ପ୍ରାପ୍ତ',
  'goalMonthlyNeeded': 'ମାସିକ ଆବଶ୍ୟକ',
  'goalEta': 'ଅନୁମାନିତ ସମୟ',
  'goalAddMoney': 'ଟଙ୍କା ଯୋଡ଼ନ୍ତୁ',
  'goalWithdraw': 'ଉଦ୍ଧାର କରନ୍ତୁ',
  'goalPause': 'ବିରତି ଦିଅନ୍ତୁ',
  'goalAchieve': 'ପ୍ରାପ୍ତ କରନ୍ତୁ',
  'goalHistory': 'ଇତିହାସ',
  'goalMilestone25': '25% ମିଳର୍କାର ପ୍ରାପ୍ତ!',
  'goalMilestone50': '50% ମିଳର୍କାର ପ୍ରାପ୍ତ!',
  'goalMilestone75': '75% ମିଳର୍କାର ପ୍ରାପ୍ତ!',
  'goalMilestone100': 'ଲକ୍ଷ୍ୟ ପ୍ରାପ୍ତ! 🎉',
  'goalStreakDays': '{days} ଦିନର ଷ୍ଟ୍ରିକ୍',
  'goalStreakToday': 'ଆଜି ଯୋଗଦାନ କଲେ',
  'goalBestStreak': 'ସର୍ବୋତ୍ତମ {days} ଦିନ',
  // Profile
  'profileTitle': 'ପ୍ରୋଫାଇଲ',
  'unsavedChanges': 'ଅସେଭ୍ ବଦଳାବ',
  'unsavedChangesBody':
      'ଆପଣଙ୍କର ଅସେଭ୍ ବଦଳାବ ଅଛି। କି ଆପଣ ନିଶ୍ଚିତ ଛାଡିବାକୁ ଚାହୁଁଛନ୍ତି?',
  'stay': 'ରହନ୍ତୁ',
  'leaveAnyway': 'ଯଦିଓ ଛାଡିବା',
  'saveChanges': 'ବଦଳାବ ସେଭ୍ କରନ୍ତୁ',
  'chooseFromGallery': 'ଗ୍ୟାଲରିରୁ ବାଛନ୍ତୁ',
  'takePhoto': 'ଫୋଟୋ ନେବା',
  'removePhoto': 'ଫୋଟୋ ମୁସିବା',
  'clearEmoji': 'ଇମୋଜି ମୁସିବା',
  'pickEmoji': 'ଇମୋଜି ବାଛନ୍ତୁ',
  'pickColor': 'ରଙ୍ଗ ବାଛନ୍ତୁ',
  'nickname': 'ଉପନାମ',
  'tagline': 'ଟ୍ୟାଗଲାଇନ',
  'dateOfBirth': 'ଜନ୍ମ ତାରିଖ',
  'occupation': 'ବ୍ୟବସାୟ',
  'city': 'ଶହର',
  'phone': 'ଫୋନ',
  'email': 'ଇମେଲ୍',
  'riskProfile': 'ଜୋଖିମ ପ୍ରୋଫାଇଲ',
  'riskConservative': 'ସଂରକ୍ଷଣାତ୍ମକ',
  'riskBalanced': 'ସମତୋଳିତ',
  'riskAggressive': 'ଆକ୍ରାମକ',
  'emergencyFundMonths': 'ଆପତକାଳୀନ ନିଧି (ମାସ)',
  'savingsTargetPct': 'ସଂରକ୍ଷଣ ଲକ୍ଷ୍ୟ (ଆୟର %)',
  'dependents': 'ଆଶ୍ରିତ',
  'businessMode': 'ବ୍ୟବସାୟ ମୋଡ୍',
  'currency': 'ମୁଦ୍ରା',
  'incomeDay': 'ଆୟ ଦିନ',
  'moneyProfile': 'ମନି ପ୍ରୋଫାଇଲ',
  'insights': 'ଇନସାଇଟ୍ସ',
  'healthScore': 'ହେଲ୍ଥ ସ୍କୋର',
  'streaksBadges': 'ସ୍ଟ୍ରିକ୍ସ ଏବଂ ବେଜ',
  'currentStreak': '{days} ଦିନ ଲଗିନ ସ୍ଟ୍ରିକ',
  'longestStreak': '{days} ଦିନ ସବଠାରୁ ଦୀର୍ଘ ସ୍ଟ୍ରିକ',
  'totalActiveDays': '{days} ମୋଟ ସକ୍ରିୟ ଦିନ',
  'preferences': 'ପସନ୍ଦ',
  'language': 'ଭାଷା',
  'theme': 'ଥିମ୍',
  'accentColor': 'ଏକ୍ସେଣ୍ଟ ରଙ୍ଗ',
  'appLock': 'ଆପ୍ ଲକ୍',
  'privacyMode': 'ଗୋପନୀୟତା ମୋଡ୍',
  'notifications': 'ସୂଚନା',
  'backup': 'ବ୍ୟାକଅପ',
  'dataActions': 'ଡେଟା କାର୍ଯ୍ୟ',
  'exportData': 'ଡେଟା ଏକ୍ସପୋର୍ଟ କରନ୍ତୁ',
  'exportCsv': 'CSV ଏକ୍ସପୋର୍ଟ କରନ୍ତୁ',
  'exportPdf': 'PDF ଏକ୍ସପୋର୍ଟ କରନ୍ତୁ',
  'importData': 'ଡେଟା ଇମ୍ପୋର୍ଟ କରନ୍ତୁ',
  'importCsv': 'CSV ରୁ ଇମ୍ପୋର୍ଟ କରନ୍ତୁ',
  'importPdf': 'ବ୍ୟାଙ୍କ ଷ୍ଟେଟମେଣ୍ଟ ଇମ୍ପୋର୍ଟ କରନ୍ତୁ (PDF)',
  'backupNow': 'ବର୍ତ୍ତମାନ ବ୍ୟାକଅପ କରନ୍ତୁ',
  'backupLocal': 'ଲୋକାଲ ଫାଇଲରେ ବ୍ୟାକଅପ କରନ୍ତୁ',
  'deleteAllData': 'ସବୁ ଡେଟା ମୁସିବା',
  'deleteAllDataConfirm': 'ସବୁ ଡେଟା ମୁସିବା?',
  'deleteAllDataBody':
      'ଏହି ଡିଭାଇସରେ ସବୁକିଛି ସ୍ଥାୟୀଭାବରେ ମେଟାଇଦିବ। ଏହାକୁ ପୂର୍ବବତ୍ କରିପାରିବା ସମ୍ଭବ ନୁହେଁ।',
  'deleteEverything': 'ସବୁକିଛି ମୁସିବା',
  'all': 'ସମସ୍ତ',
  'entry': 'ଏଣ୍ଟ୍ରି',
  'entries': 'ଏଣ୍ଟ୍ରି',
  'accounts': 'ଖାତା',
  'allAccounts': 'ସମସ୍ତ ଖାତା',
  'txFilters': 'ଏଣ୍ଟ୍ରି ଫିଲ୍ଟର କରନ୍ତୁ',
  // Replaced: 'clearFilters': 'ଫିଲ୍ଟର ହଟାନ୍ତୁ',
  'customRangeHint': 'ଆରମ୍ଭ ଓ ଶେଷ ତାରିଖ ବାଛନ୍ତୁ',
  'noEntriesFor': 'କୋଣସି ଏଣ୍ଟ୍ରି ନାହିଁ:',
  'showAllTime': 'ସମସ୍ତ ସମୟ ଦେଖାନ୍ତୁ',
  'entriesInAllTime': 'ଏଣ୍ଟ୍ରି ସମସ୍ତ ସମୟରେ',
  'latestEntry': 'ସର୍ବଶେଷ',
  'nothingHereYet': 'ଏଠାରେ କିଛି ନାହିଁ',
  'nothingHereYetMessage':
      'ଆପଣ କରିଥିବା ପ୍ରତ୍ୟେକ ଏଣ୍ଟ୍ରି ଏହି ତାଲିକାରେ ଦେଖାଯିବ — ସର୍ବନୂତନ ପ୍ରଥମେ।',
  'periodToday': 'ଆଜି',
  'periodYesterday': 'ଗତକାଲି',
  'periodThisWeek': 'ଏହି ସପ୍ତାହ',
  'periodLastWeek': 'ଗତ ସପ୍ତାହ',
  'periodLast7Days': 'ଗତ 7 ଦିନ',
  'periodLast30Days': 'ଗତ 30 ଦିନ',
  'periodThisMonth': 'ଏହି ମାସ',
  'periodLastMonth': 'ଗତ ମାସ',
  'periodThisQuarter': 'ଏହି ତ୍ରୈମାସ',
  'periodCurrentFy': 'ଚାଲୁ ଆର୍ଥିକ ବର୍ଷ (ଏପ୍ରିଲ–ମାର୍ଚ୍ଚ)',
  'periodLastFy': 'ଗତ ଆର୍ଥିକ ବର୍ଷ',
  'periodThisYear': 'ଏହି ବର୍ଷ',
  'periodAllTime': 'ସମସ୍ତ ସମୟ',
  'periodCustom': 'କଷ୍ଟମ ଅବଧି',
  'undo': 'ପୂର୍ବବତ୍ କରନ୍ତୁ',
  'loanDeleteTooltip': 'ଋଣ ଡିଲିଟ୍ କରନ୍ତୁ',
  'loanDeleteTitle': '{name} ଡିଲିଟ୍ କରିବେ?',
  'loanDeleteIntro': 'ଏହା ହଟାଯିବ:',
  'loanDeleteItemSchedule': 'ଋଣ ଏବଂ ଏହାର ପରିଶୋଧନ ଅନୁସୂଚୀ',
  'loanDeleteItemScheduleIncomplete':
      'ଋଣ ଏବଂ ଏହାର ଭାଙ୍ଗିଯାଇଥିବା (ଖାଲି) ଅନୁସୂଚୀ',
  'loanDeleteItemReminders': '{count} ରିମାଇଣ୍ଡର - ନିର୍ଧାରିତ ଆଲାର୍ମ ବାତିଲ୍',
  'loanDeleteItemAttachments':
      '{count} ଏନକ୍ରିପ୍ଟେଡ୍ ଦସ୍ତାବିଜ କପି - ଫାଇଲ ଏହି ଡିଭାଇସରୁ ଡିଲିଟ୍ ହେବ',
  'loanDeleteItemCharges': '{count} ପ୍ରିପେମେଣ୍ଟ / ଚାର୍ଜ ରେକର୍ଡ',
  'loanDeleteKeepEmi': 'Transactions ରେ ରେକର୍ଡ ହୋଇଥିବା EMI ଖର୍ଚ୍ଚ ରଖନ୍ତୁ',
  'loanDeleteKeepEmiHint': 'ସୁପାରିଶ - ଆପଣଙ୍କ ଖର୍ଚ୍ଚ ଇତିହାସ ସଠିକ୍ ରହେ',
  'loanDeleteRemoveEmi': 'ସେଗୁଡ଼ିକୁ ମଧ୍ୟ ଡିଲିଟ୍ କରନ୍ତୁ',
  'loanDeleteRemoveEmiHint': '{count} ସମ୍ପୃକ୍ତ ଲେନଦେନ ଡିଲିଟ୍ ହେବ',
  'loanDeleteConfirm': 'ଋଣ ଡିଲିଟ୍ କରନ୍ତୁ',
  'loanDeleteFailed': 'ଋଣ ଡିଲିଟ୍ ହୋଇପାରିଲା ନାହିଁ',
  'markPaid': 'ଚୁଇଛି',
  'loanDeleteCopyDiagnostics': 'ଡାଇଗ୍ନୋଷ୍ଟିକ୍ସ କପି କରନ୍ତୁ',
  'loanDeleteErrorCopied': 'ଡାଇଗ୍ନୋଷ୍ଟିକ୍ସ କପି ହେଲା',
  'loanAlreadyDeleted': 'ଏହି ଋଣ ପୂର୍ବରୁ ଡିଲିଟ୍ ହୋଇଛି',
  'loanDeleted': '{name} ଡିଲିଟ୍ ହେଲା',
  'loanRestored': '{name} ପୁନଃସ୍ଥାପିତ ହେଲା',
  'loanRestoreFailed': 'ଋଣ ପୁନଃସ୍ଥାପନ ହୋଇପାରିଲା ନାହିଁ',
  'loanScheduleIncomplete': 'ଅନୁସୂଚୀ ଅସମ୍ପୂର୍ଣ୍ଣ',
  'loanAllEmisPaid': 'ସମସ୍ତ EMI ପରିଶୋଧ ହୋଇଛି',
  'loanOverdue': 'ବିଳମ୍ବିତ',
  'loanDueToday': 'ଆଜି ଦେୟ',
  'loanNextEmi': 'ପରବର୍ତ୍ତୀ EMI',
  'loanIncompleteFix': 'ଏହି ଋଣ ଅସମ୍ପୂର୍ଣ୍ଣ - ଠିକ୍ କରନ୍ତୁ',
  'loanIncompleteHint':
      'ଏହାର EMI ଅନୁସୂଚୀ ନାହିଁ କିମ୍ବା ଅସମ୍ପୂର୍ଣ୍ଣ। ପୁନଃ ତିଆରି ପାଇଁ ବିବରଣୀ ଠିକ୍ କରନ୍ତୁ।',
  'loanIncompleteEmiWarning':
      '{count} ଋଣର ଅନୁସୂଚୀ ନାହିଁ - ମାସିକ ଭୁଗତାନରେ ସେମାନଙ୍କ ସଞ୍ଚିତ EMI ଯୋଡ଼ାଯାଇଛି',
  'loanPayoffToday': 'ଆଜି ସମ୍ପୂର୍ଣ୍ଣ ପରିଶୋଧ',
  'loanAccruedInterest': 'ସଞ୍ଚିତ ସୁଧ',
  'loanForeclosureCharges': 'ଫୋରକ୍ଲୋଜର ଚାର୍ଜ (GST ସହିତ)',
  'loanMoreOptions': 'ଅଧିକ ବିକଳ୍ପ',
  'editLoan': 'ଋଣ ସମ୍ପାଦନ କରନ୍ତୁ',
  'howCalculated': 'ଏହା କିପରି ଗଣିତ ହୋଇଛି',
  'addToReminder': 'ରିମାଇଣ୍ଡରରେ ଯୋଡ଼ନ୍ତୁ',
  'calculate': 'ଗଣିତ',
  'irrAnnualised': 'ଶାତାଯୀକ ଆର୍ଦ୍ଧ',
  'nominalAprX12': '×12 ନମିନାଳ APR',
  'equivalentReducingRate': 'ସମ ବରାବର ଘଟୁଥିବା ଦର',
  'costSummary': 'କୋଷ୍ଟ ସମ୍ରାଂଶ',
  'amortizationSchedule': 'ପରିଶୋଧନ ଅନୁସୂଚୀ',
  'prepaymentHistory': 'ପ୍ରିପେମେଣ୍ଟ ଇତିହାସ',
  'outstanding': 'ବକେୟା',
  'paidCount': '{paid}/{total} ଦିଆସରିଛି',
  'scanSanctionLetter': 'ସନ୍କଳ୍ପ ପତ୍ର ସ୍କେନ୍ କରନ୍ତୁ',
  'scanSanctionLetterHint': 'ଏହି ଫୋନରେ ଫରମ୍ ଭରିବ - ଆପଣ ପୁଣି ସବୁ ଯାଞ୍ଚ କରିପାରିବେ',
  'lenderName': 'ଋଣଦାତା / ନାମ',
  'lenderNameHint': 'ଯେଉଁଥିରେ HDFC ବ୍ୟକ୍ତିଗତ ଋଣ',
  'loanType': 'ପ୍ରକାର',
  'loanTypeHome': '🏠 ଗୃହ ଋଣ',
  'loanTypePersonal': '💼 ବ୍ୟକ୍ତିଗତ ଋଣ',
  'loanTypeVehicle': '🚗 ବାହନ ଋଣ',
  'loanTypeEducation': '🎓 ଶିକ୍ଷା ଋଣ',
  'loanTypeGold': '🪙 ସୋନା ଋଣ',
  'loanTypeFriend': '🤝 ସଖା / ପରିବାର',
  'loanTypeOther': '📄 ଅନ୍ୟ',
  'loanAmount': 'ଋଣ ରାଶି',
  'originalPrincipal': 'ମୂଳ ମୂଳଧନ',
  'interestRate': 'ବ୍ୟଜ ଦର',
  'interestRateSuffix': '% ବାର୍ଷିକ',
  'tenure': 'ଅବଧି',
  'tenureSuffix': 'ମାସ',
  'rateKindReducing': 'ଘଟୁଥିବା',
  'rateKindFlat': 'ଫ୍ଲାଟ',
  'emiDueDay': 'EMI ଦେୟ ତାରିଖ (ପ୍ରଥମ: {month})',
  'payFromAccount': 'ଖାତାରୁ ଦେବା (ବିକଳ୍ପଗୁଡ଼ିକ)',
  'payFromAccountHelper': 'ଚୁକାଯାଇଥିବା EMI ଏଠାରେ ଖର୍ଚ୍ଚ ହୁଏ',
  'noAccount': 'କୌଣସି ଖାତା ନାହିଁ (ଅନୌପଚାରିକ ଟ୍ରାକ)',
  'monthlyEmi': 'ମାସିକ EMI',
  'totalInterestLabel': 'ସମ୍ପୃକ୍ତ ବ୍ୟଜ {amount}',
  'effectiveRateLabel': '≈{rate}%\nପ୍ରଭାବଶାଳୀ',
  'reducingBalance': 'ଘଟୁଥିବା\nବକେୟା',
  'chargesAndFees': 'ଶୁଳ୍କ ଏବଂ ଫିସ୍',
  'processingFee': 'ପ୍ରସେସିଂ ଫିସ୍ + ବୀମା (ଅଗ୍ରିମ)',
  'processingFeeHelper': 'ବିତରଣ ସମୟରେ ଦେବା (EMI ରେ ନୁହେଁ)',
  'gstOnCharges': 'ଶୁଳ୍କରେ GST',
  'gstOnChargesHelper': 'ଯେଉଁଥିରେ ପ୍ରସେସିଂ ଫିସ୍ର 18%',
  'foreclosureCharge': 'ଫୋରକ୍ଲୋଜର / ପ୍ରିପେମେଣ୍ଟ ଶୁଳ୍କ',
  'foreclosureChargeHelper': 'ପ୍ରିପେଡ୍ ରାଶିରେ ଶୁଳ୍କ (ଯଦି ନ୍ୟୂନତମରୁ କମ୍)',
  'minPrepayment': 'ନ୍ୟୂନତମ ପ୍ରିପେମେଣ୍ଟ ରାଶି',
  'minPrepaymentHelper': 'ଯଦି ପ୍ରିପେମେଣ୍ଟ ≥ ଏହି ରାଶି ହେଉଛି ତେବେ କୌଣସି ଶୁଳ୍କ ନାହିଁ',
  'saveLoan': 'ଋଣ ସଞ୍ଚୟ କରନ୍ତୁ',
  'addLoan': 'ଋଣ ଯୋଡ଼ନ୍ତୁ',
  'netDisbursed': 'ନେଟ ବିତରିତ',
  'upfrontCharges': 'ଅଗ୍ରିମ ଶୁଳ୍କ (GST ସହିତ)',
  'principal': 'ମୋକ୍ଷ ରାଶି',
  'totalEmiPayments': 'ସମ୍ପୃକ୍ତ EMI ପାଇଁ',
  'totalInterest': 'ସମ୍ପୃକ୍ତ ବ୍ୟଜ',
  'totalCostOfCredit': 'ସମ୍ପୃକ୍ତ ଋଣ ଲାଗ୍ତ',
  'aprInclCharges': 'ଶୁଳ୍କ ଯୁକ୍ତ',
  'tipsTitle': 'ଟଙ୍କାର ଶିକ୍ଷା',
  'tipsNext': 'ପରବର୍ତ୍ତୀ ଶିକ୍ଷା',
  'tipsBookmarkAdd': 'ପସନ୍ଦରେ ସାଇତନ୍ତୁ',
  'tipsBookmarkRemove': 'ପସନ୍ଦରୁ ହଟାନ୍ତୁ',
  'tipsShare': 'ଶିକ୍ଷା ଛବିରେ ବାଣ୍ଟନ୍ତୁ',
  'tipsCardHint': 'ପରବର୍ତ୍ତୀ ଶିକ୍ଷା ପାଇଁ ଦୁଇଥର ଟ୍ୟାପ୍ କରନ୍ତୁ',
  'tipsForYou': 'ବର୍ତ୍ତମାନ ଆପଣଙ୍କ ପାଇଁ',
  'tipsSettingsTooltip': 'ଶିକ୍ଷା ସେଟିଂ',
  'tipsSettingsTitle': 'ଟଙ୍କାର ଶିକ୍ଷା',
  'tipsSettingsSubtitle': 'ହୋମରେ ବଦଳୁଥିବା ଟଙ୍କାର ଶିକ୍ଷା',
  'tipsEnabled': 'ହୋମରେ ଶିକ୍ଷା ଦେଖାନ୍ତୁ',
  'tipsLanguage': 'ଶିକ୍ଷାର ଭାଷା',
  'tipsLangAuto': 'ଆପ୍ ଭାଷା',
  'tipsLangEnglish': 'English',
  'tipsLangHindi': 'हिन्दी',
  'tipsLangOdia': 'ଓଡ଼ିଆ',
  'tipsCategories': 'ବର୍ଗ',
  'tipsCategoriesHint':
      'କେଉଁ ପ୍ରକାର ଶିକ୍ଷା ଆସିପାରିବ ବାଛନ୍ତୁ। ଅନ୍ତତଃ ଗୋଟିଏ ଚାଲୁ ରହିବ।',
  'tipsShareFooter': 'Dhan Diary · ବ୍ୟକ୍ତିଗତ ଟଙ୍କାର ଡାଏରୀ',
  'tipsShareSubject': 'Dhan Diaryରୁ ଟଙ୍କାର ଶିକ୍ଷା',
  'tipsDisabledNote': 'ଶିକ୍ଷା ବନ୍ଦ ଅଛି। Settings → Money tipsରେ ଚାଲୁ କରନ୍ତୁ।',
  'tipsShareFailed': 'ଏହି ଶିକ୍ଷା ବାଣ୍ଟି ହେଲା ନାହିଁ',
  'savingsRateTitle': 'ସଞ୍ଚୟ ହାର',
  'savingsRateKept': 'ଆପଣ ନିଜ ଆୟର {pct}% ସଞ୍ଚୟ କରିଛନ୍ତି',
  'savingsRateKeptSub': '{income} ଆୟରୁ {saved} ସଞ୍ଚୟ କରାଯାଇଛି',
  'savingsRateOver': 'ଖର୍ଚ୍ଚ ଆୟଠାରୁ {pct}% ଅଧିକ ରହିଲା',
  'savingsRateOverSub': 'ଆୟ {income} · ଖର୍ଚ୍ଚ {spent}',
  'roundupTitle': 'ରାଉଣ୍ଡ୍-ଅପ୍ ସଞ୍ଚୟ',
  'roundupExplainer':
      'ଏହି ମାସର ପ୍ରତ୍ୟେକ ଖର୍ଚ୍ଚକୁ ପରବର୍ତ୍ତୀ ଷ୍ଟେପ୍ ପର୍ଯ୍ୟନ୍ତ ରାଉଣ୍ଡ୍ ଅପ୍ କରି ବଞ୍ଚିଥିବା ପଇସା ଅଲଗା ରଖନ୍ତୁ।',
  'roundupThisMonth': 'ଏହି ମାସ',
  'roundupFromExpenses': '{count} ଖର୍ଚ୍ଚର ରାଉଣ୍ଡ୍-ଅପ୍ ରୁ',
  'roundupEmpty':
      'ଏବେ କୌଣସି ବଞ୍ଚିଥିବା ପଇସା ନାହିଁ। ଏକ ଖର୍ଚ୍ଚ ଯୋଡ଼ନ୍ତୁ, ଆପଣଙ୍କ ରାଉଣ୍ଡ୍-ଅପ୍ ଏଠାରେ ଦେଖାଯିବ।',
  'roundupCreateGoal': 'ଏହାକୁ ଲକ୍ଷ୍ୟ କରନ୍ତୁ',
  'roundupGoalName': 'ରାଉଣ୍ଡ୍-ଅପ୍ ସଞ୍ଚୟ',
  'roundupStepSemantic': 'ପରବର୍ତ୍ତୀ {amount} ପର୍ଯ୍ୟନ୍ତ ରାଉଣ୍ଡ୍ କରନ୍ତୁ',
  'roundupReminderTitle': 'ସାପ୍ତାହିକ ରାଉଣ୍ଡ୍-ଅପ୍ ମନେପକାଇବା',
  'roundupReminderSubtitle':
      'ପ୍ରତି ସୋମବାର ସକାଳେ ଏହି ସପ୍ତାହର ବଞ୍ଚିଥିବା ପଇସା ଅଲଗା ରଖିବାକୁ ମନେପକାଇବା ପାଆନ୍ତୁ।',
  'roundupReminderDenied':
      'ସାପ୍ତାହିକ ରାଉଣ୍ଡ୍-ଅପ୍ ମନେପକାଇବା ପାଇବାକୁ ନୋଟିଫିକେସନ୍ ଅନୁମତି ଦିଅନ୍ତୁ।',
  'roundupReminderNotificationTitle': 'ରାଉଣ୍ଡ୍-ଅପ୍ ସଞ୍ଚୟ',
  'roundupReminderNotificationBody': 'ଏହି ସପ୍ତାହ {amount} ଅଲଗା ରଖନ୍ତୁ',
  'roundupReminderChannelName': 'ରାଉଣ୍ଡ୍-ଅପ୍ ମନେପକାଇବା',
  'roundupReminderChannelDesc':
      'ବଞ୍ଚିଥିବା ପଇସା ଅଲଗା ରଖିବାକୁ ଇଚ୍ଛାଧୀନ ସାପ୍ତାହିକ ମନେପକାଇବା',
  'shareSummaryTooltip': 'ମାସିକ ସାରାଂଶ ସେୟାର କରନ୍ତୁ',
  'shareSummarySubject': '{month} ଟଙ୍କାର ସାରାଂଶ',
  'shareSummaryHeader': 'Dhan Diary · {month}',
  'shareSummarySpent': 'ଖର୍ଚ୍ଚ: {amount}',
  'shareSummaryIncome': 'ଆୟ: {amount}',
  'shareSummarySaved': 'ସଞ୍ଚୟ: {amount} (ଆୟର {pct}%)',
  'shareSummaryOverspent': 'ଆୟଠାରୁ {amount} ଅଧିକ ଖର୍ଚ୍ଚ',
  'shareSummaryTopCategory': 'ସର୍ବାଧିକ ବର୍ଗ: {name} {amount}',
  'shareSummaryTopMerchant': 'ସର୍ବାଧିକ ବ୍ୟବସାୟୀ: {name} {amount}',
  'shareSummaryTxCount': '{count} ଏଣ୍ଟ୍ରି',
  'shareSummaryDayCount': '{count} ସକ୍ରିୟ ଦିନ',
  'shareSummaryFooter': 'Dhan Diary ରୁ ସେୟାର କରାଯାଇଛି',
  'shareSummaryEmpty': 'ଏହି ମାସ ପାଇଁ ଏବେ ସେୟାର କରିବାକୁ କିଛି ନାହିଁ',
  'shareSummaryFailed': 'ସେୟାର ସିଟ୍ ଖୋଲିପାରିଲା ନାହିଁ',
  // Guided first-run onboarding (roadmap B4 / v2.2.0)
  'onbStepOf': 'ପାଦ {current} / {total}',
  'onbLanguage': 'ଭାଷା',
  'onbNamaste': 'ନମସ୍କାର 👋',
  'onbWelcome': 'ଆପଣଙ୍କ ନିଜସ୍ୱ ଟଙ୍କା ଡାୟାରୀକୁ ସ୍ୱାଗତ। ସବୁକିଛି ଏହି ଫୋନରେ ରହେ।',
  'onbYourName': 'ଆପଣଙ୍କ ନାମ',
  'onbNameHint': 'ଆପଣଙ୍କ ନାମ',
  'onbNameRequired': 'ଦୟାକରି ଆପଣଙ୍କ ନାମ କୁହନ୍ତୁ',
  'onbCurrency': 'ମୁଦ୍ରା',
  'onbCurrencyInr': '₹  INR (ଟଙ୍କା)',
  'onbContinue': 'ଆଗକୁ',
  'onbBack': 'ପଛକୁ',
  'onbStartTracking': 'ଟ୍ରାକିଂ ଆରମ୍ଭ କରନ୍ତୁ',
  'onbRhythmTitle': 'ଆପଣଙ୍କ ଟଙ୍କାର ଗତି 📅',
  'onbRhythmSubtitle':
      'ଆମେ ଆପଣଙ୍କ ମାସକୁ ଦରମା ଦିନରୁ ଦରମା ଦିନ ପର୍ଯ୍ୟନ୍ତ ଗଣୁ, 1 ତାରିଖରୁ ନୁହେଁ।',
  'onbMonthlyIncomeOptional': 'ମାସିକ ଆୟ (ଇଚ୍ଛାଧୀନ)',
  'onbIncomeHint': 'ଯଥା 45,000',
  'onbIncomeInvalid': 'ଠିକ୍ ଆୟ ପରିମାଣ ଦାଖଲ କରନ୍ତୁ',
  'onbMonthStartsOn': 'ମାସ ଆରମ୍ଭ ହୁଏ',
  'onbDay': 'ଦିନ',
  'onbDayValue': 'ଦିନ {day}',
  'onbFirstDay': '1 ତାରିଖ',
  'onbPlanTitle': 'ଏକ ଛୋଟ ଯୋଜନା 💰',
  'onbPlanSubtitle':
      'ବର୍ତ୍ତମାନ ମାସିକ ବଜେଟ୍ ସେଟ୍ କରନ୍ତୁ କିମ୍ବା ଛାଡ଼ିଦିଅନ୍ତୁ। ଲିଫାଫା ପରେ ଯୋଡ଼ିପାରିବେ।',
  'onbFirstBudgetLabel': 'ମାସିକ ବଜେଟ୍ (ଇଚ୍ଛାଧୀନ)',
  'onbBudgetHint': 'ଯଥା 30,000',
  'onbBudgetInvalid': 'ଠିକ୍ ବଜେଟ୍ ପରିମାଣ ଦାଖଲ କରନ୍ତୁ',
  'onbDemoTitle': 'ନମୁନା ଡାଟା ଯୋଡ଼ନ୍ତୁ',
  'onbDemoSubtitle':
      'ବାସ୍ତବ ପରି ନମୁନା ଏଣ୍ଟ୍ରି ସହ ଚାର୍ଟ ଓ ରିପୋର୍ଟ ଦେଖନ୍ତୁ। ନମୁନା ଡାଟା ଚିହ୍ନିତ ରହେ ଏବଂ ଆପଣଙ୍କ ନିଜ ଡାଟାକୁ ନଛୁଇଁ ଯେକୌଣସି ସମୟରେ ହଟାଯାଇପାରେ।',
  'onbStyleTitle': 'ଏହାକୁ ନିଜର କରନ୍ତୁ 🎨',
  'onbStyleSubtitle':
      'ଏକ ରଙ୍ଗ ବାଛନ୍ତୁ — ଏହା ସଙ୍ଗେ ସଙ୍ଗେ ଲାଗୁ ହୁଏ। ବାକି ସବୁ ପରେ ସେଟିଂସରୁ ବଦଳାଇପାରିବେ।',
  'onbTheme': 'ଥିମ୍',
  'onbThemeSystem': 'ସିଷ୍ଟମ୍',
  'onbThemeLight': 'ଉଜ୍ଜ୍ୱଳ',
  'onbThemeDark': 'ଅନ୍ଧାର',
  'onbAmoledTitle': 'AMOLED କଳା',
  'onbAmoledSubtitle': 'ଡାର୍କ ମୋଡରେ ପୂରା କଳା — ବ୍ୟାଟେରୀ ବଞ୍ଚାଏ',
  'onbPrivacyTitle': 'ପ୍ରାଇଭେସି ମୋଡ୍',
  'onbPrivacySubtitle': 'ଦେଖିବା ପାଇଁ ଟ୍ୟାପ୍ ନକରିବା ପର୍ଯ୍ୟନ୍ତ ରାଶି ଲୁଚାନ୍ତୁ',
  'onbAccentLabel': 'ରଙ୍ଗ {n}',
  'onbFinishFailed':
      'ସେଟଅପ୍ ସମାପ୍ତ ହୋଇପାରିଲା ନାହିଁ। ଦୟାକରି ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  // Spending forecast on the Home hero (roadmap B1 / v2.2.0)
  'forecastAtPace': 'ଏହି ଗତିରେ ମାସ ଶେଷ ସୁଦ୍ଧା ଖର୍ଚ୍ଚ ≈ {amount}',
  'forecastBasis': 'ଏପର୍ଯ୍ୟନ୍ତ {days} ଦିନରୁ ଅନୁମାନ',
  'forecastSemantic':
      'ଖର୍ଚ୍ଚ ଅନୁମାନ: ଏହି ଗତିରେ ମାସ ଶେଷ ସୁଦ୍ଧା ଖର୍ଚ୍ଚ ପ୍ରାୟ {amount}, ଏପର୍ଯ୍ୟନ୍ତ {days} ଦିନ ଆଧାରରେ।',
  'forecastSheetTitle': 'ଖର୍ଚ୍ଚ ଅନୁମାନ (ଅନୁମାନିତ)',
  'forecastSheetExplain':
      'ଏପର୍ଯ୍ୟନ୍ତ ଖର୍ଚ୍ଚ ÷ ବିତିଥିବା ଦିନ × ମାସର ମୋଟ ଦିନ। ଏହା ଧରିନିଏ ଯେ ସେହି ଗତି ଜାରି ରହିବ; ଏହା କେବଳ ଏକ ଅନୁମାନ।',
  'forecastSheetRow': '{elapsed} ମଧ୍ୟରୁ {total} ଦିନ ଆଧାରରେ',
  // "What changed this month" recap (roadmap B2 / v2.2.0)
  'recapTitle': 'ଏହି ମାସରେ କଣ ବଦଳିଲା',
  'recapBasis': 'ପ୍ରଥମ {days} ଦିନ, ଗତ ମାସର ସେହି ଦିନଗୁଡ଼ିକ ତୁଳନାରେ',
  'recapMore': '{amount} ଅଧିକ',
  'recapLess': '{amount} କମ୍',
  'recapUncategorised': 'ବର୍ଗଭୁକ୍ତ ନୁହେଁ',
  'recapSemanticRow': '{name}: ଗତ ମାସର ସେହି ଦିନଗୁଡ଼ିକ ତୁଳନାରେ {change}',
  // Bill calendar (roadmap B3 / v2.2.0)
  'billCalendarTitle': 'ବିଲ୍ କ୍ୟାଲେଣ୍ଡର',
  'billCalendarIntro':
      'ଏହି ମାସର EMI, ବକେୟା କାର୍ଡ ବିଲ୍ ଏବଂ ସକ୍ରିୟ ରିମାଇଣ୍ଡର। କେବଳ ଦେଖିବା ପାଇଁ।',
  'billCalendarPrevMonth': 'ପୂର୍ବ ମାସ',
  'billCalendarNextMonth': 'ପରବର୍ତ୍ତୀ ମାସ',
  'billCalendarToday': 'ଆଜି · {date}',
  'billCalendarOn': '{date} ରେ ଦେୟ',
  'billCalendarNothingOnDay': 'ଏହି ଦିନ କିଛି ଦେୟ ନାହିଁ।',
  'billCalendarEmptyMonth':
      'ଏହି ମାସରେ କୌଣସି EMI, କାର୍ଡ ବିଲ୍ କିମ୍ବା ରିମାଇଣ୍ଡର ଦେୟ ନାହିଁ।',
  'billCalendarLoadFailed': 'ବିଲ୍ କ୍ୟାଲେଣ୍ଡର ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।',
  'billKindEmi': 'ଲୋନ୍ EMI',
  'billKindCard': 'କାର୍ଡ ବିଲ୍',
  'billKindReminder': 'ରିମାଇଣ୍ଡର',
  'billOverdue': 'ସମୟ ଅତିକ୍ରାନ୍ତ',
  'billDayHas': '{n} ଦେୟ',
  'billDayNone': 'କିଛି ଦେୟ ନାହିଁ',
  // UPI autopay / mandate tracker (roadmap B6 / v2.2.0)
  'upiMandatesTitle': 'UPI ଅଟୋପେ',
  'upiMandatesSettingsSubtitle':
      'ଷ୍ଟେଟମେଣ୍ଟ କିମ୍ବା ନିଜେ ଯୋଡ଼ି ଅଟୋପେ ମାଣ୍ଡେଟ୍ ଟ୍ରାକ୍ କରନ୍ତୁ',
  'upiMandatesIntro':
      'ଆପଣଙ୍କ UPI ଅଟୋପେ ମାଣ୍ଡେଟ୍ ଗୋଟିଏ ସ୍ଥାନରେ ଟ୍ରାକ୍ କରନ୍ତୁ। ସୂଚନା କେବଳ ଆମଦାନୀ ହୋଇଥିବା ଷ୍ଟେଟମେଣ୍ଟର ସ୍ପଷ୍ଟ ଅଟୋପେ ଶବ୍ଦରୁ ଆସେ — ଆପଣ ବାଛିବା ପର୍ଯ୍ୟନ୍ତ କିଛି ନିଜେ ଟ୍ରାକ୍ ହୁଏ ନାହିଁ।',
  'upiMandatesAdd': 'ମାଣ୍ଡେଟ୍ ଯୋଡ଼ନ୍ତୁ',
  'upiMandatesSuggestionsTitle': 'ଆପଣଙ୍କ ଷ୍ଟେଟମେଣ୍ଟରୁ ({n})',
  'upiMandatesSuggestionsHint':
      'ଆମଦାନୀ ଖର୍ଚ୍ଚରେ ସ୍ପଷ୍ଟ ଅଟୋପେ ଶବ୍ଦ ମିଳିଲା। ଦେଖିବାକୁ ଟ୍ରାକ୍ କରନ୍ତୁ, କିମ୍ବା ସବୁଦିନ ପାଇଁ ଛାଡ଼ି ଦିଅନ୍ତୁ।',
  'upiTrack': 'ଟ୍ରାକ୍ କରନ୍ତୁ',
  'upiFromStatement': 'ଷ୍ଟେଟମେଣ୍ଟରୁ',
  'upiMandatesSummaryActive': 'ସକ୍ରିୟ ମାଣ୍ଡେଟ୍',
  'upiMandatesSummaryMonthly': 'ମାସିକ ସମାନ ରାଶି',
  'upiMandatesSummaryNext': 'ପରବର୍ତ୍ତୀ ଡେବିଟ୍',
  'upiMandatesNoneScheduled': 'କିଛି ନିର୍ଧାରିତ ନାହିଁ',
  'upiMandatesNextOn': 'ପରବର୍ତ୍ତୀ ଡେବିଟ୍ {date}',
  'upiMandatesPausedLabel': 'ସ୍ଥଗିତ',
  'upiMandatesActiveSection': 'ସକ୍ରିୟ ମାଣ୍ଡେଟ୍',
  'upiMandatesPausedSection': 'ସ୍ଥଗିତ',
  'upiMandatesEmptyTitle': 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ମାଣ୍ଡେଟ୍ ଟ୍ରାକ୍ ନାହିଁ',
  'upiMandatesEmptyMessage':
      'ଅଟୋପେ ମାଣ୍ଡେଟ୍ ନିଜେ ଯୋଡ଼ନ୍ତୁ, କିମ୍ବା ଅଟୋପେ ଏଣ୍ଟ୍ରି ଥିବା ବ୍ୟାଙ୍କ ଷ୍ଟେଟମେଣ୍ଟ ଆମଦାନୀ କରି ସୂଚନା ଦେଖନ୍ତୁ। ସବୁକିଛି ଏହି ଫୋନରେ ରହେ।',
  'upiMandatesLoadFailed': 'ମାଣ୍ଡେଟ୍ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ।',
  'upiMandatesPause': 'ସ୍ଥଗିତ କରନ୍ତୁ',
  'upiMandatesResume': 'ପୁଣି ଚାଲୁ କରନ୍ତୁ',
  'upiMandatesEdit': 'ସମ୍ପାଦନ କରନ୍ତୁ',
  'upiMandatesFrequencyMonthly': 'ପ୍ରତି ମାସ',
  'upiMandatesFrequencyQuarterly': 'ପ୍ରତି ତ୍ରୈମାସିକ',
  'upiMandatesFrequencyHalfYearly': 'ପ୍ରତି ଛଅ ମାସ',
  'upiMandatesFrequencyYearly': 'ପ୍ରତି ବର୍ଷ',
  'upiMandatesEditorNew': 'ନୂଆ ମାଣ୍ଡେଟ୍',
  'upiMandatesEditorEdit': 'ମାଣ୍ଡେଟ୍ ସମ୍ପାଦନ କରନ୍ତୁ',
  'upiMandatesMerchantLabel': 'ମର୍ଚାଣ୍ଟ କିମ୍ବା ବିଲର୍',
  'upiMandatesMerchantHint': 'ଯେପରି Airtel ପୋଷ୍ଟପେଡ୍',
  'upiMandatesAmountLabel': 'ରାଶି (ବୈକଳ୍ପିକ)',
  'upiMandatesFrequencyLabel': 'ପୁନରାବୃତ୍ତି',
  'upiMandatesAnchorLabel': 'ପ୍ରଥମ / ଆଧାର ଡେବିଟ୍ ତାରିଖ',
  'upiMandatesActiveSwitch': 'ମାଣ୍ଡେଟ୍ ସକ୍ରିୟ',
  'upiMandatesActiveOn': 'ସକ୍ରିୟ ତାଲିକାରେ ଦେଖାଯିବ',
  'upiMandatesActiveOff': 'ସ୍ଥଗିତ ତାଲିକାରେ ରହିବ',
  'upiMandatesNoteLabel': 'ଟିପ୍ପଣୀ (ବୈକଳ୍ପିକ)',
  'upiMandatesNoteHint': 'ଯେପରି 12 ମାସର ଯୋଜନା, ମାର୍ଚ୍ଚରେ ଶେଷ',
  'upiMandatesMerchantRequired':
      'ମାଣ୍ଡେଟ୍ ପାଇଁ ମର୍ଚାଣ୍ଟ କିମ୍ବା ବିଲର୍ ନାମ ଦିଅନ୍ତୁ',
  'upiMandatesSaveFailed': 'ମାଣ୍ଡେଟ୍ ସେଭ୍ ହୋଇପାରିଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  'upiMandatesSaved': 'ମାଣ୍ଡେଟ୍ ଯୋଡ଼ାଗଲା',
  'upiMandatesUpdated': 'ମାଣ୍ଡେଟ୍ ଅପଡେଟ୍ ହେଲା',
  'upiMandatesDeleted': 'ମାଣ୍ଡେଟ୍ ଡିଲିଟ୍ ହେଲା',
  'upiMandatesPausedToast': 'ମାଣ୍ଡେଟ୍ ସ୍ଥଗିତ ହେଲା',
  'upiMandatesResumedToast': 'ମାଣ୍ଡେଟ୍ ପୁଣି ଚାଲିଲା',
  'upiSuggestionDismissed': 'ସୂଚନା ଛାଡ଼ିଦିଆଗଲା',
  'upiMandatesDeleteConfirmTitle': 'ମାଣ୍ଡେଟ୍ ଡିଲିଟ୍ କରିବେ?',
  'upiMandatesDeleteConfirmBody':
      'ଏହା ମାଣ୍ଡେଟ୍‌କୁ ଏହି ଫୋନରୁ ହଟାଇଦେବ। ଆମଦାନୀ ଷ୍ଟେଟମେଣ୍ଟ ବଦଳେ ନାହିଁ।',
  // Settings & Profile localisation (roadmap B5 phase 1)
  'appName': 'Dhan Diary',
  'importSubtitle': 'ସ୍ପ୍ରେଡସିଟ୍ ଏକ୍ସପୋର୍ଟରୁ ଇମ୍ପୋର୍ଟ କରନ୍ତୁ',
  'deleteAll': 'ମୋର ସବୁ ଡେଟା ମୁସନ୍ତୁ',
  'deleteAllSubtitle': 'ଏହି ଡିଭାଇସରୁ ସବୁକିଛି ମେଟାଇଦିଏ',
  'deleteEverythingTitle': 'ମୋର ସବୁ ଡେଟା ମୁସନ୍ତୁ?',
  'deleteEverythingBody':
      'ଏହି ଡିଭାଇସର ପ୍ରତ୍ୟେକ କାରବାର, ଖାତା, ଲୋନ୍, କାର୍ଡ ଓ ସେଟିଂ ସ୍ଥାୟୀଭାବେ ମୁସାଯିବ। ଏହାକୁ ପୂର୍ବବତ୍ କରିପାରିବା ସମ୍ଭବ ନୁହେଁ।',
  'cancel': 'ବାତିଲ୍ କରନ୍ତୁ',
  'editProfile': 'ପ୍ରୋଫାଇଲ ସମ୍ପାଦନ କରନ୍ତୁ',
  'name': 'ନାମ',
  'monthlyIncome': 'ମାସିକ ଆୟ',
  'monthStarts': 'ମାସ ଆରମ୍ଭ ହୁଏ',
  'profileIncome': 'ଆୟ {amount} • ମାସ {day} ରୁ ଆରମ୍ଭ',
  'themeSystem': 'ସିଷ୍ଟମ୍',
  'themeLight': 'ଲାଇଟ୍',
  'themeDark': 'ଡାର୍କ',
  'amoledBlack': 'AMOLED କଳା',
  'amoledSubtitle': 'ଡାର୍କ ମୋଡରେ ପୂରା କଳା',
  'accent': 'ଆକ୍ସେଣ୍ଟ',
  'accentOption': 'ଆକ୍ସେଣ୍ଟ {n}: {name}',
  'disabledLabel': 'ବନ୍ଦ ଅଛି',
  'enabledBiometricPin': 'ଚାଲୁ ଅଛି (ବାୟୋମେଟ୍ରିକ୍/PIN)',
  'amountsHidden': 'ରାଶି ଲୁକ୍କାୟିତ',
  'amountsVisible': 'ରାଶି ଦୃଶ୍ୟମାନ',
  'allDataDeleted': 'ଏହି ଫୋନରୁ ସବୁ ଡେଟା ମେଟାଇ ଦିଆଗଲା।',
  'deleteAllFailed': 'ସବୁକିଛି ମୁସିପାରିଲୁ ନାହିଁ: {error}',
  'couldNotOpenBrowser': 'ବ୍ରାଉଜର ଖୋଲିପାରିଲୁ ନାହିଁ। {url} ପରିଦର୍ଶନ କରନ୍ତୁ',
  'setAppearanceTitle': 'ଦେଖାବୟବ',
  'homeWidgetTitle': 'ହୋମ-ସ୍କ୍ରିନ୍ ୱିଜେଟ୍',
  'homeWidgetSubtitle': 'ଏହି ମାସର ଖର୍ଚ୍ଚ, ଆୟ ଓ ସଞ୍ଚୟ ଏକ ନଜରରେ ଦେଖନ୍ତୁ',
  'privacySecuritySection': 'ଗୋପନୀୟତା ଓ ସୁରକ୍ଷା',
  'privacyModeSubtitle': 'ସମସ୍ତ ରାଶି •••• ପଛରେ ଲୁଚାନ୍ତୁ',
  'privacyPolicyTitle': 'ଗୋପନୀୟତା ନୀତି',
  'privacyPolicySubtitle':
      'ଫୋନରେ କଣ ରହେ, କଣ ବାହାରକୁ ଯାଏ ଓ ସବୁକିଛି କିପରି ମୁସିବେ',
  'netWorthTrackerTitle': 'ନେଟ ୱର୍ଥ ଟ୍ରାକର୍',
  'netWorthTrackerSubtitle': 'ମାସିକ ସମ୍ପତ୍ତି, ଦାୟିତ୍ୱ ଓ ଧାରା',
  'splitBillsTitle': 'ବିଲ୍ ବାଣ୍ଟନ୍ତୁ',
  'splitBillsSubtitle': 'ବନ୍ଧୁଙ୍କ ସହ ଖର୍ଚ୍ଚ ବାଣ୍ଟନ୍ତୁ ଓ ହିସାବ ରଖନ୍ତୁ',
  'taxSaverTitle': 'ଟ୍ୟାକ୍ସ ସେଭର୍',
  'taxSaverSubtitle': 'ଆପଣଙ୍କ କାରବାରରୁ 80C, 80D ଓ 24(b) ଛାଡ଼',
  'automationSection': 'ଅଟୋମେସନ୍',
  'smsImportTitle': 'SMS ଇମ୍ପୋର୍ଟ',
  'smsCaptureTitle': 'SMS କ୍ୟାପଚର',
  'smsImportSubtitle':
      'ବ୍ୟାଙ୍କ କିମ୍ବା UPI ଟେକ୍ସଟ୍ ପେଷ୍ଟ କରନ୍ତୁ, କିମ୍ବା Dhan Diary କୁ ସେୟାର କରନ୍ତୁ',
  'smsCaptureSubtitle': 'ବ୍ୟାଙ୍କ ଓ UPI ଟେକ୍ସଟ୍ କୁ ଡ୍ରାଫ୍ଟ କରନ୍ତୁ — ଫୋନରେ ହିଁ',
  'smsAccessIsOff': 'କେବଳ Android',
  'smsPermissionRequired':
      'SMS କ୍ୟାପଚର ଫୋନର ଇନବକ୍ସ ପଢ଼େ, ତେଣୁ ଏହା କେବଳ Android ଫୋନରେ ଉପଲବ୍ଧ।',
  'smsPermissionDescription':
      'Dhan Diary ବ୍ୟାଙ୍କ ଓ UPI SMS ପଢ଼ି କାରବାର ସୁଝାଇପାରେ। ପ୍ରତ୍ୟେକ ସନ୍ଦେଶ ଆପଣ ଯାଞ୍ଚ କରନ୍ତି — କିଛି ବି ନିଜେ ଯୋଡ଼ି ହୁଏ ନାହିଁ।',
  'smsNothingFound': 'କୌଣସି ନୂଆ ଦେୟ ସନ୍ଦେଶ ମିଳିଲା ନାହିଁ।',
  'smsScanAgain': 'ପୁଣି ସ୍କାନ୍ କରନ୍ତୁ',
  'smsPasteInstead': 'ଏହାବଦଳେ ସନ୍ଦେଶ ପେଷ୍ଟ କରନ୍ତୁ',
  'smsDays7': 'ଗତ 7 ଦିନ',
  'smsDays30': 'ଗତ 30 ଦିନ',
  'smsDays90': 'ଗତ 90 ଦିନ',
  'smsMessageDismissed': 'ସନ୍ଦେଶ ହଟାଗଲା',
  'smsTryAgain': 'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ',
  'smsAllow': 'ଅନୁମତି ଦିଅନ୍ତୁ',
  'smsReadOnly': 'ସ୍କାନ୍ ହୋଇପାରିଲା ନାହିଁ',
  'smsOnPhone': 'ପଢ଼ିବା ସମ୍ପୂର୍ଣ୍ଣ ଏହି ଫୋନରେ ହୁଏ।',
  'smsNothingEntered': 'ସେହି ସନ୍ଦେଶରେ ଦେୟର କୌଣସି ବିବରଣୀ ମିଳିଲା ନାହିଁ।',
  'smsBankUpipayment': 'ବ୍ୟାଙ୍କ କିମ୍ବା UPI ଦେୟ',
  'smsPrivacyReadOnly':
      'କେବଳ ପଢ଼ିବା ଅନୁମତି — ସନ୍ଦେଶ କେବେ ପଠାଯାଏ ନାହିଁ କିମ୍ବା ବଦଳାଯାଏ ନାହିଁ।',
  'smsParsingOnPhone': 'ପାର୍ସିଂ ସମ୍ପୂର୍ଣ୍ଣ ଏହି ଫୋନରେ ହୁଏ।',
  'smsNothingUntilAdd': 'ଆପଣ ଯୋଡ଼ନ୍ତୁ ଦବାଇବା ପର୍ଯ୍ୟନ୍ତ କିଛି ବି ଖାତାରେ ଯୋଡ଼ି ହୁଏ ନାହିଁ।',
  'smsOptionalManual':
      'ବୈକଳ୍ପିକ — ମାନୁଆଲ୍ ଏଣ୍ଟ୍ରି, ଭଏସ୍ ଓ CSV ଆମଦାନୀ ଏହା ବିନା ବି କାମ କରେ।',
  'smsBullet1': 'ଦେୟ ଲେଖାକୁ ଡ୍ରାଫ୍ଟରେ ବଦଳାନ୍ତୁ',
  'smsBullet2':
      'Dhan Diary ବ୍ୟାଙ୍କ ଓ UPI SMS ପଢ଼ି କାରବାର ସୁଝାଇପାରେ। ପ୍ରତ୍ୟେକ ସନ୍ଦେଶ ଆପଣ ଯାଞ୍ଚ କରନ୍ତି — କିଛି ବି ନିଜେ ଯୋଡ଼ି ହୁଏ ନାହିଁ।',
  'smsBullet3': 'ପାର୍ସିଂ ସମ୍ପୂର୍ଣ୍ଣ ଏହି ଫୋନରେ ହୁଏ।',
  'smsBullet4': 'ଆପଣ ଯୋଡ଼ନ୍ତୁ ଦବାଇବା ପର୍ଯ୍ୟନ୍ତ କିଛି ବି ଖାତାରେ ଯୋଡ଼ି ହୁଏ ନାହିଁ।',
  'updated': 'ଅପଡେଟ୍ ହେଲା',
  'gstScannerTitle': 'GST ଇନଭଏସ୍ ସ୍କାନର୍',
  'gstScannerSubtitle':
      'GSTIN, HSN ଓ ଟ୍ୟାକ୍ସ ରାଶି ପାଇଁ ଇନଭଏସ୍ ଫୋଟୋ ସ୍କାନ୍ କରନ୍ତୁ — ଫୋନରେ ହିଁ OCR',
  'recurringBillDetectionTitle': 'ଆବର୍ତ୍ତୀ ବିଲ୍ ଚିହ୍ନଟ',
  'recurringBillDetectionSubtitle':
      'କାରବାରରେ ଆବର୍ତ୍ତୀ ପ୍ୟାଟର୍ଣ୍ଣ ଖୋଜନ୍ତୁ ଓ ରିମାଇଣ୍ଡର ତିଆରି କରନ୍ତୁ',
  'subscriptionAuditSettingsSubtitle':
      'ସବସ୍କ୍ରିପସନ ଟ୍ରାକ୍ କରନ୍ତୁ ଓ ଦାମ ବଢ଼ିଲେ ଆଲର୍ଟ ପାଆନ୍ତୁ',
  'autoScanOnOpenTitle': 'ଆପ୍ ଖୋଲିବା ମାତ୍ରେ ଅଟୋ-ସ୍କାନ୍',
  'autoScanOnOpenSubtitle':
      'ଆପ୍ ଖୋଲିବା ସମୟରେ ନୂଆ ବ୍ୟାଙ୍କ/UPI SMS ଚୁପଚାପ୍ ଯାଞ୍ଚ କରନ୍ତୁ। ଡ୍ରାଫ୍ଟ ଏହି ଫୋନରେ ରହେ; ଯୋଡ଼ିବା ପୂର୍ବରୁ ଆପଣ ସେଗୁଡ଼ିକୁ ସମୀକ୍ଷା କରନ୍ତି।',
  'backgroundSmsCaptureTitle': 'ବ୍ୟାକଗ୍ରାଉଣ୍ଡ SMS କ୍ୟାପଚର',
  'backgroundSmsCaptureSubtitle':
      'ଆସୁଥିବା ବ୍ୟାଙ୍କ/UPI SMS କୁ ବ୍ୟାକଗ୍ରାଉଣ୍ଡରେ ତୁରନ୍ତ କ୍ୟାପଚର କରନ୍ତୁ (ଆପ୍ ବନ୍ଦ ଥିଲେ ମଧ୍ୟ)। RECEIVE_SMS ଅନୁମତି ଦରକାର। ଡ୍ରାଫ୍ଟ ଏହି ଫୋନରେ ଧାଡ଼ିରେ ରହେ; ଯୋଡ଼ିବା ପୂର୍ବରୁ ଆପଣ ସେଗୁଡ଼ିକୁ ସମୀକ୍ଷା କରନ୍ତୁ।',
  'backgroundSmsPermissionRequired':
      'ବ୍ୟାକଗ୍ରାଉଣ୍ଡ କ୍ୟାପଚର ପାଇଁ RECEIVE_SMS ଅନୁମତି ଦରକାର',
  'dataSectionTitle': 'ଡେଟା',
  'notificationsTitle': 'ବିଜ୍ଞପ୍ତିଗୁଡିକ',
  'toolsTitle': 'ଉପକରଣଗୁଡ଼ିକ',
  'demoDataTitle': 'ଡେମୋ ଡେଟା',
  'demoDataSubtitle':
      'ଚାର୍ଟ ଓ ରିପୋର୍ଟ ପରୀକ୍ଷା ପାଇଁ ₹ ଭଳି ବାସ୍ତବ ସାମ୍ପଲ୍ କାରବାର ଯୋଡ଼େ',
  'exportCsvPdfTitle': 'CSV / PDF ଏକ୍ସପୋର୍ଟ କରନ୍ତୁ',
  'exportCsvPdfSubtitle': 'ମାସିକ, ବାର୍ଷିକ କିମ୍ବା ସର୍ବକାଳୀନ ଷ୍ଟେଟମେଣ୍ଟ',
  'documentImportTitle': 'ଡକ୍ୟୁମେଣ୍ଟ ଇମ୍ପୋର୍ଟ',
  'documentImportSubtitle': 'ଏହି ଫୋନରେ ଲୋନ କାଗଜ ଓ ରସିଦ ସ୍କାନ୍ କରନ୍ତୁ',
  'backupSyncTitle': 'ବ୍ୟାକଅପ୍ ଓ ସିଙ୍କ୍',
  'backupSyncSubtitle': 'ଏନକ୍ରିପ୍ଟେଡ୍ କ୍ଲାଉଡ୍ ସିଙ୍କ୍, ସ୍ନାପଶଟ୍, ରିକଭରି କୀ',
  'encryptedBackupTitle': 'ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍',
  'encryptedBackupSubtitle':
      'ପାସଫ୍ରେଜ୍-ଲକ୍ .ambackup ଫାଇଲ୍ ସେଭ୍ କିମ୍ବା ରିଷ୍ଟୋର୍ କରନ୍ତୁ',
  'importCsvSubtitle': 'ସ୍ପ୍ରେଡସିଟ୍ ଏକ୍ସପୋର୍ଟରୁ କାରବାର ଯୋଡ଼ନ୍ତୁ',
  'importPdfSubtitle':
      'ଷ୍ଟେଟମେଣ୍ଟ ଟେକ୍ସଟ୍ ଏହି ଫୋନରେ ପଢ଼ନ୍ତୁ — କୌଣସି ଅପଲୋଡ୍ ନାହିଁ',
  'demoLoadedToast': 'ଡେମୋ ଡେଟା ଲୋଡ୍ ହେଲା — ଡ୍ୟାସବୋର୍ଡ ଦେଖନ୍ତୁ',
  'demoRemovedToast': 'ଡେମୋ ଡେଟା ମୁସାଗଲା',
  'widgetPinConfirm': 'ୱିଜେଟ୍ ଯୋଡ଼ିବା ପାଇଁ ନିଜ ହୋମ ସ୍କ୍ରିନରେ ନିଶ୍ଚିତ କରନ୍ତୁ',
  'widgetPinPicker': 'Dhan Diary ଯୋଡ଼ିବା ପାଇଁ ଲଞ୍ଚରର ୱିଜେଟ୍ ପିକର୍ ଖୋଲନ୍ତୁ',
  'aboutOfflineBlurb':
      'ଅଫଲାଇନ୍-ଫାଷ୍ଟ। କୌଣସି ବିଜ୍ଞାପନ ନାହିଁ, କୌଣସି ଟ୍ରାକିଂ ନାହିଁ। ଆପଣ ନିଜେ ଏକ୍ସପୋର୍ଟ କିମ୍ବା ସିଙ୍କ୍ ନକରିବା ପର୍ଯ୍ୟନ୍ତ ରେକର୍ଡ ଏହି ଆପର ପ୍ରାଇଭେଟ୍ ଷ୍ଟୋରେଜରେ ରହେ। ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍ ଉପଲବ୍ଧ।',
  'aboutAppLabel': 'ଆପ୍',
  'aboutFlavorLabel': 'ଫ୍ଲେଭର୍',
  'aboutVersionLabel': 'ସଂସ୍କରଣ',
  'aboutPackageLabel': 'ପ୍ୟାକେଜ୍',
  'aboutSigningCertLabel': 'ସାଇନିଂ ସାର୍ଟ',
  'copyBuildInfo': 'ବିଲ୍ଡ ସୂଚନା କପି କରନ୍ତୁ',
  'buildInfoCopied': 'ବିଲ୍ଡ ସୂଚନା କପି ହେଲା',
  'checkForUpdates': 'ଅପଡେଟ୍ ଯାଞ୍ଚ କରନ୍ତୁ',
  'appLockPinRequired': 'ଆପ୍ ଖୋଲିବା ପାଇଁ PIN ଦରକାର',
  'appLockPinBiometricOn': 'PIN + ବାୟୋମେଟ୍ରିକ୍ ଅନଲକ୍ ଚାଲୁ ଅଛି',
  'appLockPinOn': '4-ଅଙ୍କର PIN ଅନଲକ୍ ଚାଲୁ ଅଛି',
  'blockScreenshotsTitle': 'ସ୍କ୍ରିନଶଟ୍ ବ୍ଲକ୍ କରନ୍ତୁ',
  'blockScreenshotsSubtitle': 'ରିସେଣ୍ଟ ଆପ୍ସ ପ୍ରିଭ୍ୟୁରେ ମଧ୍ୟ ଆପ୍ ଲୁଚିଯାଏ',
  'photoUpdated': 'ଫୋଟୋ ଅପଡେଟ୍ ହେଲା',
  'photoRemoved': 'ଫୋଟୋ ମୁସାଗଲା',
  'profileSaved': 'ପ୍ରୋଫାଇଲ ସେଭ୍ ହେଲା',
  'personalProfileTitle': 'ବ୍ୟକ୍ତିଗତ ପ୍ରୋଫାଇଲ',
  'nameRequiredLabel': 'ନାମ *',
  'nameHint': 'ଆପଣଙ୍କ ପୂରା ନାମ',
  'nameRequiredError': 'ନାମ ଆବଶ୍ୟକ',
  'nicknameHint': 'ବନ୍ଧୁମାନେ ଆପଣଙ୍କୁ କଣ ଡାକନ୍ତି',
  'taglineHint': 'ଆପଣଙ୍କୁ ବର୍ଣ୍ଣନା କରୁଥିବା ଏକ ଧାଡ଼ି',
  'enterValidAmount': 'ଠିକ୍ ରାଶି ଦିଅନ୍ତୁ',
  'choosePhoto': 'ଫୋଟୋ ବାଛନ୍ତୁ',
  'chooseEmoji': 'ଇମୋଜି ବାଛନ୍ତୁ',
  'chooseColour': 'ରଙ୍ଗ ବାଛନ୍ତୁ',
  'chooseEmojiTitle': 'ଏକ ଇମୋଜି ବାଛନ୍ତୁ',
  'chooseColourTitle': 'ଏକ ରଙ୍ଗ ବାଛନ୍ତୁ',
  'yourNamePlaceholder': 'ଆପଣଙ୍କ ନାମ',
  'youFallback': 'ଆପଣ',
  'healthShort': 'ହେଲ୍ଥ',
  'financialHealthScore': 'ଆର୍ଥିକ ହେଲ୍ଥ ସ୍କୋର',
  'healthExcellent': 'ଅତ୍ୟୁତ୍ତମ! ଆପଣଙ୍କ ଆର୍ଥିକ ସ୍ଥିତି ବହୁତ ଭଲ ଅଛି।',
  'healthGood': 'ଭଲ ପ୍ରଗତି — ଅଳ୍ପ ସୁଧାରରେ ସ୍କୋର ବଢ଼ିବ।',
  'healthSetUp': 'ପ୍ରୋଫାଇଲ ସେଟ୍ କରନ୍ତୁ ଓ କାରବାର ରେକର୍ଡ କରି ଉନ୍ନତି କରନ୍ତୁ।',
  'weekWarrior': 'ସପ୍ତାହ ଯୋଦ୍ଧା',
  'monthlyMaster': 'ମାସିକ ମାଷ୍ଟର',
  'themeAndAccent': 'ଥିମ୍ ଓ ଆକ୍ସେଣ୍ଟ',
  'privacyTitle': 'ଗୋପନୀୟତା',
  'manageRemindersAlerts': 'ରିମାଇଣ୍ଡର ଓ ଆଲର୍ଟ ପରିଚାଳନା କରନ୍ତୁ',
  'backupRestoreTitle': 'ବ୍ୟାକଅପ୍ ଓ ରିଷ୍ଟୋର୍',
  'backupRestoreSubtitle': 'ଏହି ଫୋନରେ ଏନକ୍ରିପ୍ଟେଡ୍ .ambackup ଫାଇଲ୍',
  'remindersTitle': 'ରିମାଇଣ୍ଡର',
  'remindersSubtitle': 'ବିଲ୍, EMI, SIP ରିମାଇଣ୍ଡର',
  'overdueAlertsTitle': 'ବିଳମ୍ବିତ ଆଲର୍ଟ',
  'overdueAlertsSubtitle': 'ଆବର୍ତ୍ତୀ ଦେୟ ବିଳମ୍ବିତ ହେଲେ',
  'milestoneCelebrationsTitle': 'ମାଇଲଷ୍ଟୋନ ଉତ୍ସବ',
  'milestoneCelebrationsSubtitle': 'ଲକ୍ଷ୍ୟ ପ୍ରଗତି ଉତ୍ସବ',
  'exportDataSubtitle': 'CSV / PDF ଷ୍ଟେଟମେଣ୍ଟ',
  'importDataSubtitle': 'CSV / ବ୍ୟାଙ୍କ ଷ୍ଟେଟମେଣ୍ଟ (PDF)',
  'deleteAllDataSubtitle': 'ସବୁକିଛି ସ୍ଥାୟୀଭାବେ ମେଟାଇଦିଅନ୍ତୁ',
  'importCsvSheetSubtitle': 'ସ୍ପ୍ରେଡସିଟ୍ / ବ୍ୟାଙ୍କ CSV ଏକ୍ସପୋର୍ଟ',
  'importPdfSheetSubtitle': 'ଏହି ଫୋନରେ ପଢ଼ନ୍ତୁ — କୌଣସି ଅପଲୋଡ୍ ନାହିଁ',
  'deleteAllDataDetailedBody':
      'ଏହା ଏହି ଫୋନର ପ୍ରତ୍ୟେକ ଖାତା, କାରବାର, ବଜେଟ୍, ଲୋନ, ଲକ୍ଷ୍ୟ, ରସିଦ, ଡକ୍ୟୁମେଣ୍ଟ ଓ ସେଟିଂ ସ୍ଥାୟୀଭାବେ ମୁସିଦେବ। ଏହାକୁ ପୂର୍ବବତ୍ କରିପାରିବା ସମ୍ଭବ ନୁହେଁ। ଦରକାର ହୋଇପାରେ ବୋଲି ପ୍ରଥମେ ବ୍ୟାକଅପ୍ କରନ୍ତୁ।',

  // B5 phase 1 follow-ups
  'settingsTitle': 'ସେଟିଂସ୍',
  'languageEnglish': 'English',
  'languageHindi': 'हिन्दी',
  'languageOdia': 'ଓଡ଼ିଆ',
  'accentIndigo': 'ଇଣ୍ଡିଗୋ',
  'accentEmerald': 'ଏମରାଲ୍ଡ',
  'accentOcean': 'ଓସେନ୍',
  'accentSunrise': 'ସନରାଇଜ୍',
  'accentRose': 'ରୋଜ୍',
  'accentViolet': 'ଭାୟୋଲେଟ୍',
  'startupErrorTitle': 'ଆପଣଙ୍କ ଡେଟା ଖୋଲିପାରିଲା ନାହିଁ',
  'startupErrorBody':
      'ଆପଣଙ୍କ ଡେଟା ଏହି ଡିଭାଇସରେ ସୁରକ୍ଷିତ ଅଛି — କିଛି ମଧ୍ୟ ମୁସାଯାଇନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ ଦବାନ୍ତୁ। ଏହା ବାରମ୍ବାର ହେଲେ ଆପ୍ ରିଷ୍ଟାର୍ଟ କରନ୍ତୁ, ଏବଂ କାର୍ଯ୍ୟକାରୀ ବିଲ୍ଡରୁ ବ୍ୟାକଅପ୍ ଏକ୍ସପୋର୍ଟ ନକରି ରିଇନଷ୍ଟଲ୍ କରନ୍ତୁ ନାହିଁ।',
  'currencyInr': 'INR (₹)',
  'currencyUsd': 'USD (\$)',
  'appLockSetupOnToast': 'ଆପ୍ ଲକ୍ ଚାଲୁ ଅଛି। ଆପ୍ ଖୋଲିବା ପରେ ଆପଣଙ୍କ PIN ମାଗିବ।',
  'appLockPinUpdatedToast': 'PIN ଅପଡେଟ୍ ହୋଇଗଲା।',
  'appLockTurnedOffToast': 'ଆପ୍ ଲକ୍ ବନ୍ଦ ହୋଇଗଲା।',
  'appLockManagerSubtitle':
      'ବ୍ୟାକଗ୍ରାଉଣ୍ଡରେ 30 ସେକେଣ୍ଡ ପରେ କିମ୍ବା ନୂଆରୁ ଖୋଲିବା ସମୟରେ ଲକ୍ ହୋଇଯାଏ।',
  'appLockEnableBiometric': 'ବାୟୋମେଟ୍ରିକ୍ ଅନଲକ୍ ଚାଲୁ କରନ୍ତୁ',
  'appLockBiometricUnlock': 'ବାୟୋମେଟ୍ରିକ୍ ଅନଲକ୍',
  'appLockBiometricSubtitle': 'ଫିଙ୍ଗରପ୍ରିଣ୍ଟ କିମ୍ବା ମୁହଁ, PIN ସହାୟକ ଭାବରେ ରହିବ',
  'appLockBiometricCancelled': 'ବାୟୋମେଟ୍ରିକ୍ ଯାଞ୍ଚ ବାତିଲ୍ ହୋଇଗଲା।',
  'appLockChangePin': 'PIN ବଦଳାନ୍ତୁ',
  'appLockLockNow': 'ବର୍ତ୍ତମାନ ଲକ୍ କରନ୍ତୁ',
  'appLockTurnOff': 'ଆପ୍ ଲକ୍ ବନ୍ଦ କରନ୍ତୁ',
  'appLockManagerFooter':
      'ଆପଣଙ୍କ PIN ଆଣ୍ଡ୍ରଏଡ୍ Keystore-ଆଧାରିତ ଷ୍ଟୋରେଜରେ ସଲ୍ଟେଡ୍ ହ୍ୟାସ୍ ଭାବରେ ରଖାଯାଏ। ଏହାକୁ ପୁନରୁଦ୍ଧାର କରାଯାଇପାରିବ ନାହିଁ — PIN ଭୁଲିଗଲେ ଆପ୍ ଡାଟା ମିଟାଇବା ହିଁ ଫେରିବାର ଏକମାତ୍ର ଉପାୟ।',
  'appLockCurrentPinTitle': 'ବର୍ତ୍ତମାନ PIN',
  'appLockCreatePinTitle': 'PIN ତିଆରି କରନ୍ତୁ',
  'appLockChooseNewPinTitle': 'ନୂଆ PIN ବାଛନ୍ତୁ',
  'appLockConfirmPinTitle': 'ଆପଣଙ୍କ PIN ନିଶ୍ଚିତ କରନ୍ତୁ',
  'appLockConfirmNewPinTitle': 'ନୂଆ PIN ନିଶ୍ଚିତ କରନ୍ତୁ',
  'appLockDisablePrompt': 'ନିଶ୍ଚିତ କରିବା ପାଇଁ ଆପଣଙ୍କ 4-ଅଙ୍କର PIN ଦିଅନ୍ତୁ।',
  'appLockCurrentPrompt': 'ଆଗକୁ ଯିବା ପାଇଁ ଆପଣଙ୍କ 4-ଅଙ୍କର PIN ଦିଅନ୍ତୁ।',
  'appLockCreatePrompt':
      'ମନେରଖିବା ଭଳି 4 ଅଙ୍କ ବାଛନ୍ତୁ। ଏହାକୁ ପୁନରୁଦ୍ଧାର କରିବାର କୌଣସି ଉପାୟ ନାହିଁ।',
  'appLockChooseNewPrompt':
      '4 ନୂଆ ଅଙ୍କ ବାଛନ୍ତୁ। ଏଗୁଡ଼ିକୁ ପୁନରୁଦ୍ଧାର କରିବାର କୌଣସି ଉପାୟ ନାହିଁ।',
  'appLockConfirmPrompt': 'ସେହି 4 ଅଙ୍କ ପୁଣି ଦିଅନ୍ତୁ।',
  'appLockWrongPin': 'ଭୁଲ PIN। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  'appLockPinMismatch': 'PIN ମେଳ ଖାଇଲା ନାହିଁ। ପୁଣି ବାଛନ୍ତୁ।',
  'appLockSavePinFailed': 'PIN ସେଭ୍ ହୋଇପାରିଲା ନାହିଁ। ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ।',
  'appLockSetupBiometricSubtitle': 'ଚାଲୁ କରିବା ପାଇଁ ଥରେ ନିଶ୍ଚିତ କରନ୍ତୁ',
  'appLockSetupFooter':
      'ଯଦି ଏହି PIN ଭୁଲିଯାଆନ୍ତି ତେବେ ଆପ୍ ଡାଟା ମିଟାଇବାକୁ ପଡ଼ିବ। ଲକ୍ ଚାଲୁ କରିବା ପରେ ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍ ସେଟ୍ କରନ୍ତୁ।',
  'lockBiometricIncomplete': 'ବାୟୋମେଟ୍ରିକ୍ ଅନଲକ୍ ସମ୍ପୂର୍ଣ୍ଣ ହେଲା ନାହିଁ',
  'lockTooManyAttempts': 'ବହୁତ ଅଧିକ ଚେଷ୍ଟା। {s} ସେକେଣ୍ଡ ପରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ',
  'lockTryAgainIn': '{s} ସେକେଣ୍ଡରେ ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ',
  'lockWelcomeBack': 'ପୁଣି ସ୍ୱାଗତ',
  'lockEnterPin': 'ଆପଣଙ୍କ 4-ଅଙ୍କର PIN ଦିଅନ୍ତୁ',
  'lockForgotPin': 'PIN ଭୁଲିଗଲା?',
  'lockResetTitle': 'ଆପଣଙ୍କ PIN ଭୁଲିଗଲା?',
  'lockResetBody':
      'PIN ଆଣ୍ଡ୍ରଏଡ୍‌ରେ ରଖାଯାଇଥିବା ଏକ ଏନକ୍ରିପ୍ସନ୍ କୀକୁ ସୁରକ୍ଷିତ ରଖେ ଏବଂ ଏହାକୁ ପୁନରୁଦ୍ଧାର କରାଯାଇପାରିବ ନାହିଁ। ଫେରିବାର ଏକମାତ୍ର ଉପାୟ ହେଉଛି ଏହି ଫୋନରୁ ସମସ୍ତ ଲେନଦେନ, ଖାତା ଓ ସେଟିଂ ମିଟାଇ ନୂଆରୁ ଆରମ୍ଭ କରିବା।\n\nଯଦି ଆପଣ ଏକ ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍ ତିଆରି କରିଛନ୍ତି, ତେବେ ଆପ୍ ପୁଣି ସେଟ୍ କରିବା ପରେ ଏହାକୁ ରିଷ୍ଟୋର କରିପାରିବେ — ଏଥିପାଇଁ ଆପଣଙ୍କୁ ଏହାର ପାସଫ୍ରେଜ୍ ଦରକାର ହେବ।',
  'lockResetErase': 'ସବୁକିଛି ମିଟାଇ ରିସେଟ୍ କରନ୍ତୁ',
  'lockResetBack': 'PIN କୁ ଫେରନ୍ତୁ',
  'lockResetFailed': 'ରିସେଟ୍ ହୋଇପାରିଲା ନାହିଁ: {error}',

  // Quick Entry (B5 Phase 3)
  'quickMove': 'ସ୍ଥାନାନ୍ତର',
  'quickSaved': 'ସେଭ୍ ହୋଇଛି!',
  'quickEnterAmount': 'ରାଶି ଦିଅନ୍ତୁ',
  'quickTapToSet': 'ସେଟ୍ କରିବାକୁ ଟ୍ୟାପ୍ କରନ୍ତୁ · ଯୋଡ଼ିବାକୁ ଦୀର୍ଘ ଦବାନ୍ତୁ',
  'quickContinueOrEnter': 'ଆଗକୁ ବଢନ୍ତୁ କିମ୍ବା ରାଶି ଦିଅନ୍ତୁ',
  'quickNoCategories': 'କୌଣସି ଶ୍ରେଣୀ ମିଳିଲା ନାହିଁ। ସେଟିଂସରେ ଯୋଡ଼ନ୍ତୁ।',
  'quickNoAccounts': 'କୌଣସି ଖାତା ମିଳିଲା ନାହିଁ। ସେଟିଂସରେ ଏକ ଯୋଡ଼ନ୍ତୁ।',
  'quickCategoryLabel': 'ଶ୍ରେଣୀ',
  'quickDateLabel': 'ତାରିଖ',
  'quickNoteLabel': 'ଟିପ୍ପଣୀ',
  'quickNoteFieldSemantic': 'ଟିପ୍ପଣୀ ଫିଲ୍ଡ',
  'quickTemplates': 'ତୁରନ୍ତ ଟେମ୍ପଲେଟ',
  'quickReviewAndTapSave': 'ସମୀକ୍ଷା କରନ୍ତୁ ଏବଂ ସେଭ୍ କରିବାକୁ ଟ୍ୟାପ୍ କରନ୍ତୁ',
  'quickExpense': 'ଖର୍ଚ୍ଚ',
  'entryRemoved': 'ଏଣ୍ଟ୍ରି ଲିଭାଯାଇଛି',
  'pinBackspace': 'ବ୍ୟାକସ୍ପେସ୍',
  // Goals (B5 phase 4)
  'goalNew': 'ନୂଆ ଲକ୍ଷ୍ୟ',
  'goalCreateCustom': 'ଏକ କଷ୍ଟମ୍ ଲକ୍ଷ୍ୟ ତିଆରି କରନ୍ତୁ',
  'goalCreate': 'ଲକ୍ଷ୍ୟ ତିଆରି କରନ୍ତୁ',
  'goalNice': 'ବହୁତ ଭଲ!',
  'goalWhatSaving': 'ଆପଣ କାହା ପାଇଁ ସଞ୍ଚୟ କରୁଛନ୍ତି?',
  'goalByWhen': 'କେବେ ପର୍ଯ୍ୟନ୍ତ, ଏବଂ କେଉଁ ରିଟର୍ଣ୍ଣରେ?',
  'goalSetFirst': 'ଆପଣଙ୍କ ପ୍ରଥମ ଲକ୍ଷ୍ୟ ସେଟ୍ କରନ୍ତୁ',
  'goalSetFirstMsg':
      'ଏକ ଲକ୍ଷ୍ୟ ଇଚ୍ଛାକୁ ମାସିକ ସଂଖ୍ୟାରେ ପରିଣତ କରେ। ଆମେ ଗଣନା କରୁ କେତେ ଅଲଗା ରଖିବାକୁ ପଡିବ ଏବଂ କେତେ ସମୟ ଲାଗିବ।',
  'goalStartTemplate': 'ଏକ ଟେମ୍ପଲେଟ୍‌ରୁ ଆରମ୍ଭ କରନ୍ତୁ',
  'next': 'ପରବର୍ତ୍ତୀ',
  'addMoney': 'ଯୋଡ଼ନ୍ତୁ',
  // Budgets & envelopes
  'budgetsSectionHeader': 'ବର୍ଗ ଲଫାଫା',
  'addEnvelope': 'ଯୋଡ଼ନ୍ତୁ',
  'noEnvelopesYet':
      'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ଲଫାଫା ନାହିଁ — ଖାଦ୍ୟ କିମ୍ବା ପରିବହନ ପରି ଏକ ବର୍ଗରେ ସୀମା ସେଟ୍ କରି ଟ୍ରାକ୍ କରନ୍ତୁ।',
  'setMonthlyBudget': 'ମାସିକ ବଜେଟ୍ ସେଟ୍ କରନ୍ତୁ',
  'aCapForEverythingYouSpend': 'ଆପଣଙ୍କ ପ୍ରତ୍ୟେକ ଖର୍ଚ୍ଚ ପାଇଁ ଏକ ସୀମା',
  'addAnEnvelope': 'ଏକ ଲଫାଫା ଯୋଡ଼ନ୍ତୁ',
  'capOneCategory': 'ଖାଦ୍ୟ କିମ୍ବା ପରିବହନ ପରି ଏକ ବର୍ଗରେ ସୀମା ସେଟ୍ କରନ୍ତୁ',
  'rollOverUnusedBudget': 'ଅବ୍ୟବହୃତ ବଜେଟ୍ ପରବର୍ତ୍ତୀ ମାସକୁ ନିଅନ୍ତୁ',
  'rollOverUnusedBudgetSubtitle':
      'ଏହି ମାସରେ ଯାହା ବଚଳା ହୁଏ ତାହା ପରବର୍ତ୍ତୀ ମାସରେ ଯୋଡ଼ାଯାଏ',
  'overallMonthlyBudget': 'ମୋଟ ମାସିକ ବଜେଟ୍',
  'budgetEnvelopeHint':
      'ସୀମା ନିକଟରେ ପହଞ୍ଚିଲେ ଲଫାଫାର ଖର୍ଚ୍ଚ ଲାଲ ହୋଇଯାଏ, ଏବଂ ଅବ୍ୟବହୃତ ବଜେଟ୍ ପରବର୍ତ୍ତୀ ମାସକୁ ଯାଇପାରେ।',
  // Net worth additions
  'liabilities': 'ଦାୟିତ୍ୱ',
  'nothingToShowYet': 'ଏପର୍ଯ୍ୟନ୍ତ ଦେଖାଇବାକୁ କିଛି ନାହିଁ',
  'nothingToShowYetMsg':
      'ଆପଣଙ୍କ ନେଟ୍ ୱର୍ଥ ସ୍ୱୟଂଚାଳିତ ଭାବେ ବଢ଼ିବା ଦେଖିବା ପାଇଁ ସମ୍ପତ୍ତିରେ FD, ଷ୍ଟକ୍ କିମ୍ବା ସମ୍ପତ୍ତି ଯୋଡ଼ନ୍ତୁ।',
  'done': 'ସମାପ୍ତ',
  // Cards detail
  'couldNotLoadCard': 'କାର୍ଡ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ',
  'cardNotFound': 'କାର୍ଡ ମିଳିଲା ନାହିଁ',
  'cardDeleted': 'ଏହା ବିଲୋପ ହୋଇଥାଇପାରେ।',
  'thisCycle': 'ଏହି ଚକ୍ର',
  'pastStatements': 'ପୂର୍ବ ସ୍ଟେଟମେଣ୍ଟ',
  'payBill': 'ବିଲ୍ ଦିଅନ୍ତୁ',
  // Localised date formatting (B5 phase 6)
  'monthShortJan': 'ଜାନୁ',
  'monthShortFeb': 'ଫେବୃ',
  'monthShortMar': 'ମାର୍ଚ୍ଚ',
  'monthShortApr': 'ଅପ୍ରେ',
  'monthShortMay': 'ମଇ',
  'monthShortJun': 'ଜୁନ୍',
  'monthShortJul': 'ଜୁଲା',
  'monthShortAug': 'ଅଗ',
  'monthShortSep': 'ସେପ୍ଟେ',
  'monthShortOct': 'ଅକ୍ଟୋ',
  'monthShortNov': 'ନଭେ',
  'monthShortDec': 'ଡିସେ',
  'monthLongJan': 'ଜାନୁଆରୀ',
  'monthLongFeb': 'ଫେବୃଆରୀ',
  'monthLongMar': 'ମାର୍ଚ୍ଚ',
  'monthLongApr': 'ଅପ୍ରେଲ',
  'monthLongMay': 'ମଇ',
  'monthLongJun': 'ଜୁନ୍',
  'monthLongJul': 'ଜୁଲାଇ',
  'monthLongAug': 'ଅଗଷ୍ଟ',
  'monthLongSep': 'ସେପ୍ଟେମ୍ବର',
  'monthLongOct': 'ଅକ୍ଟୋବର',
  'monthLongNov': 'ନଭେମ୍ବର',
  'monthLongDec': 'ଡିସେମ୍ବର',
  'weekdayMon': 'ସୋମ',
  'weekdayTue': 'ମଙ୍ଗଳ',
  'weekdayWed': 'ବୁଧ',
  'weekdayThu': 'ଗୁରୁ',
  'weekdayFri': 'ଶୁକ୍ର',
  'weekdaySat': 'ଶନି',
  'weekdaySun': 'ରବି',
  // Reminders (B5 phase 7)
  'reminderShowList': 'ତାଲିକା ଦେଖାନ୍ତୁ',
  'reminderShowCalendar': 'କ୍ୟାଲେଣ୍ଡର ଦେଖାନ୍ତୁ',
  'reminderMore': 'ଅଧିକ',
  'reminderNew': 'ନୂଆ ରିମାଇଣ୍ଡର',
  'reminderLoadFailed': 'ରିମାଇଣ୍ଡର ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ: {error}',
  'reminderEmptyTitle': 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ରିମାଇଣ୍ଡର ନାହିଁ',
  'reminderEmptyMessage':
      'ଭଡ଼ା, EMI, କାର୍ଡ ବିଲ୍ କିମ୍ବା ନବୀକରଣ ଯୋଡ଼ନ୍ତୁ। ଏଗୁଡ଼ିକ ଅଫଲାଇନରେ ମଧ୍ୟ ସମୟରେ ମନେପକାନ୍ତି, ରିବୁଟ୍ ପରେ ମଧ୍ୟ।',
  'reminderAdd': 'ରିମାଇଣ୍ଡର ଯୋଡ଼ନ୍ତୁ',
  'reminderNoneTitle': 'କୌଣସି ରିମାଇଣ୍ଡର ନାହିଁ',
  'reminderNoneMessage': 'ଦେୟ ହେବା ପୂର୍ବରୁ ମନେପକାଇବା ପାଇଁ ଗୋଟିଏ ଯୋଡ଼ନ୍ତୁ।',
  'reminderNext7Days': 'ଆଗାମୀ 7 ଦିନ',
  'reminderLater': 'ପରେ',
  'reminderSnoozedUntil': '{time} ପର୍ଯ୍ୟନ୍ତ ସ୍ନୁଜ୍ ହୋଇଛି',
  'reminderReopen': 'ପୁଣି ଖୋଲନ୍ତୁ',
  'reminderMarkPaidDone': 'ଚୁକ୍ତ / ସମ୍ପୂର୍ଣ୍ଣ ଚିହ୍ନିତ କରନ୍ତୁ',
  'reminderMarkedDone': 'ସମ୍ପୂର୍ଣ୍ଣ ଚିହ୍ନିତ ହେଲା',
  'reminderMarkedPaidNext': 'ଚୁକ୍ତ ହେଲା — ପରବର୍ତ୍ତୀ ଚକ୍ର ନିର୍ଦ୍ଧାରିତ',
  'reminderNotificationsOffTitle': 'ସୂଚନାଗୁଡ଼ିକ ବନ୍ଦ ଅଛି',
  'reminderNotificationsOffBody':
      'ରିମାଇଣ୍ଡର ସୂଚନା ଦେବ ନାହିଁ। Dhan Diary ପାଇଁ ସୂଚନା ଅନୁମତି ଦିଅନ୍ତୁ।',
  'reminderNotificationsOffSettings':
      'ଯଦି କୌଣସି ପ୍ରମ୍ପ୍ଟ ଆସିନାହିଁ, Settings → Apps → Dhan Diary → Notifications ଖୋଲି ଅନୁମତି ଦିଅନ୍ତୁ।',
  'reminderExactAlarmTitle': 'ସଠିକ୍ ଆଲାର୍ମ ଅନୁମତି ଦିଅନ୍ତୁ',
  'reminderExactAlarmBody':
      'Android ରିମାଇଣ୍ଡରକୁ କିଛି ମିନିଟ୍ ବିଳମ୍ବ କରିପାରେ। ଏହି ଆପ୍ ପାଇଁ "Alarms & reminders" ଅନୁମତି ଦିଅନ୍ତୁ।',
  'reminderExactAlarmSettings':
      'Android 14+ ରେ ଡାୟଲଗ୍ ନଦେଖାଇପାରେ: Settings → Apps → Dhan Diary → Alarms & reminders ଖୋଲି ଏଠାକୁ ଫେରନ୍ତୁ।',
  'reminderEnable': 'ସକ୍ଷମ କରନ୍ତୁ',
  'reminderAllow': 'ଅନୁମତି ଦିଅନ୍ତୁ',
  'reminderGuideTitle': 'ରିମାଇଣ୍ଡରକୁ ଭରସାଯୋଗ୍ୟ ରଖନ୍ତୁ',
  'reminderGuideIntro':
      'Dhan Diary ଆପଣଙ୍କ ଫୋନରେ ଆଲାର୍ମ ସେଟ୍ କରେ — ଏଥିରେ ଇଣ୍ଟରନେଟ୍ କିମ୍ବା ଖାତା ଲାଗେ ନାହିଁ। ତଥାପି Android ବ୍ୟାଟେରୀ ସେଭିଂ ଅଧିକ ହେଲେ ସେଗୁଡ଼ିକୁ ବିଳମ୍ବ କରିପାରେ।',
  'reminderTipAllowNotifications': 'ସୂଚନା ଅନୁମତି ଦିଅନ୍ତୁ',
  'reminderTipAllowNotificationsBody':
      'Android 13+: Settings → Apps → Dhan Diary → Notifications ଖୋଲି ଅନୁମତି ଦିଅନ୍ତୁ।',
  'reminderTipAllowAlarms': 'ଆଲାର୍ମ ଓ ରିମାଇଣ୍ଡର ଅନୁମତି ଦିଅନ୍ତୁ',
  'reminderTipAllowAlarmsBody':
      'Android 12+: Settings → Apps → Special access → Alarms & reminders ଖୋଲି ଅନୁମତି ଦିଅନ୍ତୁ।',
  'reminderTipBattery': 'ବ୍ୟାଟେରୀ: ଅପ୍ରତିବନ୍ଧକ',
  'reminderTipBatteryBody':
      'Settings → Apps → Dhan Diary → Battery → Unrestricted (କିମ୍ବା Don\'t optimize) ବାଛନ୍ତୁ।',
  'reminderGuideBrands': 'ଆକ୍ରମଣାତ୍ମକ ଫୋନ୍ ବ୍ରାଣ୍ଡ',
  'reminderTipXiaomiTitle': 'Xiaomi / Redmi / POCO',
  'reminderTipXiaomiBody':
      'Security → Autostart → allow ବାଛନ୍ତୁ। Battery saver → No restrictions। Dhan Diary କୁ recent-apps ସ୍କ୍ରିନରେ ଲକ୍ କରନ୍ତୁ।',
  'reminderTipSamsungTitle': 'Samsung',
  'reminderTipSamsungBody':
      'Battery → Background usage limits → Never sleeping apps ରେ Dhan Diary ଯୋଡ଼ନ୍ତୁ।',
  'reminderTipOppoTitle': 'Oppo / Vivo / Realme / OnePlus',
  'reminderTipOppoBody':
      'Auto-start ଏବଂ background activity ଅନୁମତି ଦିଅନ୍ତୁ; ବ୍ୟାଟେରୀକୁ Don\'t optimize / Unrestricted ରେ ସେଟ୍ କରନ୍ତୁ।',
  'reminderGotIt': 'ବୁଝିଗଲି',
  'reminderNameRequired': 'ରିମାଇଣ୍ଡରକୁ ଏକ ନାମ ଦିଅନ୍ତୁ',
  'reminderUpdated': 'ରିମାଇଣ୍ଡର ଅପଡେଟ୍ ହେଲା',
  'reminderAdded': 'ରିମାଇଣ୍ଡର ଯୋଡ଼ାଗଲା',
  'reminderDeleted': 'ରିମାଇଣ୍ଡର ଲିଭାଗଲା',
  'reminderTestSent': 'ପରୀକ୍ଷଣ ସୂଚନା ପଠାଗଲା',
  'reminderEdit': 'ରିମାଇଣ୍ଡର ସମ୍ପାଦନ କରନ୍ତୁ',
  'reminderNameLabel': 'କଣ ଅଟେ?',
  'reminderNameHint': 'ଯେପରି HDFC କ୍ରେଡିଟ୍ କାର୍ଡ ବିଲ୍',
  'reminderDueDate': 'ଦେୟ ତାରିଖ',
  'reminderRemindAt': 'କେବେ ମନେପକାଇବେ',
  'reminderRemindMe': 'ମୋତେ ମନେପକାନ୍ତୁ',
  'reminderOnDay': 'ସେହି ଦିନ',
  'reminderOneDayBefore': '1 ଦିନ ଆଗରୁ',
  'reminderDaysBefore': '{days} ଦିନ ଆଗରୁ',
  'reminderRepeat': 'ପୁନରାବୃତ୍ତି',
  'reminderUntilPaidHint':
      'ଦେୟ ତାରିଖ ପରେ ପ୍ରତିଦିନ ମନେପକାଏ, ଯେପର୍ଯ୍ୟନ୍ତ ଆପଣ ଏହାକୁ ଚୁକ୍ତ ବୋଲି ଚିହ୍ନିତ ନକରନ୍ତି।',
  'reminderActive': 'ରିମାଇଣ୍ଡର ସକ୍ରିୟ',
  'reminderActiveOn': '{time} ରେ ସୂଚନା ଦେବେ',
  'reminderActiveOff': 'ତାଲିକାରେ ରହିବ, କିନ୍ତୁ ମୂକ',
  'reminderTest': 'ପରୀକ୍ଷଣ',
  'reminderAddButton': 'ରିମାଇଣ୍ଡର ଯୋଡ଼ନ୍ତୁ',
  'repeatOnce': 'ଥରେ',
  'repeatOneTime': 'ଏକଥରୀୟ',
  'repeatEveryMonth': 'ପ୍ରତି ମାସ',
  'repeatUntilPaid': 'ଚୁକ୍ତ ହେବା ପର୍ଯ୍ୟନ୍ତ',
  'reminderKindCreditCardBill': 'କ୍ରେଡିଟ୍ କାର୍ଡ ବିଲ୍',
  'reminderKindCardStatement': 'କାର୍ଡ ଷ୍ଟେଟମେଣ୍ଟ',
  'reminderKindRent': 'ଭଡ଼ା',
  'reminderKindBill': 'ବିଲ୍',
  'reminderKindSubscription': 'ସଦସ୍ୟତା',
  'reminderKindInsurance': 'ବୀମା',
  'reminderKindSip': 'SIP / ନିବେଶ',
  'reminderOverdueByOne': '1 ଦିନ ବିଳମ୍ବିତ',
  'reminderOverdueByDays': '{days} ଦିନ ବିଳମ୍ବିତ',
  'reminderDueTomorrow': 'ଆସନ୍ତାକାଲି ଦେୟ',
  'reminderDueInDays': '{days} ଦିନରେ ଦେୟ',
  'reminderDueInOneDay': '1 ଦିନରେ ଦେୟ',
  'timeAm': 'ପୂର୍ବାହ୍ନ',
  'timePm': 'ଅପରାହ୍ନ',
  'reminderChannelName': 'ଦେୟ ରିମାଇଣ୍ଡର',
  'reminderChannelDesc':
      'ବିଲ୍, EMI, ଭଡ଼ା ଏବଂ ନବୀକରଣର ଦେୟ ତାରିଖ ପାଇଁ ଆଲର୍ଟ। ସବୁ ସ୍ଥାନୀୟ।',
  'reminderSnooze1h': '1 ଘଣ୍ଟା ସ୍ନୁଜ୍ କରନ୍ତୁ',
  'reminderOpen': 'ଖୋଲନ୍ତୁ',
  'reminderTestLabel': 'ପରୀକ୍ଷଣ ରିମାଇଣ୍ଡର',
  'splitLoadError': 'ବିଲ୍ ସ୍ପ୍ଲିଟ୍ ଲୋଡ୍ ହୋଇପାରିଲା ନାହିଁ: {error}',
  'splitEmptyTitle': 'ଏପର୍ଯ୍ୟନ୍ତ କୌଣସି ବିଲ୍ ସ୍ପ୍ଲିଟ୍ ନାହିଁ',
  'splitEmptyMessage':
      'ବନ୍ଧୁଙ୍କ ସହ ରେଷ୍ଟୁରାଣ୍ଟ ବିଲ୍, ଯାତ୍ରା ଖର୍ଚ୍ଚ କିମ୍ବା ସହଭାଗୀ ସବ୍‌ସ୍କ୍ରିପସନ୍ ବାଣ୍ଟନ୍ତୁ।',
  'splitCreateFirst': 'ପ୍ରଥମ ସ୍ପ୍ଲିଟ୍ ତିଆରି କରନ୍ତୁ',
  'splitNew': 'ନୂଆ ସ୍ପ୍ଲିଟ୍',
  'splitYourSplits': 'ଆପଣଙ୍କ ସ୍ପ୍ଲିଟ୍',
  'splitMembersLoadError': 'ସଦସ୍ୟ ଲୋଡ୍ ହୋଇପାରିଲେ ନାହିଁ',
  'splitPaidOfTotal': 'ମୋଟ {total} ମଧ୍ୟରୁ {paid} ଦେଇଛନ୍ତି',
  'splitEditTitle': 'ସ୍ପ୍ଲିଟ୍ ସମ୍ପାଦନ କରନ୍ତୁ',
  'splitTitleLabel': 'ଶୀର୍ଷକ',
  'splitTitleHelper': 'ଯେପରି "ତାଜ୍‌ରେ ଡିନର୍", "ଗୋଆ ଟ୍ରିପ୍"',
  'splitDateLabel': 'ତାରିଖ',
  'splitTotalLabel': 'ମୋଟ ରାଶି',
  'splitTotalHelper': 'ବାଣ୍ଟିବାକୁ ମୋଟ ବିଲ୍ ରାଶି',
  'splitPaidByOptional': 'କିଏ ଦେଇଛନ୍ତି (ବୈକଳ୍ପିକ)',
  'splitSelectPayer': 'ଦେୟ ଦେଇଥିବା ଖାତା ବାଛନ୍ତୁ',
  'splitUnknownAccount': 'ଅଜ୍ଞାତ ଖାତା',
  'splitNoteHelper': 'କୌଣସି ଅତିରିକ୍ତ ବିବରଣୀ',
  'splitMembers': 'ସଦସ୍ୟ',
  'splitSharesTotal': 'ଅଂଶର ମୋଟ: ',
  'splitBalanced': '✓ ମେଳ ଠିକ୍ ଅଛି',
  'splitMismatch': '⚠ ମେଳ ମିଳୁନାହିଁ',
  'splitCreate': 'ସ୍ପ୍ଲିଟ୍ ତିଆରି କରନ୍ତୁ',
  'splitNoneCash': 'କିଛି ନାହିଁ (ନଗଦ)',
  'splitShare': 'ଅଂଶ',
  'sharedExpensesTitle': 'ଅଂଶୀଦାର ଖର୍ଚ୍ଚ',
  'sharedExpensesSubtitle': 'ଅଫଲାଇନ୍ ସ୍ପ୍ଲିଟ୍ ହିସାବ ଓ ବକେୟା ଟ୍ରାକ୍ କରନ୍ତୁ',
  'sharedExpenseCreate': 'ନୂଆ ଅଂଶୀଦାର ଖର୍ଚ୍ଚ',
  'sharedExpenseEdit': 'ଅଂଶୀଦାର ଖର୍ଚ୍ଚ ସମ୍ପାଦନ କରନ୍ତୁ',
  'sharedExpenseMembers': 'ସଦସ୍ୟ',
  'sharedExpenseTotal': 'ମୋଟ',
  'sharedExpenseShare': 'ଅଂଶ',
  'sharedExpenseNetOwed': 'ମୋଟ ବକେୟା',
  'sharedExpenseSettled': 'ପରିଶୋଧିତ',
  'sharedExpenseSettleUp': 'ସେଟଲ୍ କରନ୍ତୁ',
  'sharedExpenseImport': 'ଆମଦାନୀ କରନ୍ତୁ',
  'sharedExpenseExport': 'ରପ୍ତାନି କରନ୍ତୁ',
  'sharedExpenseImportError': 'ଆମଦାନୀ ତ୍ରୁଟି',
  'sharedExpenseExportSuccess': 'ଅଂଶୀଦାର ଫାଇଲ୍ ରପ୍ତାନି ହେଲା',
  'sharedExpenseNoSplits': 'ରପ୍ତାନି ପାଇଁ କୌଣସି ସ୍ପ୍ଲିଟ୍ ନାହିଁ',
  'sharedExpenseAllSettled': 'ସବୁ ପରିଶୋଧିତ',
  'sharedExpenseOwes': 'ବକେୟା',
  'sharedExpenseNoMembers': 'ଏହି ସ୍ପ୍ଲିଟ୍‌ରେ କୌଣସି ସଦସ୍ୟ ନାହିଁ',
  'sharedExpenseSettleAll': 'ସବୁ ସେଟଲ୍ କରନ୍ତୁ',
  'sharedExpensePassphrase': 'ଫାଇଲ୍ ପାସଫ୍ରେଜ୍',
  'sharedExpenseReenterPassphrase': 'ପାସଫ୍ରେଜ୍ ପୁଣି ଲେଖନ୍ତୁ',
  'sharedExpensePassphraseHint':
      'କମ୍ ପକ୍ଷେ ୮ଟି ଅକ୍ଷର ବ୍ୟବହାର କରନ୍ତୁ। ପାସଫ୍ରେଜ୍ ଅନ୍ୟ ବ୍ୟକ୍ତିଙ୍କୁ ଅଲଗା ଭାବେ ଜଣାନ୍ତୁ।',
  'sharedExpensePassphraseRequired': 'ଫାଇଲ୍ ପାସଫ୍ରେଜ୍ ଲେଖନ୍ତୁ।',
  'sharedExpensePassphraseShort':
      'କମ୍ ପକ୍ଷେ ୮ଟି ଅକ୍ଷରର ପାସଫ୍ରେଜ୍ ବ୍ୟବହାର କରନ୍ତୁ।',
  'sharedExpensePassphraseMismatch': 'ପାସଫ୍ରେଜ୍ ମେଳ ହେଉନାହିଁ।',
  'sharedExpenseImportDone':
      '{added}ଟି ନୂଆ ଆମଦାନୀ ଓ {merged}ଟି ଅଂଶୀଦାର ଖର୍ଚ୍ଚ ମିଶ୍ରିତ ହେଲା।',
  'sharedExpenseImportInvalid':
      'Dhan Diaryର ଅଂଶୀଦାର ଖର୍ଚ୍ଚ ଫାଇଲ୍ (.dhanShare) ବାଛନ୍ତୁ।',
  'sharedExpenseExportError': 'ରପ୍ତାନି ତ୍ରୁଟି',
  'splitMarkPaid': 'ଦେଇସାରିଛି ବୋଲି ଚିହ୍ନଟ କର୍',
  'splitMarkUnpaid': 'ବକେୟା ବୋଲି ଚିହ୍ନଟ କରନ୍ତୁ',
  'splitPaid': 'ଦିଆସରିଛି',
  'splitUnpaid': 'ବକେୟା',
  'splitRemove': 'ହଟାନ୍ତୁ',
  'splitUpdated': 'ସ୍ପ୍ଲିଟ୍ ଅପଡେଟ୍ ହେଲା',
  'splitCreated': 'ସ୍ପ୍ଲିଟ୍ ତିଆରି ହେଲା',
  'splitDeleted': 'ସ୍ପ୍ଲିଟ୍ ହଟାଗଲା',
  'accTypeCash': 'ନଗଦ',
  'accTypeBank': 'ବ୍ୟାଙ୍କ',
  'accTypeUpi': 'UPI',
  'accTypeWallet': 'ୱାଲେଟ୍',
  'accTypeCard': 'କାର୍ଡ',
  'accTypeOther': 'ଅନ୍ୟ',
  'taxFyTooltip': 'ଆର୍ଥିକ ବର୍ଷ',
  'taxFyLabel': 'ଆର୍ଥିକ ବର୍ଷ {fy}',
  'taxLoadError': 'କର ଆକଳନ ଗଣନା ହୋଇପାରିଲା ନାହିଁ: {error}',
  'taxYourDeductions': 'ଆପଣଙ୍କ ଛାଡ଼',
  'taxTotalDeduction': 'ମୋଟ ଛାଡ଼',
  'taxSummaryOfTotal': '80C, 80D ଓ 24(b) ର ମୋଟ {limit} ମଧ୍ୟରୁ',
  'taxHeadroomUsed': 'ମୋଟ ଉପଲବ୍ଧ ସୀମାର {percent}% ବ୍ୟବହୃତ',
  'taxAddEntriesHint': 'କର-ସଞ୍ଚୟ ଏଣ୍ଟ୍ରି ଯୋଡ଼ନ୍ତୁ, ସେଗୁଡ଼ିକ ଏଠାରେ ଦେଖାଯିବ',
  'taxSection80cTitle': 'ବିନିଯୋଗ ଓ ସଞ୍ଚୟ',
  'taxSection80dTitle': 'ସ୍ୱାସ୍ଥ୍ୟ ବୀମା',
  'taxSection24bTitle': 'ଗୃହ-ଋଣ ସୁଧ',
  'taxOverCap':
      '{section} ସୀମାରୁ ଅଧିକ — ଅତିରିକ୍ତ ରାଶି ଆପଣଙ୍କ ଛାଡ଼ରେ ଯୋଡ଼ିବ ନାହିଁ',
  'taxRemainingHeadroom': 'ବଳକା ସୀମା: ',
  'taxOfLimit': '{limit} ମଧ୍ୟରୁ',
  'taxContributionOther': 'ଅନ୍ୟ',
  'taxEmptyTitle': 'ଏପର୍ଯ୍ୟନ୍ତ କର-ସମ୍ବନ୍ଧୀୟ ଏଣ୍ଟ୍ରି ନାହିଁ',
  'taxEmptyBody':
      'PPF, LIC, ELSS କିମ୍ବା ସ୍ୱାସ୍ଥ୍ୟ ବୀମା ପରି ଶ୍ରେଣୀ ସହ ବିନିଯୋଗ କିମ୍ବା ପ୍ରିମିୟମ୍ ଯୋଡ଼ନ୍ତୁ, ସେଗୁଡ଼ିକ ଏଠାରେ ଦେଖାଯିବେ।',
  'taxDisclaimer':
      'ଆକଳନ ଆପଣଙ୍କ କାରବାର ଓ ମାନକ 80C / 80D / 24(b) ସୀମାରୁ ନିଆଯାଏ। ଦାଖଲ ପୂର୍ବରୁ ଆପଣଙ୍କ CA ସହ ସଂଖ୍ୟା ଯାଞ୍ଚ କରନ୍ତୁ।',
  'gstRescan': 'ପୁଣି ସ୍କାନ୍ କରନ୍ତୁ',
  'gstPickImageError': 'ଛବି ବାଛିପାରିଲା ନାହିଁ: {error}',
  'gstScanFailed': 'ସ୍କାନ୍ ବିଫଳ: {error}',
  'gstDraftFailed': 'ଏହି ଇନଭଏସ୍‌ରୁ ଡ୍ରାଫ୍ଟ ତିଆରି ହୋଇପାରିଲା ନାହିଁ।',
  'gstReadingInvoice': 'ଇନଭଏସ୍ ପଢ଼ାଯାଉଛି…',
  'gstScanTitle': 'GST ଇନଭଏସ୍ ସ୍କାନ୍ କରନ୍ତୁ',
  'gstScanIntro':
      'ଫଟୋ ନିଅନ୍ତୁ କିମ୍ବା ଛବି ବାଛନ୍ତୁ। ଆପ୍ ଟେକ୍ସଟ୍ ଏହି ଫୋନ୍‌ରେ ହିଁ ପଢ଼େ — କିଛି ଅପଲୋଡ୍ ହୁଏ ନାହିଁ।',
  'gstCamera': 'କ୍ୟାମେରା',
  'gstGallery': 'ଗ୍ୟାଲେରୀ',
  'gstRetake': 'ପୁଣି ଫଟୋ ନିଅନ୍ତୁ',
  'gstRechoose': 'ଅନ୍ୟ ବାଛନ୍ତୁ',
  'gstCouldNotScan': 'ସ୍କାନ୍ ହୋଇପାରିଲା ନାହିଁ',
  'gstClearerPhotoHint':
      'ଭଲ ଆଲୋକରେ ସ୍ପଷ୍ଟ ଫଟୋ ଚେଷ୍ଟା କରନ୍ତୁ, କିମ୍ବା ଅନ୍ୟ ଛବି ବାଛନ୍ତୁ।',
  'gstFieldGstin': 'GSTIN',
  'gstFieldHsn': 'HSN/SAC',
  'gstFieldInvoiceNo': 'ଇନଭଏସ୍ #',
  'gstFieldDate': 'ତାରିଖ',
  'gstFieldSupply': 'ଯୋଗାଣ',
  'gstSupplyIntra': 'ରାଜ୍ୟ ମଧ୍ୟରେ',
  'gstSupplyInter': 'ଆନ୍ତଃରାଜ୍ୟ',
  'gstFieldTaxable': 'କରଯୋଗ୍ୟ',
  'gstFieldCgst': 'CGST',
  'gstFieldSgst': 'SGST',
  'gstFieldIgst': 'IGST',
  'gstFieldTotalGst': 'ମୋଟ GST',
  'gstFieldGrandTotal': 'ମୋଟ ଯୋଗଫଳ',
  'gstParsedFields': 'ପଢ଼ାଯାଇଥିବା ଫିଲ୍ଡ',
  'gstNoFields':
      'କୌଣସି GST ଫିଲ୍ଡ ଚିହ୍ନଟ ହେଲା ନାହିଁ। ଛବି ବହୁତ ଅସ୍ପଷ୍ଟ ହୋଇପାରେ କିମ୍ବା ଏହା ଇନଭଏସ୍ ନୁହେଁ।',
  'gstAddAsExpense': 'ଖର୍ଚ୍ଚ ଭାବରେ ଯୋଡ଼ନ୍ତୁ',
  'gstEmptyTitle': 'କୌଣସି ଇନଭଏସ୍ ଡାଟା ମିଳିଲା ନାହିଁ',
  'gstEmptyBody':
      'ଛବି ପଢ଼ାଗଲା, କିନ୍ତୁ କୌଣସି GSTIN, HSN କିମ୍ବା କର ରାଶି ମିଳିଲା ନାହିଁ। ଇନଭଏସ୍ ହେଡରର ସ୍ପଷ୍ଟ ଫଟୋ ଚେଷ୍ଟା କରନ୍ତୁ।',
  'gstInfoBanner':
      'ସମସ୍ତ OCR Google ML Kit ଦ୍ୱାରା ଏହି ଡିଭାଇସ୍‌ରେ ହୁଏ। ଛବି କେବେ ଫୋନ୍ ଛାଡ଼େ ନାହିଁ। ସେଭ୍ ହେବା ପୂର୍ବରୁ ପଢ଼ାଯାଇଥିବା ରାଶି ସମୀକ୍ଷା ପାଇଁ ଦେଖାଯାଏ।',
  'gstNoTextFound': 'ସେହି ଛବିରେ କୌଣସି ଟେକ୍ସଟ୍ ମିଳିଲା ନାହିଁ।',
  'gstOcrMobileOnly': 'OCR କେବଳ Android ଓ iOS ରେ ଉପଲବ୍ଧ।',
  'gstOcrReadFailed': 'ଛବି ପଢ଼ିପାରିଲା ନାହିଁ: {error}',
  'syncTitle': 'ବ୍ୟାକଅପ୍ ଓ ସିଙ୍କ୍',
  'syncEnable': 'ବ୍ୟାକଅପ୍ ଓ ସିଙ୍କ୍ ସକ୍ଷମ କରନ୍ତୁ',
  'syncConsentTitle': 'ବ୍ୟାକଅପ୍ ଓ ସିଙ୍କ୍',
  'syncConsentBody': 'ଇଚ୍ଛାଧୀନ ଏଣ୍ଡ-ଟୁ-ଏଣ୍ଡ ଏନକ୍ରିପ୍ଟେଡ୍ ସିଙ୍କ୍ ଓ ବ୍ୟାକଅପ୍। ଆପଣଙ୍କ ଆର୍ଥିକ ଡାଟା ଗୋପନୀୟ ରହେ: ପାସଫ୍ରେଜ୍ ରୁ ତିଆରି କୀ ଏହି ଡିଭାଇସ୍ ଛାଡ଼ିବା ପୂର୍ବରୁ ସବୁକିଛି ଏନକ୍ରିପ୍ଟ କରିଦିଏ। କେହି ବି — ନା ଆମେ, ନା ଆପଣଙ୍କ କ୍ଲାଉଡ୍ ପ୍ରୋଭାଇଡର୍ — ଏହାକୁ ପଢ଼ିପାରିବେ ନାହିଁ।',
  'syncConsentFeatures': '• AES-256-GCM ଏନକ୍ରିପ୍ସନ୍, Argon2id କୀ ଡେରିଭେସନ୍ ସହ\n• ବିପଦ ରିକଭରି ପାଇଁ 24-ଶବ୍ଦର ରିକଭରି କୀ\n• ଦୈନିକ, ସାପ୍ତାହିକ, ମାସିକ ଏନକ୍ରିପ୍ଟେଡ୍ ସ୍ନାପସଟ୍ (7/4/6 ରଖାଯାଏ)\n• ଚୁପଚାପ୍ ଓଭରରାଇଟ୍ ବଦଳରେ ଦ୍ୱନ୍ଦ୍ୱ ସମୀକ୍ଷା\n• ଯେକୌଣସି ଫୋଲ୍ଡର ସହ କାମ କରେ (ଲୋକାଲ୍, SD କାର୍ଡ, କ୍ଲାଉଡ୍-ସିଙ୍କ୍ ଫୋଲ୍ଡର)\n• ଗେଷ୍ଟ/ଅଫଲାଇନ୍ ମୋଡ୍ ଡିଫଲ୍ଟ — ସକ୍ଷମ ନକରିବା ପର୍ଯ୍ୟନ୍ତ କିଛି ହୁଏ ନାହିଁ',
  'syncConsentPrivacy': 'ଗୋପନୀୟତା: କୌଣସି ଏନାଲିଟିକ୍ସ ନାହିଁ, ବିଜ୍ଞାପନ ନାହିଁ, ଟ୍ରାକିଂ ନାହିଁ। ଡାଟା ଆପଣଙ୍କର। କାର୍ଡ ନମ୍ବର, CVV, PAN, ଆଧାର, ପାସୱାର୍ଡ ଓ SMS ବିଷୟବସ୍ତୁ କେବେ ଅପଲୋଡ୍ ହୁଏ ନାହିଁ। ବିବରଣୀ ପାଇଁ ଗୋପନୀୟତା ନୀତି ଦେଖନ୍ତୁ।',
  'syncCreateVault': 'ଭଲ୍ଟ ପାସଫ୍ରେଜ୍ ତିଆରି କରନ୍ତୁ',
  'syncVaultInfo': 'ଏହି ପାସଫ୍ରେଜ୍ ସିଙ୍କ୍ ପୂର୍ବରୁ ଆପଣଙ୍କ ଡାଟାକୁ ଲୋକାଲ୍ ଭାବେ ଏନକ୍ରିପ୍ଟ କରେ। ଏକ ଶକ୍ତ ପାସଫ୍ରେଜ୍ ବାଛନ୍ତୁ (କମରୁ କମ 8 ଅକ୍ଷର)।',
  'syncPassphrase': 'ପାସଫ୍ରେଜ୍',
  'syncConfirmPassphrase': 'ପାସଫ୍ରେଜ୍ ନିଶ୍ଚିତ କରନ୍ତୁ',
  'syncErrMinChars': 'କମରୁ କମ 8 ଅକ୍ଷର',
  'syncErrMatch': 'ପାସଫ୍ରେଜ୍ ମେଳ ହେଉନାହିଁ',
  'syncCancel': 'ବାତିଲ୍ କରନ୍ତୁ',
  'syncContinue': 'ଆଗକୁ ଯାଆନ୍ତୁ',
  'syncSaveKeyTitle': 'ଆପଣଙ୍କ ରିକଭରି କୀ ସେଭ୍ କରନ୍ତୁ',
  'syncSaveKeyInfo': 'ଯଦି ଆପଣ ପାସଫ୍ରେଜ୍ ଭୁଲିଯାଆନ୍ତି କିମ୍ବା ଏହି ଡିଭାଇସ୍ ହରାନ୍ତି, ତେବେ ଏହି 24-ଶବ୍ଦର ରିକଭରି କୀ ଆପଣଙ୍କ ଡାଟା ଫେରାଇଆଣିବାର ଏକମାତ୍ର ଉପାୟ।',
  'syncKeySaved': 'ମୁଁ ମୋ ରିକଭରି କୀ ସେଭ୍ କରିଛି',
  'syncFailedSetup': 'ସିଙ୍କ୍ ସେଟଅପ୍ ବିଫଳ: {error}',
  'syncNow': 'ବର୍ତ୍ତମାନ ସିଙ୍କ୍ କରନ୍ତୁ',
  'syncSynced': 'ସିଙ୍କ୍ ହେଲା: {pushed} ପଠାଗଲା, {applied} ଗ୍ରହଣ ହେଲା, {conflicts} ଦ୍ୱନ୍ଦ୍ୱ',
  'syncFailed': 'ସିଙ୍କ୍ ବିଫଳ: {error}',
  'syncUnlockTitle': 'ସିଙ୍କ୍ ଅନଲକ୍ କରନ୍ତୁ',
  'syncUnlockBody': 'ଆପଣଙ୍କ ପାସଫ୍ରେଜ୍ ଦିଅନ୍ତୁ କିମ୍ବା 24-ଶବ୍ଦର ରିକଭରି କୀ ବ୍ୟବହାର କରନ୍ତୁ।',
  'syncUnlock': 'ଅନଲକ୍ କରନ୍ତୁ',
  'syncUseRecoveryKey': 'ଏହାର ବଦଳରେ ରିକଭରି କୀ ବ୍ୟବହାର କରନ୍ତୁ',
  'syncRecoveryTitle': 'ରିକଭରି କୀ',
  'syncRecoveryHint': 'ସ୍ପେସ୍ ଦ୍ୱାରା ଅଲଗା କରି 24 ଶବ୍ଦ ଦିଅନ୍ତୁ',
  'syncRecoveryLabel': 'ରିକଭରି ଫ୍ରେଜ୍',
  'syncErrUnlock': 'ଅନଲକ୍ ବିଫଳ: {error}',
  'syncStatus': 'ସିଙ୍କ୍ ସ୍ଥିତି',
  'syncNoSync': 'ଏବେ ପର୍ଯ୍ୟନ୍ତ ସିଙ୍କ୍ ହୋଇନାହିଁ। ଆରମ୍ଭ କରିବାକୁ "ବର୍ତ୍ତମାନ ସିଙ୍କ୍ କରନ୍ତୁ" ଟ୍ୟାପ୍ କରନ୍ତୁ।',
  'syncLastSync': 'ଶେଷ ସିଙ୍କ୍: {date}',
  'syncSent': 'ପଠାଗଲା',
  'syncReceived': 'ଗ୍ରହଣ ହେଲା',
  'syncConflicts': 'ଦ୍ୱନ୍ଦ୍ୱ',
  'syncSkipped': 'ଛାଡ଼ିଗଲା',
  'syncActionsTitle': 'କାର୍ଯ୍ୟ',
  'syncChangeFolder': 'ସିଙ୍କ୍ ଫୋଲ୍ଡର ବଦଳାନ୍ତୁ',
  'syncFolderLabel': 'ସିଙ୍କ୍ ଫୋଲ୍ଡର: {folder}',
  'syncFolderDefault': 'ଡିଫଲ୍ଟ (Documents/sync/remote)',
  'syncFolderSet': 'ସିଙ୍କ୍ ଫୋଲ୍ଡର {path} ରେ ସେଟ୍ ହେଲା',
  'syncFolderPickFailed': 'ଫୋଲ୍ଡର ବାଛିପାରିଲୁ ନାହିଁ: {error}',
  'syncChooseFolderTitle': 'ସିଙ୍କ୍ ଫୋଲ୍ଡର ବାଛନ୍ତୁ',
  'syncSnapshotsTitle': 'ସ୍ନାପସଟ୍',
  'syncCreateSnapshot': 'ତିଆରି କରନ୍ତୁ',
  'syncSnapshotsSubtitle': 'ସ୍ୱୟଂଚାଳିତ: ଦୈନିକ (7 ରଖାଯାଏ), ସୋମବାର ସାପ୍ତାହିକ (4 ରଖାଯାଏ), 1 ତାରିଖରେ ମାସିକ (6 ରଖାଯାଏ)। ମାନୁଆଲ୍ ସ୍ନାପସଟ୍ କେବେ ସ୍ୱୟଂଚାଳିତ ଭାବେ ଲିଭେ ନାହିଁ।',
  'syncNoSnapshots': 'ଏବେ ପର୍ଯ୍ୟନ୍ତ କୌଣସି ସ୍ନାପସଟ୍ ନାହିଁ।',
  'syncDevicesTitle': 'ଡିଭାଇସ୍',
  'syncDevicesSubtitle': 'ସିଙ୍କ୍ ବନ୍ଦ କରିବାକୁ ଏକ ଡିଭାଇସ୍ ରଦ୍ଦ କରନ୍ତୁ। ତାର ଡାଟା ସେହି ଡିଭାଇସ୍ ରେ ରହିବ କିନ୍ତୁ ଆଉ ମିଶ୍ରିତ ହେବ ନାହିଁ।',
  'syncDeviceLastSeen': 'ଶେଷ ଥର ଦେଖାଯାଇଛି: {date}',
  'syncRevokeDeviceTitle': '"{name}" ରଦ୍ଦ କରନ୍ତୁ?',
  'syncRevokeDeviceBody': 'ଏହି ଡିଭାଇସ୍ ଆଉ ସିଙ୍କ୍ କରିପାରିବ ନାହିଁ। ଏହାର ଲୋକାଲ୍ ଡାଟା ପ୍ରଭାବିତ ହେବ ନାହିଁ।',
  'syncRevoke': 'ରଦ୍ଦ କରନ୍ତୁ',
  'syncSecurityTitle': 'ସୁରକ୍ଷା',
  'syncChangePassphrase': 'ପାସଫ୍ରେଜ୍ ବଦଳାନ୍ତୁ',
  'syncNewRecoveryKey': 'ନୂଆ ରିକଭରି କୀ',
  'syncSecuritySubtitle': 'ଆପଣଙ୍କ ପାସଫ୍ରେଜ୍ ଭଲ୍ଟ ଖୋଲେ। ଯଦି ଆପଣ ପାସଫ୍ରେଜ୍ ଭୁଲିଯାଆନ୍ତି କିମ୍ବା ଆପ୍ ପୁଣି ଇନଷ୍ଟଲ୍ କରନ୍ତି, ତେବେ 24-ଶବ୍ଦର ରିକଭରି କୀ ସବୁକିଛି ଫେରାଇପାରେ। ଏହାକୁ ଅଫଲାଇନ୍ ସୁରକ୍ଷିତ ଭାବେ ରଖନ୍ତୁ।',
  'syncCurrentPassphrase': 'ବର୍ତ୍ତମାନ ପାସଫ୍ରେଜ୍',
  'syncNewPassphrase': 'ନୂଆ ପାସଫ୍ରେଜ୍',
  'syncConfirmNewPassphrase': 'ନୂଆ ପାସଫ୍ରେଜ୍ ନିଶ୍ଚିତ କରନ୍ତୁ',
  'syncAtLeast8Chars': 'କମରୁ କମ 8 ଅକ୍ଷର',
  'syncMustMatch': 'ମେଳ ହେବା ଆବଶ୍ୟକ',
  'syncPassphraseChanged': 'ପାସଫ୍ରେଜ୍ ବଦଳିଗଲା',
  'syncNewRecoveryKeyTitle': 'ନୂଆ ରିକଭରି କୀ — ଏହାକୁ ସେଭ୍ କରନ୍ତୁ!',
  'syncSavedRecoveryKey': 'ମୁଁ ଏହାକୁ ସେଭ୍ କରିଛି',
  'syncDangerZoneTitle': 'ବିପଦ ଅଞ୍ଚଳ',
  'syncDangerZoneSubtitle': 'ଏହି କାର୍ଯ୍ୟଗୁଡ଼ିକ ଅପରିବର୍ତ୍ତନୀୟ। କ୍ଲାଉଡ୍ ଡାଟା ଲିଭାଇବା ସିଙ୍କ୍ ଫୋଲ୍ଡରରୁ ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ଲବ୍ ହଟାଇଦିଏ। ଖାତା ଲିଭାଇବା ଲୋକାଲ୍ ଭଲ୍ଟ ମଧ୍ୟ ଲିଭାଇଦିଏ ଏବଂ ଇଚ୍ଛାଧୀନ ଭାବେ ସମସ୍ତ ଲୋକାଲ୍ ଆର୍ଥିକ ଡାଟା ଲିଭାଇପାରେ।',
  'syncDeleteCloudData': 'କ୍ଲାଉଡ୍ ଡାଟା ଲିଭାନ୍ତୁ',
  'syncDeleteAccount': 'ଖାତା ଲିଭାନ୍ତୁ (DPDP)',
  'syncDeleteCloudDataConfirm': 'ଏହା ସିଙ୍କ୍ ଫୋଲ୍ଡରରୁ ସମସ୍ତ ଏନକ୍ରିପ୍ଟେଡ୍ ସିଙ୍କ୍ ଡାଟା ହଟାଇଦିଏ। ଆପଣଙ୍କ ଲୋକାଲ୍ ଆର୍ଥିକ ଡାଟା ପ୍ରଭାବିତ ହେବ ନାହିଁ। ସିଙ୍କ୍ ଅକ୍ଷମ ହୋଇଯିବ। ପରେ ନୂଆ ଭଲ୍ଟ ସେଟ୍ କରି ଏହାକୁ ପୁଣି ସକ୍ଷମ କରିପାରିବେ।',
  'syncCloudDataDeleted': 'କ୍ଲାଉଡ୍ ଡାଟା ଲିଭାଗଲା। ସିଙ୍କ୍ ଅକ୍ଷମ ହେଲା।',
  'syncDeleteAccountConfirm1': 'ଏହା କ୍ଲାଉଡ୍ ଡାଟା ଓ ଲୋକାଲ୍ ସିଙ୍କ୍ ଭଲ୍ଟ ଉଭୟ ଲିଭାଇଦିଏ। ଇଚ୍ଛାଧୀନ ଭାବେ, ଏହା ସମସ୍ତ ଲୋକାଲ୍ ଆର୍ଥିକ ଡାଟା (କାରବାର, ଖାତା, ଲୋନ୍, ସମ୍ପତ୍ତି ଇତ୍ୟାଦି) ମଧ୍ୟ ଲିଭାଇପାରେ। ଏହା DPDP ଆଇନର "ବିସରିବାର ଅଧିକାର" କାର୍ଯ୍ୟ।',
  'syncWipeLocalDataTitle': 'ଲୋକାଲ୍ ଆର୍ଥିକ ଡାଟା ମଧ୍ୟ ଲିଭାନ୍ତୁ?',
  'syncWipeLocalDataConfirm': 'ଯଦି ଆପଣ ନିଶ୍ଚିତ କରନ୍ତି, ଏହି ଡିଭାଇସ୍ ରେ ସବୁକିଛି ଲିଭିଯିବ: କାରବାର, ଖାତା, ଲୋନ୍, ସମ୍ପତ୍ତି, ଲକ୍ଷ୍ୟ ଇତ୍ୟାଦି। ଏହାକୁ ପୂର୍ବବତ୍ କରିପାରିବା ସମ୍ଭବ ନୁହେଁ। ଲୋକାଲ୍ ଡାଟା ରଖିବାକୁ "ନା" ବାଛନ୍ତୁ କିନ୍ତୁ ସିଙ୍କ୍/ଖାତା ଲିଭାନ୍ତୁ।',
  'syncAccountDeletedAll': 'ଖାତା ଲିଭାଗଲା। ସମସ୍ତ ଡାଟା ଲିଭିଗଲା।',
  'syncAccountDeletedLocal': 'ଖାତା ଲିଭାଗଲା। ଲୋକାଲ୍ ଡାଟା ରଖାଗଲା।',
  'syncAreYouSure': 'ଆପଣ ଆପଣା ନିଶ୍ଚିତ କି?',
  'syncTypeDeleteToConfirm': 'ନିଶ୍ଚିତ କରିବାକୁ "DELETE" ଟାଇପ୍ କରନ୍ତୁ।',
  'syncConfirm': 'ନିଶ୍ଚିତ କରନ୍ତୁ',
  'syncDelete': 'DELETE',
  'syncChange': 'ବଦଳାନ୍ତୁ',
  'syncErrorDetails': 'ତ୍ରୁଟି: {error}',
  'syncChipNotSynced': 'ସିଙ୍କ୍ ହୋଇନାହିଁ',
  'syncFailedLabel': 'ବିଫଳ',
  'syncChipSynced': 'ସିଙ୍କ୍ ହୋଇଛି',
  'syncChipIdle': 'ନିଷ୍କ୍ରିୟ',
  'syncChipLoading': 'ଲୋଡ୍ ହେଉଛି...',
  'syncSnapshotCreated': 'ସ୍ନାପସଟ୍ ତିଆରି ହେଲା: {file}',
  'syncActionFailed': 'ବିଫଳ: {error}',
  'syncTransactionsCount': '{count} କାରବାର',
  'syncRestore': 'ରିଷ୍ଟୋର୍ କରନ୍ତୁ',
  'syncExportFile': 'ଫାଇଲ୍ ଏକ୍ସପୋର୍ଟ କରନ୍ତୁ',
  'syncDeleteAction': 'ଲିଭାନ୍ତୁ',
  'syncRestoredFromSnapshot': 'ସ୍ନାପସଟ୍ ରୁ ରିଷ୍ଟୋର୍ ହେଲା',
  'syncSaveSnapshot': 'ସ୍ନାପସଟ୍ ସେଭ୍ କରନ୍ତୁ',
  'syncSnapshotExported': 'ସ୍ନାପସଟ୍ ଏକ୍ସପୋର୍ଟ ହେଲା',
  'syncExportCancelled': 'ଏକ୍ସପୋର୍ଟ ବାତିଲ୍ ହେଲା',
  'syncSnapshotDeleted': 'ସ୍ନାପସଟ୍ ଲିଭାଗଲା',
  'syncDeleteSnapshotTitle': 'ସ୍ନାପସଟ୍ ଲିଭାନ୍ତୁ?',
  'syncDeleteSnapshotBody': 'ଏହାକୁ ପୂର୍ବବତ୍ କରିପାରିବା ସମ୍ଭବ ନୁହେଁ।',
  'syncThisDeviceSuffix': ' (ଏହି ଡିଭାଇସ୍)',
  'syncDeviceRevoked': 'ଡିଭାଇସ୍ ରଦ୍ଦ ହେଲା',
  'syncKindDaily': 'ଦୈନିକ',
  'syncKindWeekly': 'ସାପ୍ତାହିକ',
  'syncKindMonthly': 'ମାସିକ',
  'syncKindManual': 'ମାନୁଆଲ୍',
  'syncPairTitle': 'ଏହି ଡିଭାଇସ୍ ଯୋଡ଼ନ୍ତୁ',
  'syncPairBody': 'ଆପଣଙ୍କ ପାଖରେ ଅନ୍ୟ ଫୋନରେ ଆଗରୁ ଧନ ଡାଏରୀ ଅଛି କି? ଆପଣଙ୍କ ପାସଫ୍ରେଜ୍ କିମ୍ବା 24-ଶବ୍ଦ ରିକଭରି କି ବ୍ୟବହାର କରି ଏହି ଡିଭାଇସ୍‌କୁ ସେହି ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍ ସହ ଯୋଡ଼ନ୍ତୁ।',
  'syncPairButton': 'ବିଦ୍ୟମାନ ଡିଭାଇସ୍ ସହ ଯୋଡ଼ନ୍ତୁ',
  'syncPairFolderLabel': 'ବ୍ୟାକଅପ୍ ଫୋଲ୍ଡର',
  'syncPairFolderHint': 'ଆପଣଙ୍କ ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍ (vault.json) ଥିବା ଫୋଲ୍ଡର ବାଛନ୍ତୁ',
  'syncPairFolderPick': 'ଫୋଲ୍ଡର ବାଛନ୍ତୁ',
  'syncPairFolderPicked': 'ଫୋଲ୍ଡର: {path}',
  'syncPairUseRecovery': 'ଏହା ବଦଳରେ ରିକଭରି କି ବ୍ୟବହାର କରନ୍ତୁ',
  'syncPairUnlock': 'ଯୋଡ଼ନ୍ତୁ ଏବଂ ସିଙ୍କ୍ କରନ୍ତୁ',
  'syncPairSuccess': 'ଡିଭାଇସ୍ ଯୋଡ଼ିହେଲା! ଆପଣଙ୍କ ଡାଟା ଆସୁଛି…',
  'syncPairFailed': 'ଯୋଡ଼ିବାରେ ବିଫଳ: {error}',
  'syncPairErrNoVault': 'ସେହି ଫୋଲ୍ଡରରେ କୌଣସି ଏନକ୍ରିପ୍ଟେଡ୍ ବ୍ୟାକଅପ୍ ମିଳିଲା ନାହିଁ। ଯେଉଁ ଫୋଲ୍ଡରରେ ଆପଣଙ୍କ vault.json ଅଛି ସେହି ଫୋଲ୍ଡର ବାଛନ୍ତୁ।',
  'syncPairFolderRequired': 'ପ୍ରଥମେ ବ୍ୟାକଅପ୍ ଫୋଲ୍ଡର ବାଛନ୍ତୁ।',
  'importPickerFailed': 'ଫାଇଲ୍ ପିକର୍ ଖୋଲି ପାରିଲୁ ନାହିଁ: {error}',
  'importReadFileFailed': 'ସେହି ଫାଇଲ୍ ପଢ଼ି ପାରିଲୁ ନାହିଁ: {error}',
  'importImportFailed': 'ସେହି କାରବାରଗୁଡ଼ିକ ଆମଦାନୀ କରି ପାରିଲୁ ନାହିଁ: {error}',
  'importComplete': 'ଆମଦାନୀ ସମ୍ପୂର୍ଣ୍ଣ',
  'importSnackImported': '{count} କାରବାର ଆମଦାନୀ ହେଲା',
  'importSnackNewCategories': '{count} ନୂଆ ବର୍ଗ',
  'importSnackDuplicatesSkipped': '{count} ନକଲ ଛାଡ଼ ଦିଆଗଲା',
  'importSnackAddedCount': '{count} କାରବାର ଯୋଡ଼ା ଗଲା',
  'importSnackAddedCategories': '{count} ବର୍ଗ ତିଆରି ହେଲା',
  'importRemovedCount': '{count} ଆମଦାନୀ ହୋଇଥିବା କାରବାର ହଟାଗଲା।',
  'importUndoImport': 'ଆମଦାନୀ ପୂର୍ବବତ୍ କରନ୍ତୁ',
  'importCustomSuffix': ' (କଷ୍ଟମ୍)',
  'importTapBrowse': 'ଫୋନ୍ ବ୍ରାଉଜ୍ କରିବାକୁ ଟ୍ୟାପ୍ କରନ୍ତୁ',
  'importTapDifferentFile': 'ଅନ୍ୟ ଫାଇଲ୍ ବାଛିବାକୁ ଟ୍ୟାପ୍ କରନ୍ତୁ',
  'importReading': 'ଆପଣଙ୍କ ବିବରଣୀ ପଢ଼ୁଛୁ…',
  'importReadyCount': '{count} କାରବାର ପ୍ରସ୍ତୁତ',
  'importNothingToImport': 'ଆମଦାନୀ କରିବାକୁ କିଛି ନାହିଁ',
  'importAlreadyInApp': 'ପୂର୍ବରୁ ଆପ୍‌ରେ ଅଛି',
  'importSkippedCount': '{count} ଛାଡ଼ ଦିଆଗଲା',
  'importSkipDuplicates': 'ନକଲ ଛାଡ଼ନ୍ତୁ',
  'importSkipDuplicatesSubtitle':
      'ପୂର୍ବରୁ ଥିବା କାରବାର ସହ ମେଳ ଖାଉଥିବା ଧାଡ଼ି ଅଣଦେଖା କରନ୍ତୁ',
  'importOneTransaction': '1 କାରବାର ଆମଦାନୀ କରନ୍ତୁ',
  'importNTransactions': '{count} କାରବାର ଆମଦାନୀ କରନ୍ତୁ',
  'csvImportIntro':
      'CSV ଫାଇଲ୍‌ରୁ କାରବାର ଆଣନ୍ତୁ। ସ୍ତମ୍ଭଗୁଡ଼ିକ ସ୍ୱୟଂଚାଳିତ ଭାବେ '
      'ଚିହ୍ନଟ ହୁଅନ୍ତି (ଅଲଗା ଡେବିଟ୍/କ୍ରେଡିଟ୍ ରାଶି ସହିତ) କିମ୍ବା ଆପଣ ଏକ '
      'ପ୍ରିସେଟ୍ ବାଛିପାରିବେ। କିଛି ଅପଲୋଡ୍ ହୁଏ ନାହିଁ।',
  'csvImportPickerTitle': 'CSV ବିବରଣୀ ବାଛନ୍ତୁ',
  'csvImportReadCsvFailed': 'ସେହି CSV ପଢ଼ି ପାରିଲୁ ନାହିଁ: {error}',
  'csvImportEmptyFile': 'ସେହି ଫାଇଲ୍ ଖାଲି ଅଛି।',
  'csvImportChooseBeforeMap': 'ସ୍ତମ୍ଭ ମ୍ୟାପ୍ କରିବା ପୂର୍ବରୁ ଏକ CSV ଫାଇଲ୍ ବାଛନ୍ତୁ।',
  'csvImportPresetLabel': 'CSV ଫର୍ମାଟ୍ ପ୍ରିସେଟ୍',
  'csvImportPresetHelper':
      'ଆପଣଙ୍କ CSV ଏକ୍ସପୋର୍ଟ ଫର୍ମାଟ୍ ସହ ମେଳ ଖାଉଥିବା ପ୍ରିସେଟ୍ ବାଛନ୍ତୁ',
  'csvImportAutoDetect': 'ସ୍ତମ୍ଭ ସ୍ୱୟଂଚାଳିତ ଭାବେ ଚିହ୍ନଟ କରନ୍ତୁ',
  'csvImportEditMapping': 'ସ୍ତମ୍ଭ ମ୍ୟାପିଂ ସମ୍ପାଦନ କରନ୍ତୁ',
  'csvImportCustomiseColumns': 'ସ୍ତମ୍ଭ ଅନୁକୂଳନ କରନ୍ତୁ',
  'csvImportChooseFile': 'CSV ଫାଇଲ୍ ବାଛନ୍ତୁ',
  'csvImportRowsInFile': 'ଫାଇଲ୍‌ରେ ଧାଡ଼ି',
  'csvImportRowsNeedFix': 'ଠିକ୍ କରିବାକୁ ଥିବା ଧାଡ଼ି',
  'csvImportNewCategories': 'ନୂଆ ବର୍ଗ',
  'csvImportUnknownAccountRows': 'ଅଜ୍ଞାତ ଖାତା ଥିବା ଧାଡ଼ି',
  'csvImportFooter':
      'ଖାତା ଓ ବର୍ଗଗୁଡ଼ିକ ନାମ ଅନୁସାରେ ମିଳାଯାଏ। ଅଜ୍ଞାତ ଖାତା ଆପଣଙ୍କ '
      'ପ୍ରଥମ ଖାତାରେ ପଡ଼େ; ଅଜ୍ଞାତ ବର୍ଗ ତିଆରି ହୁଏ। ରାଶିଗୁଡ଼ିକ ଫାଇଲ୍‌ରେ '
      'ଲେଖା ଅନୁସାରେ ହିଁ ଆମଦାନୀ ହୁଏ।',
  'pdfImportTitle': 'ବ୍ୟାଙ୍କ ବିବରଣୀ ଆମଦାନୀ କରନ୍ତୁ',
  'pdfImportIntro':
      'ଆପ୍ ବିବରଣୀର ଟେକ୍ସଟ୍ ସ୍ତରକୁ ଏହି ଫୋନ୍‌ରେ ହିଁ ପଢ଼େ। କିଛି '
      'ଅପଲୋଡ୍ ହୁଏ ନାହିଁ। ସ୍କାନ୍ କରାଯାଇଥିବା କେବଳ-ଛବି PDF ସମର୍ଥିତ ନୁହେଁ '
      '— ସେଥିପାଇଁ ନିଜ ବ୍ୟାଙ୍କରୁ CSV ଏକ୍ସପୋର୍ଟ କରନ୍ତୁ।',
  'pdfImportPickerTitle': 'ବିବରଣୀ PDF ବାଛନ୍ତୁ',
  'pdfImportCreateAccount':
      'ବିବରଣୀ ଆମଦାନୀ କରିବା ପୂର୍ବରୁ ଅତି କମରେ ଗୋଟିଏ ଖାତା ତିଆରି କରନ୍ତୁ।',
  'pdfImportPasswordRequired': 'ଏହି PDF ପଢ଼ିବାକୁ ପାସୱାର୍ଡ ଆବଶ୍ୟକ।',
  'pdfImportReadFailed': 'ସେହି ବିବରଣୀ ପଢ଼ି ପାରିଲୁ ନାହିଁ: {error}',
  'pdfImportPasswordTitle': 'PDF ପାସୱାର୍ଡ ଦ୍ୱାରା ସୁରକ୍ଷିତ',
  'pdfImportPasswordBody':
      'ଏହି ବିବରଣୀ ଆମଦାନୀ କରିବାକୁ ଦୟାକରି PDF ପାସୱାର୍ଡ ଦିଅନ୍ତୁ।',
  'pdfImportPasswordLabel': 'ପାସୱାର୍ଡ',
  'pdfImportUnlock': 'ଅନଲକ୍ କରନ୍ତୁ',
  'pdfImportStatementAccount': 'ବିବରଣୀ ଖାତା',
  'pdfImportBankLayout': 'ବ୍ୟାଙ୍କ ଲେଆଉଟ୍',
  'pdfImportBankLayoutHelper':
      'ଆପଣଙ୍କ ବିବରଣୀ ଫର୍ମାଟ୍ ସହ ମେଳ ଖାଉଥିବା ପ୍ରିସେଟ୍ ବାଛନ୍ତୁ',
  'pdfImportChooseFile': 'ବିବରଣୀ PDF ବାଛନ୍ତୁ',
  'pdfImportRowsInStatement': 'ବିବରଣୀରେ ଧାଡ଼ି',
  'pdfImportRowsCouldNotRead': 'ଯେଉଁ ଧାଡ଼ି ପଢ଼ି ହେଲା ନାହିଁ',
  'pdfImportFooter':
      'ରାଶି, ତାରିଖ ଓ ବିବରଣୀ PDF ରୁ ପଢ଼ାଯାଇ କିଛି ସେଭ୍ ହେବା ପୂର୍ବରୁ '
      'ଉପରେ ଦେଖାଯାଏ। ଅଜ୍ଞାତ ବର୍ଣ୍ଣନା ନୋଟ୍ ଭାବେ ରହେ; ଆପଣ ପରେ ସେଗୁଡ଼ିକୁ '
      'ପୁନଃ ବର୍ଗୀକରଣ କରିପାରିବେ।',
  'csvMappingTitle': 'ସ୍ତମ୍ଭ ମ୍ୟାପିଂ',
  'csvMappingIntro':
      'ଆପ୍‌କୁ କୁହନ୍ତୁ କେଉଁ ସ୍ତମ୍ଭ କେଉଁ ଫିଲ୍ଡ ପାଇଁ, ତାପରେ ମ୍ୟାପିଂ ସେଭ୍ '
      'କରନ୍ତୁ ଯାହା ପରବର୍ତ୍ତୀ ଆମଦାନୀ ଏକ ଟ୍ୟାପ୍‌ରେ ହୋଇପାରିବ।',
  'csvMappingPresetName': 'ପ୍ରିସେଟ୍ ନାମ',
  'csvMappingPresetNameHint': 'ଉଦା. HDFC ସଞ୍ଚୟ CSV',
  'csvMappingFirstRowHeader': 'ପ୍ରଥମ ଧାଡ଼ି ହେଡର୍ ଅଟେ',
  'csvMappingFirstRowHeaderSub':
      'ପ୍ରଥମ ଧାଡ଼ିରେ ସ୍ତମ୍ଭ ନାମ ଥିଲେ ତାହାକୁ ଛାଡ଼ି ଦିଅନ୍ତୁ',
  'csvMappingTooFewColumns':
      'ଏହି ଫାଇଲ୍‌ରେ ଚାରିଟିରୁ କମ୍ ସ୍ତମ୍ଭ ଅଛି, ତେଣୁ ଏହାକୁ ତାରିଖ, ପ୍ରକାର, '
      'ରାଶି ଓ ଖାତା ସହ ମ୍ୟାପ୍ କରିହେବ ନାହିଁ।',
  'csvMappingDateColumn': 'ତାରିଖ ସ୍ତମ୍ଭ',
  'csvMappingTypeColumn': 'ପ୍ରକାର ସ୍ତମ୍ଭ',
  'csvMappingAmountColumn': 'ରାଶି ସ୍ତମ୍ଭ',
  'csvMappingAccountColumn': 'ଖାତା ସ୍ତମ୍ଭ',
  'csvMappingCategoryColumn': 'ବର୍ଗ ସ୍ତମ୍ଭ',
  'csvMappingToAccountColumn': 'ପ୍ରାପ୍ତି ଖାତା ସ୍ତମ୍ଭ (ସ୍ଥାନାନ୍ତର)',
  'csvMappingNoteColumn': 'ନୋଟ୍ ସ୍ତମ୍ଭ',
  'csvMappingMerchantColumn': 'ବ୍ୟବସାୟୀ ସ୍ତମ୍ଭ',
  'csvMappingDateFormat': 'ତାରିଖ ଫର୍ମାଟ୍',
  'csvMappingTypeNote':
      'ପ୍ରକାରରେ Expense, Income କିମ୍ବା Transfer ଥିବା ଆବଶ୍ୟକ। ରାଶିଗୁଡ଼ିକ '
      'ଯୁକ୍ତାତ୍ମକ ସଂଖ୍ୟା; ପ୍ରକାର ସ୍ତମ୍ଭ ଦିଶା ନିର୍ଣ୍ଣୟ କରେ।',
  'csvMappingSavePreset': 'ପ୍ରିସେଟ୍ ସେଭ୍ କରନ୍ତୁ',
  'csvMappingDeletePreset': 'ପ୍ରିସେଟ୍ ଲିଭାନ୍ତୁ',
  'csvMappingDeleteTitle': 'ପ୍ରିସେଟ୍ ଲିଭାନ୍ତୁ?',
  'csvMappingDeleteBody': '“{name}” ଏହି ଡିଭାଇସ୍‌ରୁ ହଟାଇ ଦିଆଯିବ।',
  'csvMappingNone': 'କିଛି ନାହିଁ',
  'csvMappingColumnN': 'ସ୍ତମ୍ଭ {n}',
  'csvMappingSaveFailed': 'ଏହି ପ୍ରିସେଟ୍ ସେଭ୍ କରି ପାରିଲୁ ନାହିଁ: {error}',
  'csvMappingDeleteFailed': 'ଏହି ପ୍ରିସେଟ୍ ଲିଭାଇ ପାରିଲୁ ନାହିଁ: {error}',
  'textImportTitle': 'ଏକ ଦେୟ ସନ୍ଦେଶ ପେଷ୍ଟ୍ କରନ୍ତୁ',
  'textImportSubtitle': 'ସନ୍ଦେଶ ଆପଣ ବାଛନ୍ତି। ଏହା ଏହି ଫୋନ୍‌ରେ ହିଁ ପାର୍ସ ହୁଏ।',
  'textImportHint':
      'ଉଦା. Rs.500.00 debited from A/c XX1234 to VPA '
      'swiggy@ybl on 12-11-26',
  'textImportPasteTooltip': 'କ୍ଲିପବୋର୍ଡରୁ ପେଷ୍ଟ୍ କରନ୍ତୁ',
  'textImportPrivacy':
      'କିଛି ଅପଲୋଡ୍ ହୁଏ ନାହିଁ। OTP, ବିଫଳ ଦେୟ ଓ ପ୍ରଚାର ସନ୍ଦେଶ ଅଣଦେଖା ହୁଏ।',
  'textImportClipboardEmpty': 'ଆପଣଙ୍କ କ୍ଲିପବୋର୍ଡ ଖାଲି ଅଛି।',
  'textImportPasteFirst': 'ପ୍ରଥମେ ଏକ ବ୍ୟାଙ୍କ କିମ୍ବା UPI ସନ୍ଦେଶ ପେଷ୍ଟ୍ କରନ୍ତୁ।',
  'textImportNoMatch':
      'କୋଣସି ସ୍ପଷ୍ଟ ଡେବିଟ୍ କିମ୍ବା କ୍ରେଡିଟ୍ ମିଳିଲା ନାହିଁ। ସନ୍ଦେଶ ଯାଞ୍ଚ କରି '
      'ପୁଣି ଚେଷ୍ଟା କରନ୍ତୁ, କିମ୍ବା ଏଣ୍ଟ୍ରି ମାନୁଆଲ୍ ଭାବେ ଯୋଡ଼ନ୍ତୁ।',
  'textImportPaste': 'ପେଷ୍ଟ୍ କରନ୍ତୁ',
  'textImportFind': 'କାରବାର ଖୋଜନ୍ତୁ',
  'textImportReviewAdd': 'ସମୀକ୍ଷା ଓ ଯୋଡ଼ନ୍ତୁ',
  'voiceTitle': 'ଭଏସ୍ ଏଣ୍ଟ୍ରି',
  'voiceListening': 'ଶୁଣୁଛୁ…',
  'voiceSpeakNow': 'ବର୍ତ୍ତମାନ କୁହନ୍ତୁ…',
  'voiceFinalResult': 'ଅନ୍ତିମ ଫଳାଫଳ',
  'voiceKindExpense': 'ଖର୍ଚ୍ଚ',
  'voiceKindIncome': 'ଆୟ',
  'voiceKindTransfer': 'ସ୍ଥାନାନ୍ତର',
  'voiceCategoryLabel': 'ବର୍ଗ',
  'voiceToAccountLabel': 'ପ୍ରାପ୍ତି ଖାତା',
  'voiceNoteLabel': 'ନୋଟ୍',
  'voiceSpeechUnavailable':
      'ବାକ୍ ଚିହ୍ନଟ ଉପଲବ୍ଧ ନାହିଁ। ମାଇକ୍ରୋଫୋନ୍ ଅନୁମତି ଯାଞ୍ଚ କରନ୍ତୁ ଏବଂ '
      'ଭାଷା ପ୍ୟାକ୍ ଇନଷ୍ଟଲ୍ କରନ୍ତୁ।',
  'voiceTrySaying': 'ଏପରି କହିବାକୁ ଚେଷ୍ଟା କରନ୍ତୁ:',
  'voiceTapMicSay': 'ମାଇକ୍ ଟ୍ୟାପ୍ କରି କୁହନ୍ତୁ:',
  'voiceTapToStop': 'ବନ୍ଦ କରିବାକୁ ଟ୍ୟାପ୍ କରନ୍ତୁ',
  'voiceTapToSpeak': 'କହିବାକୁ ଟ୍ୟାପ୍ କରନ୍ତୁ',
  'voiceEdit': 'ସମ୍ପାଦନ କରନ୍ତୁ',
  'voiceSaveAmount': '{amount} ସେଭ୍ କରନ୍ତୁ',
  'voiceOpenQuickEntry': 'କ୍ୱିକ୍ ଏଣ୍ଟ୍ରିରେ ଖୋଲନ୍ତୁ',
  'voiceNoAccount': 'ପ୍ରଥମେ ଏକ ଖାତା ଯୋଡ଼ନ୍ତୁ',
  'voiceSecondAccount': 'ସ୍ଥାନାନ୍ତର ପାଇଁ ଦ୍ୱିତୀୟ ଖାତା ଯୋଡ଼ନ୍ତୁ',
  'voicePickCategory': 'ଦୟାକରି ପ୍ରଥମେ ଏକ ବର୍ଗ ବାଛନ୍ତୁ',
  'voiceSaved': '{kind} {amount} ସେଭ୍ ହେଲା',
  'csvInvalid':
      'ଏହି ଫାଇଲ୍ CSV ଭାବେ ପଢ଼ି ହେଲା ନାହିଁ। ଆପ୍‌ରୁ ଏକ ବିବରଣୀ ଏକ୍ସପୋର୍ଟ କରି '
      'ସେହି ଫାଇଲ୍ ଚେଷ୍ଟା କରନ୍ତୁ।',
  'csvEmpty': 'CSV ଫାଇଲ୍ ଖାଲି ଅଛି।',
  'csvMissingColumns':
      'ଏହି CSV ପାଇଁ ତାରିଖ, ଖାତା ଓ ରାଶି ସ୍ତମ୍ଭ ଆବଶ୍ୟକ। ଆପ୍‌ର ନିଜ CSV ଏକ୍ସପୋର୍ଟ, '
      'ଏକ ପ୍ରିସେଟ୍ ବ୍ୟବହାର କରନ୍ତୁ, କିମ୍ବା ସ୍ତମ୍ଭଗୁଡ଼ିକ ନିଜେ ମ୍ୟାପ୍ କରନ୍ତୁ।',
  'csvNoAccounts':
      'କାରବାର ଆମଦାନୀ କରିବା ପୂର୍ବରୁ ଅତି କମରେ ଗୋଟିଏ ଖାତା ତିଆରି କରନ୍ତୁ।',
  'pdfEmpty': 'ସେହି ଫାଇଲ୍ ଖାଲି ଅଛି।',
  'pdfNotPdf': 'ସେହି ଫାଇଲ୍ ଏକ PDF ନୁହେଁ।',
  'pdfNoText':
      'କୌଣସି ଚୟନଯୋଗ୍ୟ ଟେକ୍ସଟ୍ ମିଳିଲା ନାହିଁ। ଏହା ସ୍କାନ୍ କରାଯାଇଥିବା PDF ହେଲେ, '
      'ନିଜ ବ୍ୟାଙ୍କରୁ CSV ଏକ୍ସପୋର୍ଟ କରି ତାହା ଆମଦାନୀ କରନ୍ତୁ।',
  'pdfFontEncoding':
      'ଏହି ବିବରଣୀ ଏପରି ଫଣ୍ଟ ଏନକୋଡିଂ ବ୍ୟବହାର କରେ ଯାହା ଆପ୍ ଏବେ ପଢ଼ି ପାରିବ '
      'ନାହିଁ। ନିଜ ବ୍ୟାଙ୍କରୁ CSV ଏକ୍ସପୋର୍ଟ କରି ତାହା ଆମଦାନୀ କରନ୍ତୁ।',
  'pdfPassword':
      'ଏହି PDF ପାସୱାର୍ଡ ଦ୍ୱାରା ସୁରକ୍ଷିତ। ଏହାକୁ ଆମଦାନୀ କରିବାକୁ ଦୟାକରି ପାସୱାର୍ଡ ଦିଅନ୍ତୁ।',
  'pdfReadError': 'PDF ପଢ଼ି ପାରିଲୁ ନାହିଁ: {error}',
  'pdfNoAccount': 'ଏହି ବିବରଣୀ ପାଇଁ ଏକ ଖାତା ବାଛନ୍ତୁ।',
  'pdfNoRows':
      'ଏହି ବିବରଣୀର ଧାଡ଼ିଗୁଡ଼ିକ ସହ କୌଣସି କାରବାର ମେଳ ଖାଇଲା ନାହିଁ। ଲେଆଉଟ୍ '
      'ଅସାଧାରଣ ହେଲେ, ନିଜ ବ୍ୟାଙ୍କରୁ CSV ଏକ୍ସପୋର୍ଟ କରି ତାହା ଆମଦାନୀ କରନ୍ତୁ।',
  'smsAccessNotGranted': 'SMS ପ୍ରବେଶ ଦିଆଯାଇ ନାହିଁ।',
  'smsReadFailed': 'SMS ପଢ଼ି ପାରିଲୁ ନାହିଁ: {error}',
  'smsReadPermissionDenied':
      'SMS ପ୍ରବେଶ ଅନୁମତି ନାହିଁ। ଦେୟ ସନ୍ଦେଶ ସ୍କାନ୍ କରିବାକୁ ଏହା ଦିଅନ୍ତୁ।',
  'smsReadUnsupported': 'ଏହି ବିଲ୍ଡରେ SMS କ୍ୟାପଚର ଉପଲବ୍ଧ ନାହିଁ।',
  'smsReadFailedCode': 'SMS ପଢ଼ି ପାରିଲୁ ନାହିଁ ({code})।',
  'smsScanWindow': 'ସ୍କାନ୍ ଅବଧି',
  'smsAllCaughtUp': 'ସବୁ ଦେଖି ସାରିଲୁ',
  'smsNoNewMessages':
      'ଗତ {days} ଦିନରେ କୌଣସି ନୂଆ ବ୍ୟାଙ୍କ କିମ୍ବା UPI ଦେୟ ସନ୍ଦେଶ ମିଳିଲା ନାହିଁ।',
  'smsImportMessageTitle': 'ଏକ ଦେୟ ସନ୍ଦେଶ ଆମଦାନୀ କରନ୍ତୁ',
  'smsPasteOnlyBody':
      'ବ୍ୟାଙ୍କ କିମ୍ବା UPI ସନ୍ଦେଶ କପି କରନ୍ତୁ, ତାପରେ ଏଠାରେ ପେଷ୍ଟ୍ କରନ୍ତୁ — କିମ୍ବା '
      'Messages କିମ୍ବା WhatsApp ରୁ ସିଧା Dhan Diary କୁ ସେୟାର୍ କରନ୍ତୁ। ଆପ୍ କେବଳ '
      'ଆପଣ ବାଛିଥିବା ସନ୍ଦେଶ ପଢ଼େ, ଏହାକୁ ଏହି ଫୋନ୍‌ରେ ପାର୍ସ କରେ, ଏବଂ ସେଭ୍ କରିବା '
      'ପୂର୍ବରୁ ନିଶ୍ଚିତ କରିବାକୁ କହେ।',
  'smsPasteMessage': 'ସନ୍ଦେଶ ପେଷ୍ଟ୍ କରନ୍ତୁ',
  'smsNoPermissionRequested': 'ଏହି ବିଲ୍ଡରେ କୌଣସି SMS ଅନୁମତି ମଗାଯାଏ ନାହିଁ।',
  'smsAccessOffDrafts':
      'SMS ପ୍ରବେଶ ବନ୍ଦ ଅଛି। ଏହି ସେଭ୍ ହୋଇଥିବା ଡ୍ରାଫ୍ଟଗୁଡ଼ିକ ଏବେ ବି ଏହି ଫୋନ୍‌ରେ ଅଛି।',
  'smsMessagesFoundOne': '{count} ଟି ଦେୟ ସନ୍ଦେଶ ମିଳିଲା',
  'smsMessagesFoundMany': '{count} ଦେୟ ସନ୍ଦେଶମାନ ମିଳିଲା',
  'smsLastDaysParsed':
      'ଗତ {days} ଦିନ · ଡିଭାଇସ୍‌ରେ ପାର୍ସ ଓ ସେଭ୍ · କିଛି ଅପଲୋଡ୍ ନାହିଁ',
  'smsReadOnlyBullet':
      'କେବଳ-ପଠନ ପ୍ରବେଶ — ସନ୍ଦେଶ କେବେ ପଠାଯାଏ ନାହିଁ କିମ୍ବା ବଦଳାଯାଏ ନାହିଁ।',
  'smsBlockedPermissionHelp':
      'ଯଦି ଆପଣ ପୂର୍ବରୁ ଅନୁମତି ଅଟକାଇଥିଲେ, Android ସେଟିଂସ୍ → ଆପ୍ସ → ଅନୁମତିରେ '
      'Dhan Diary ପାଇଁ SMS ଚାଲୁ କରନ୍ତୁ।',
  'smsRequesting': 'ଅନୁରୋଧ କରାଯାଉଛି…',
  'smsAllowAccess': 'SMS ପ୍ରବେଶ ଅନୁମତି ଦିଅନ୍ତୁ',
  'smsRevokeAnytime':
      'ଆପଣ Android ସେଟିଂସ୍‌ରେ ଯେକୌଣସି ସମୟରେ ପ୍ରବେଶ ପ୍ରତ୍ୟାହାର କରିପାରିବେ।',
  'smsSpent': 'ଖର୍ଚ୍ଚ',
  'smsReceived': 'ପ୍ରାପ୍ତ',
  'smsSenderNotVerified':
      'ପ୍ରେରକ ଚିହ୍ନଟ ହେଲା ନାହିଁ — ଦୟାକରି ଏହି ସନ୍ଦେଶ ଯାଞ୍ଚ କରନ୍ତୁ।',
  'smsSenderTrusted':
      'ପ୍ରେରକଙ୍କୁ ବିଶ୍ୱାସ କରାଗଲା। ଆଗାମୀ ସନ୍ଦେଶ ଯାଞ୍ଚ କରାଯିବ।',
  'smsTrustSender': 'ପ୍ରେରକଙ୍କୁ ବିଶ୍ୱାସ କରନ୍ତୁ',
  'smsTrustRemoved': 'ପ୍ରେରକ ବିଶ୍ୱାସ ହଟାଗଲା।',
  'smsRemoveTrust': 'ବିଶ୍ୱାସ ହଟାନ୍ତୁ',
  'smsSenderBlocked':
      'ପ୍ରେରକ ବ୍ଲକ୍ ହେଲା। ଆଗାମୀ ସନ୍ଦେଶ ଅଣଦେଖା କରାଯିବ।',
  'smsBlockSender': 'ପ୍ରେରକଙ୍କୁ ବ୍ଲକ୍ କରନ୍ତୁ',
  'smsSenderUnblocked': 'ପ୍ରେରକ ଅନବ୍ଲକ୍ ହେଲା।',
  'smsUnblockSender': 'ପ୍ରେରକଙ୍କୁ ଅନବ୍ଲକ୍ କରନ୍ତୁ',
  'smsDismiss': 'ଖାରଜ କରନ୍ତୁ',
  'smsAdd': 'ଯୋଡ଼ନ୍ତୁ',
  // Safe-to-spend breakdown sheet
  'breakdownTitle': 'ସେଫ୍-ଟୁ-ସ୍ପେଣ୍ଡ ବିବରଣୀ',
  'breakdownExplain': 'ଏହି ମାସରେ {daysLeft} ଦିନ ବାକି ({monthLabel})। ଏଠାରେ ଦୈନିକ ସଂଖ୍ୟାର ଗଣନା:',
  'breakdownIncome': 'ଆୟ',
  'breakdownOpeningBalance': 'ଆରମ୍ଭିକ ବକେୟା',
  'breakdownSpent': 'ବର୍ତ୍ତମାନ ପର୍ଯ୍ୟନ୍ତ ଖର୍ଚ୍ଚ',
  'breakdownCommitted': 'ପ୍ରତିବଦ୍ଧ ବହିଗମନ (EMI, କାର୍ଡ ବକେୟା, ରିମାଇଣ୍ଡର)',
  'breakdownSavingsTarget': 'ସଂଚୟ ଲକ୍ଷ୍ୟ',
  'breakdownLeftToSpend': 'ଖର୍ଚ୍ଚ କରିବା ପାଇଁ ବାକି',
  'breakdownPerDay': '{daysLeft} ଦିନ ବାକି → /ଦିନ',
  'belowZeroWarning': 'ଶୂନ୍ୟରୁ ନିମ୍ନକୁ — ଆପଣ ବାକି ଅଛି ତାହାରୁ ଅଧିକ ଖର୍ଚ୍ଚ କରୁଛନ୍ତି।',
  'belowZeroAction': 'ବଜେଟ ସମୀକ୍ଷା କରନ୍ତୁ, ବିବେଚନାତ୍ମକ ଖର୍ଚ୍ଚ କମାନ୍ତୁ, କିମ୍ବା ଆୟ ଯୋଡ଼ନ୍ତୁ।',
  // Manage categories & accounts
  'manageEntitiesTitle': 'ଶ୍ରେଣୀ ଓ ଖାତା',
  'manageEntitiesSubtitle': 'ଶ୍ରେଣୀ ଓ ଖାତା ଯୋଡ଼ନ୍ତୁ, ସମ୍ପାଦନ କରନ୍ତୁ କିମ୍ବା ସଂଗ୍ରହ କରନ୍ତୁ',
  'manageCategoriesTab': 'ଶ୍ରେଣୀ',
  'manageAccountsTab': 'ଖାତା',
  'newCategoryTitle': 'ନୂଆ ଶ୍ରେଣୀ',
  'editCategoryTitle': 'ଶ୍ରେଣୀ ସମ୍ପାଦନ କରନ୍ତୁ',
  'newAccountTitle': 'ନୂଆ ଖାତା',
  'editAccountTitle': 'ଖାତା ସମ୍ପାଦନ କରନ୍ତୁ',
  'categoryKindLabel': 'ପ୍ରକାର',
  'categoryKindExpense': 'ଖର୍ଚ୍ଚ',
  'categoryKindIncome': 'ଆୟ',
  'accountTypeLabel': 'ଖାତା ପ୍ରକାର',
  'entityNameLabel': 'ନାମ',
  'entityNameRequired': 'ଏହାକୁ ଏକ ନାମ ଦିଅନ୍ତୁ',
  'entityEmojiLabel': 'ଆଇକନ୍',
  'entityColorLabel': 'ରଙ୍ଗ',
  'entitySaveAction': 'ସଞ୍ଚୟ କରନ୍ତୁ',
  'entityCreateAction': 'ତିଆରି କରନ୍ତୁ',
  'categoryCreated': 'ଶ୍ରେଣୀ ଯୋଡ଼ାଗଲା',
  'categoryUpdated': 'ଶ୍ରେଣୀ ଅଦ୍ୟତନ ହେଲା',
  'accountCreated': 'ଖାତା ଯୋଡ଼ାଗଲା',
  'accountUpdated': 'ଖାତା ଅଦ୍ୟତନ ହେଲା',
  'archiveAction': 'ସଂଗ୍ରହ କରନ୍ତୁ',
  'unarchiveAction': 'ପୁନଃସ୍ଥାପନ କରନ୍ତୁ',
  'archivedBadge': 'ସଂଗ୍ରହିତ',
  'categoryArchived': 'ଶ୍ରେଣୀ ସଂଗ୍ରହିତ',
  'accountArchived': 'ଖାତା ସଂଗ୍ରହିତ',
  'entityRestored': 'ପୁନଃସ୍ଥାପିତ',
  'manageCategoriesEmpty':
      'ଏପର୍ଯ୍ୟନ୍ତ କୋଣସି ଶ୍ରେଣୀ ନାହିଁ। ଆପଣଙ୍କ ଖର୍ଚ୍ଚ ସଜାଡ଼ିବାକୁ ଗୋଟିଏ ଯୋଡ଼ନ୍ତୁ।',
  'manageAccountsEmpty': 'ଏପର୍ଯ୍ୟନ୍ତ କୋଣସି ଖାତା ନାହିଁ। ଆପଣଙ୍କ ଟଙ୍କା କେଉଁଠି ଅଛି ଯୋଡ଼ନ୍ତୁ।',
  'accountTypeCash': 'ନଗଦ',
  'accountTypeBank': 'ବ୍ୟାଙ୍କ',
  'accountTypeUpi': 'ୟୁପିଆଇ',
  'accountTypeWallet': 'ୱାଲେଟ୍',
  'accountTypeCard': 'କ୍ରେଡିଟ୍ କାର୍ଡ',
  'accountTypeOther': 'ଅନ୍ୟାନ୍ୟ',
};
