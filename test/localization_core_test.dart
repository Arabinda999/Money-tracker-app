import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/features/profile/profile_page.dart';
import 'package:dhan_diary/features/settings/settings_screen.dart';

import 'db_helper.dart';

/// Roadmap B5 phase 1: Settings + Profile localisation and native-review
/// readiness guardrails.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final placeholder = RegExp(r'\{[a-zA-Z][a-zA-Z0-9]*\}');

  // Values that intentionally stay the same across languages (brand,
  // autonyms and currency codes/symbols).
  const sameAcrossLanguages = {
    'appName',
    'netWorthTimeframe1M',
    'netWorthTimeframe6M',
    'netWorthTimeframe1Y',
    'tipsLangEnglish',
    'tipsLangHindi',
    'tipsLangOdia',
    'shareSummaryHeader',
    'languageEnglish',
    'languageHindi',
    'languageOdia',
    'currencyInr',
    'currencyUsd',
  };

  group('AppStrings parity (B5 phase 1)', () {
    test('every English key has hi/or text with matching placeholders', () {
      final keys = AppStrings.allKeys;
      expect(keys.length, greaterThan(500));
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
  });
}
