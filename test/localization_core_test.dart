import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/prefs/settings_store.dart';
import 'package:dhan_diary/features/profile/profile_page.dart';
import 'package:dhan_diary/features/security/lock_screen.dart';
import 'package:dhan_diary/features/security/pin_widgets.dart';
import 'package:dhan_diary/features/security/security_settings.dart';
import 'package:dhan_diary/features/security/security_store.dart';
import 'package:dhan_diary/features/settings/settings_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';
import 'package:dhan_diary/features/sms_capture/transaction_text_import.dart';
import 'package:dhan_diary/features/voice_entry/voice_entry_sheet.dart';

import 'db_helper.dart';

class _FakeSecrets implements SecretStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

class _FakeBiometrics implements BiometricService {
  bool available = true;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async => false;
}

/// Roadmap B5 phases 1–2: Settings, Profile and security-surface localisation
/// plus native-review readiness guardrails.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final placeholder = RegExp(r'\{[a-zA-Z][a-zA-Z0-9]*\}');

  // Values that intentionally stay the same across languages (brand,
  // autonyms, currency codes/symbols and format acronyms).
  const sameAcrossLanguages = {
    'appName',
    'netWorthTimeframe1M',
    'netWorthTimeframe6M',
    'netWorthTimeframe1Y',
    'navWealth',
    'itemsCount',
    'tipsLangEnglish',
    'tipsLangHindi',
    'tipsLangOdia',
    'shareSummaryHeader',
    'languageEnglish',
    'languageHindi',
    'languageOdia',
    'currencyInr',
    'currencyUsd',
    'csv',
    'pdf',
    'reminderTipXiaomiTitle',
    'reminderTipSamsungTitle',
    'reminderTipOppoTitle',
    'xirr',
    'accTypeUpi',
    'gstFieldGstin',
    'gstFieldHsn',
    'gstFieldCgst',
    'gstFieldSgst',
    'gstFieldIgst',
    'syncDelete',
  };

  group('AppStrings parity (B5 localisation)', () {
    test('every English key has hi/or text with matching placeholders', () {
      final keys = AppStrings.allKeys;
      expect(keys.length, greaterThanOrEqualTo(611));
      final en = AppStrings('en');
      for (final key in keys) {
        final source = en.text(key);
        expect(source, isNotEmpty, reason: key);
        final sourceTokens = placeholder
            .allMatches(source)
            .map((m) => m.group(0))
            .toSet();
        for (final code in ['hi', 'or']) {
          final translated = AppStrings(code).text(key);
          expect(translated, isNotEmpty, reason: '$code:$key');
          expect(
            translated,
            isNot(equals(key)),
            reason: '$code:$key falls back to the raw key',
          );
          final tokens = placeholder
              .allMatches(translated)
              .map((m) => m.group(0))
              .toSet();
          expect(
            tokens,
            sourceTokens,
            reason: '$code placeholder mismatch for $key',
          );
          if (!sameAcrossLanguages.contains(key)) {
            expect(
              translated,
              isNot(equals(source)),
              reason: '$code:$key is still English',
            );
          }
        }
      }
    });

    test('every getter in AppStrings points at a key in all three maps', () {
      // A getter that calls `_t('smsBullet1')` passes the parity test above
      // when the key is missing from every map — the loop never sees it and
      // the UI falls back to the raw key string. Read the source to catch it.
      final source = File('lib/core/i18n/app_strings.dart').readAsStringSync();
      final referenced = RegExp(r"_t\('([A-Za-z0-9_]+)'\)")
          .allMatches(source)
          .map((m) => m.group(1)!)
          .toSet();
      expect(referenced.length, greaterThanOrEqualTo(614));
      final known = AppStrings.allKeys.toSet();
      final missing = referenced.difference(known);
      expect(
        missing,
        isEmpty,
        reason: 'AppStrings getters reference keys missing from maps: $missing',
      );
      // The parity test above guarantees hi/or carry every English key.
    });

    test('SMS capture permission copy is translated', () {
      final hi = AppStrings('hi');
      final or = AppStrings('or');
      expect(hi.smsBullet1, isNot(contains('payment texts')));
      expect(hi.smsBullet2, isNot(contains('Dhan Diary can read')));
      expect(hi.smsOptionalManual, isNot(contains('Optional')));
      expect(or.smsBullet1, isNot(contains('payment texts')));
      expect(or.smsBullet2, isNot(contains('Dhan Diary can read')));
      expect(or.smsDays30, isNot(contains('Last')));
    });

    test('public format fills placeholders for Settings/Profile keys', () {
      for (final code in ['en', 'hi', 'or']) {
        final s = AppStrings(code);
        expect(
          s.format('profileIncome', {'amount': '₹50,000', 'day': '25'}),
          contains('₹50,000'),
        );
        expect(
          s.format('profileIncome', {'amount': '₹50,000', 'day': '25'}),
          contains('25'),
        );
        expect(
          s.format('accentOption', {'n': '1', 'name': s.accentName(0)}),
          contains(s.accentName(0)),
        );
        for (final key in const [
          'profileIncome',
          'accentOption',
          'currentStreak',
          'longestStreak',
          'totalActiveDays',
          'deleteAllFailed',
          'couldNotOpenBrowser',
          'lockTooManyAttempts',
          'lockTryAgainIn',
          'lockResetFailed',
        ]) {
          final params = <String, String>{
            for (final m in placeholder.allMatches(s.text(key)))
              m.group(0)!.substring(1, m.group(0)!.length - 1): 'X',
          };
          final formatted = s.format(key, params);
          expect(
            formatted,
            isNot(contains('{')),
            reason: '$code:$key left a placeholder',
          );
        }
      }
    });

    test(
      'Settings, Profile, security tiles and startup copy are translated',
      () {
        final hi = AppStrings('hi');
        final or = AppStrings('or');
        expect(hi.profileTitle, 'प्रोफाइल');
        expect(hi.text('setAppearanceTitle'), 'दिखावट');
        expect(hi.text('privacySecuritySection'), 'गोपनीयता और सुरक्षा');
        expect(hi.text('dataSectionTitle'), 'डेटा');
        expect(hi.text('aboutOfflineBlurb'), isNot(contains('Offline')));
        expect(hi.accentName(0), 'इंडिगो');
        expect(or.profileTitle, 'ପ୍ରୋଫାଇଲ');
        expect(or.text('personalProfileTitle'), isNot(contains('Personal')));
        expect(or.text('backupRestoreSubtitle'), isNot(contains('Encrypted')));
        expect(or.text('appLockPinRequired'), isNot(contains('Require')));
        expect(or.text('startupErrorTitle'), isNot(contains('Could not')));
      },
    );

    test('app-lock manager, PIN sheets and lock screen are translated', () {
      final hi = AppStrings('hi');
      final or = AppStrings('or');
      expect(hi.text('appLockChangePin'), 'PIN बदलें');
      expect(hi.text('appLockManagerFooter'), contains('Android Keystore'));
      expect(hi.text('appLockManagerFooter'), isNot(contains('salted hash')));
      expect(hi.text('appLockCreatePrompt'), isNot(contains('Pick 4')));
      expect(or.text('appLockTurnOff'), isNot(contains('Turn off')));
      expect(
        or.text('appLockBiometricSubtitle'),
        isNot(contains('Fingerprint')),
      );
      expect(or.text('lockWelcomeBack'), isNot(contains('Welcome')));
      expect(or.text('lockResetErase'), isNot(contains('Erase')));
      expect(or.text('lockResetBody'), contains('\n\n'));
      expect(or.text('pinBackspace'), isNot('Backspace'));
    });
  });

  test('Quick Entry strings are translated', () {
    final hi = AppStrings('hi');
    final or = AppStrings('or');
    expect(hi.text('quickSaved'), isNot(contains('Saved')));
    expect(hi.text('quickEnterAmount'), isNot(contains('Enter amount')));
    expect(hi.text('quickTapToSet'), isNot(contains('Tap to set')));
    expect(hi.text('quickContinueOrEnter'), isNot(contains('Tap Continue')));
    expect(hi.text('quickNoCategories'), isNot(contains('No categories')));
    expect(hi.text('quickNoAccounts'), isNot(contains('No accounts')));
    expect(hi.text('quickDateLabel'), isNot(contains('Date')));
    expect(hi.text('quickNoteLabel'), isNot(contains('Note')));
    expect(hi.text('quickTemplates'), isNot(contains('Templates')));
    expect(hi.text('quickReviewAndTapSave'), isNot(contains('Review')));
    expect(hi.text('quickExpense'), isNot(contains('Expense')));

    expect(or.text('quickSaved'), isNot(contains('Saved')));
    expect(or.text('quickEnterAmount'), isNot(contains('Enter amount')));
    expect(or.text('quickTapToSet'), isNot(contains('Tap to set')));
    expect(or.text('quickContinueOrEnter'), isNot(contains('Tap Continue')));
    expect(or.text('quickNoCategories'), isNot(contains('No categories')));
    expect(or.text('quickNoAccounts'), isNot(contains('No accounts')));
    expect(or.text('quickDateLabel'), isNot(contains('Date')));
    expect(or.text('quickNoteLabel'), isNot(contains('Note')));
    expect(or.text('quickTemplates'), isNot(contains('Templates')));
    expect(or.text('quickReviewAndTapSave'), isNot(contains('Review')));
    expect(or.text('quickExpense'), isNot(contains('Expense')));
  });

  test('Sync strings are translated with the right script in hi and or', () {
    final en = AppStrings('en');
    final hi = AppStrings('hi');
    final or = AppStrings('or');
    final syncKeys = AppStrings.allKeys
        .where((k) => k.startsWith('sync'))
        .toList(growable: false);
    expect(syncKeys.length, greaterThanOrEqualTo(106));
    expect(syncKeys, contains('syncChange'));

    // Exclude the shared danda (U+0964) used by both Hindi and Odia.
    final deva = RegExp('[\u0900-\u0963\u0970-\u097F]');
    final odia = RegExp('[\u0B00-\u0B7F]');

    for (final key in syncKeys) {
      final source = en.text(key);
      if (key == 'syncDelete') {
        expect(hi.text(key), 'DELETE');
        expect(or.text(key), 'DELETE');
        continue;
      }
      expect(hi.text(key), isNot(source), reason: 'hi:$key still English');
      expect(or.text(key), isNot(source), reason: 'or:$key still English');
      expect(
        or.text(key),
        isNot(hi.text(key)),
        reason: 'or:$key is Hindi, not Odia',
      );
      expect(
        deva.hasMatch(hi.text(key)),
        isTrue,
        reason: 'hi:$key missing Hindi script',
      );
      expect(
        odia.hasMatch(or.text(key)),
        isTrue,
        reason: 'or:$key missing Odia script',
      );
      expect(
        deva.hasMatch(or.text(key)),
        isFalse,
        reason: 'or:$key contains Devanagari',
      );
    }
  });

  test('Import, paste and voice strings use Hindi and Odia scripts', () {
    final en = AppStrings('en');
    final hi = AppStrings('hi');
    final or = AppStrings('or');
    const sharedImportKeys = {
      'importPickerFailed',
      'importReadFileFailed',
      'importImportFailed',
      'importComplete',
      'importSnackImported',
      'importSnackNewCategories',
      'importSnackDuplicatesSkipped',
      'importSnackAddedCount',
      'importSnackAddedCategories',
      'importRemovedCount',
      'importUndoImport',
      'importCustomSuffix',
      'importTapBrowse',
      'importTapDifferentFile',
      'importReading',
      'importReadyCount',
      'importNothingToImport',
      'importAlreadyInApp',
      'importSkippedCount',
      'importSkipDuplicates',
      'importSkipDuplicatesSubtitle',
      'importOneTransaction',
      'importNTransactions',
      'csvInvalid',
      'csvEmpty',
      'csvMissingColumns',
      'csvNoAccounts',
      'pdfEmpty',
      'pdfNotPdf',
      'pdfNoText',
      'pdfFontEncoding',
      'pdfPassword',
      'pdfReadError',
      'pdfNoAccount',
      'pdfNoRows',
    };
    final keys = AppStrings.allKeys
        .where(
          (k) =>
              k.startsWith('csvImport') ||
              k.startsWith('pdfImport') ||
              k.startsWith('csvMapping') ||
              k.startsWith('textImport') ||
              k.startsWith('voice') ||
              k.startsWith('sms') ||
              sharedImportKeys.contains(k),
        )
        .toList(growable: false);
    expect(keys.length, greaterThanOrEqualTo(100));

    final deva = RegExp('[\u0900-\u0963\u0970-\u097F]');
    final odia = RegExp('[\u0B00-\u0B7F]');
    for (final key in keys) {
      final source = en.text(key);
      expect(hi.text(key), isNot(source), reason: 'hi:$key still English');
      expect(or.text(key), isNot(source), reason: 'or:$key still English');
      expect(
        or.text(key),
        isNot(hi.text(key)),
        reason: 'or:$key is Hindi, not Odia',
      );
      expect(
        deva.hasMatch(hi.text(key)),
        isTrue,
        reason: 'hi:$key missing Hindi script',
      );
      expect(
        odia.hasMatch(or.text(key)),
        isTrue,
        reason: 'or:$key missing Odia script',
      );
      expect(
        deva.hasMatch(or.text(key)),
        isFalse,
        reason: 'or:$key contains Devanagari',
      );
    }
  });

  group('Localised Settings and Profile render', () {
    AppDatabase? db;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      db = createTestDb();
      await seedBasic(db!);
    });

    tearDown(() async {
      await db?.close();
      db = null;
    });

    Future<Widget> localizedApp(String code, Widget home) async {
      final prefs = await SharedPreferences.getInstance();
      return ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db!),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          locale: Locale(code),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => TickerMode(
            enabled: false,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          home: home,
        ),
      );
    }

    Future<void> unmount(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 10));
    }

    testWidgets('SettingsScreen shows Hindi labels', (tester) async {
      await tester.pumpWidget(await localizedApp('hi', const SettingsScreen()));
      await tester.pumpAndSettle();

      expect(find.text('सेटिंग्स'), findsOneWidget);
      expect(find.text('दिखावट'), findsOneWidget);
      expect(find.text('सिस्टम'), findsOneWidget);
      expect(find.text('AMOLED काला'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('होम-स्क्रीन विजेट'), 300);
      expect(find.text('होम-स्क्रीन विजेट'), findsOneWidget);
      expect(find.text('Home-screen widget'), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('ProfilePage shows Odia labels', (tester) async {
      await tester.pumpWidget(await localizedApp('or', const ProfilePage()));
      await tester.pumpAndSettle();

      expect(find.text('ପ୍ରୋଫାଇଲ'), findsOneWidget);
      expect(find.text('ବ୍ୟକ୍ତିଗତ ପ୍ରୋଫାଇଲ'), findsOneWidget);
      expect(find.text('ଆପଣଙ୍କ ନାମ'), findsWidgets);
      expect(find.text('Your Name'), findsNothing);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('Pasted-message import sheet renders Hindi labels', (
      tester,
    ) async {
      await tester.pumpWidget(
        await localizedApp(
          'hi',
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showTransactionTextImport(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings('hi').textImportTitle), findsOneWidget);
      expect(find.text(AppStrings('en').textImportTitle), findsNothing);
      expect(find.text(AppStrings('hi').textImportFind), findsWidgets);
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('Voice entry sheet renders Odia labels', (tester) async {
      await tester.pumpWidget(
        await localizedApp(
          'or',
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showVoiceEntrySheet(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings('or').voiceTitle), findsOneWidget);
      expect(find.text(AppStrings('en').voiceTitle), findsNothing);
      expect(
        find.text(AppStrings('or').voiceSpeechUnavailable),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await unmount(tester);
    });

    testWidgets('locale delegate drives AppDate month and weekday names', (
      tester,
    ) async {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');

      await tester.pumpWidget(
        await localizedApp('hi', const SizedBox.shrink()),
      );
      await tester.pump();
      expect(AppDate.fmtMonthYear(DateTime(2026, 11, 14)), 'नवंबर 2026');
      expect(AppDate.fmtWeekday(DateTime(2026, 11, 14)), 'शनि');

      await tester.pumpWidget(
        await localizedApp('or', const SizedBox.shrink()),
      );
      await tester.pump();
      expect(AppDate.fmtDate(DateTime(2026, 11, 14)), '14 ନଭେ 2026');
      expect(AppDate.fmtWeekday(DateTime(2026, 11, 14)), 'ଶନି');

      await tester.pumpWidget(
        await localizedApp('en', const SizedBox.shrink()),
      );
      await tester.pump();
      expect(AppDate.fmtMonthYear(DateTime(2026, 11, 14)), 'November 2026');
      expect(AppDate.fmtWeekday(DateTime(2026, 11, 14)), 'Sat');
    });
  });

  group('Localised security surfaces render', () {
    Future<ProviderContainer> securityHarness({bool locked = false}) async {
      SharedPreferences.setMockInitialValues(
        locked ? {'app_lock_enabled': true} : {},
      );
      final sp = await SharedPreferences.getInstance();
      final secrets = _FakeSecrets();
      if (locked) {
        secrets.values['app_lock_pin_hash'] = 'aGFzaA==';
        secrets.values['app_lock_pin_salt'] = 'c2FsdA==';
      }
      final container = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(SettingsStore(sp)),
          secretStoreProvider.overrideWithValue(secrets),
          biometricServiceProvider.overrideWithValue(_FakeBiometrics()),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    Widget localizedSecurityApp(
      ProviderContainer container,
      String code,
      Widget home,
    ) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          locale: Locale(code),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child ?? const SizedBox.shrink(),
          ),
          home: home,
        ),
      );
    }

    testWidgets('LockScreen renders Hindi labels and reset panel', (
      tester,
    ) async {
      final container = await securityHarness(locked: true);
      await tester.pumpWidget(
        localizedSecurityApp(container, 'hi', const LockScreen()),
      );
      await tester.pump();

      expect(find.text('फिर से स्वागत है'), findsOneWidget);
      expect(find.text('अपना 4 अंकों का PIN दर्ज करें'), findsOneWidget);
      expect(find.text('PIN भूल गए?'), findsOneWidget);
      expect(find.text('Welcome back'), findsNothing);

      await tester.ensureVisible(find.text('PIN भूल गए?'));
      await tester.pump();
      await tester.tap(find.text('PIN भूल गए?'));
      await tester.pumpAndSettle();

      expect(find.text('अपना PIN भूल गए?'), findsOneWidget);
      expect(find.text('सब कुछ मिटाएँ और रीसेट करें'), findsOneWidget);
      expect(find.text('PIN पर वापस जाएँ'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('App-lock manager sheet renders Odia labels', (tester) async {
      final container = await securityHarness();
      await tester.pumpWidget(
        localizedSecurityApp(
          container,
          'or',
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showAppLockManager(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('ଆପ୍ ଲକ୍'), findsOneWidget);
      expect(find.text('ବାୟୋମେଟ୍ରିକ୍ ଅନଲକ୍'), findsOneWidget);
      expect(find.text('PIN ବଦଳାନ୍ତୁ'), findsOneWidget);
      expect(find.text('ବର୍ତ୍ତମାନ ଲକ୍ କରନ୍ତୁ'), findsOneWidget);
      expect(find.text('ଆପ୍ ଲକ୍ ବନ୍ଦ କରନ୍ତୁ'), findsOneWidget);
      expect(find.text('Change PIN'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('PIN keypad icon buttons expose localized semantics', (
      tester,
    ) async {
      final container = await securityHarness();
      await tester.pumpWidget(
        localizedSecurityApp(
          container,
          'or',
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: PinKeypad(
                  enabled: true,
                  onDigit: (_) {},
                  onBackspace: () {},
                  onBiometric: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.bySemanticsLabel('ବ୍ୟାକସ୍ପେସ୍'), findsOneWidget);
      expect(find.bySemanticsLabel('ବାୟୋମେଟ୍ରିକ୍ ଅନଲକ୍'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
