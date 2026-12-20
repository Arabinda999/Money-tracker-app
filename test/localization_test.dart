import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/data/prefs/settings_store.dart';
import 'package:dhan_diary/features/settings/language_controller.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

Future<ProviderContainer> _containerWithLanguage(String code) async {
  SharedPreferences.setMockInitialValues({'language_code': code});
  final sp = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [settingsStoreProvider.overrideWithValue(SettingsStore(sp))],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('localization policy', () {
    test('offers English only while partial localization is disabled', () {
      expect(AppStrings.supportedLanguageCodes, contains('en'));
      if (!kEnablePartialLocalization) {
        expect(AppStrings.supportedLanguageCodes, ['en']);
        expect(
          AppStrings.supportedLocales.map((l) => l.languageCode).toList(),
          ['en'],
        );
      }
    });

    test(
      'a stored hi/or is ignored while partial localization is disabled',
      () async {
        for (final stored in ['hi', 'or']) {
          final container = await _containerWithLanguage(stored);
          final language = container.read(languageControllerProvider);
          expect(
            language,
            kEnablePartialLocalization ? stored : 'en',
            reason: 'stored=$stored',
          );
        }
      },
    );

    test(
      'setLanguage updates the app locale and ThemeSettings together',
      () async {
        if (!kEnablePartialLocalization) return;
        final container = await _containerWithLanguage('en');
        await container
            .read(languageControllerProvider.notifier)
            .setLanguage('or');
        expect(container.read(languageControllerProvider), 'or');
        expect(container.read(themeControllerProvider).languageCode, 'or');
      },
    );

    test(
      'setLanguage cannot switch away from English while disabled',
      () async {
        final container = await _containerWithLanguage('en');
        final controller = container.read(languageControllerProvider.notifier);

        await controller.setLanguage('hi');
        expect(
          container.read(languageControllerProvider),
          kEnablePartialLocalization ? 'hi' : 'en',
        );
      },
    );

    test('translated shell stays complete and falls back to English', () {
      // The Hindi/Odia tables are kept ready for the day coverage clears 90%.
      // If they ever drift, this catches a missing shell string.
      for (final code in ['hi', 'or']) {
        final t = AppStrings(code);
        expect(t.navHome, isNot(equals(AppStrings('en').navHome)));
        expect(t.quickAdd, isNot(equals(AppStrings('en').quickAdd)));
        expect(t.save, isNot(equals(AppStrings('en').save)));
        expect(t.welcomeBack, isNot(equals(AppStrings('en').welcomeBack)));
        // appName is intentionally untranslated; it must fall back, not crash.
        expect(t.appName, 'Dhan Diary');
      }
    });
  });
}
