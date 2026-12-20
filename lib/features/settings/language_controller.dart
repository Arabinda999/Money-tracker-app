import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../settings/theme_controller.dart';

/// Device-local UI language. Applied to `MaterialApp.locale`; stored in
/// SharedPreferences so it survives restarts.
final languageControllerProvider = NotifierProvider<LanguageController, String>(
  LanguageController.new,
);

class LanguageController extends Notifier<String> {
  @override
  String build() {
    final stored = ref.watch(settingsStoreProvider).languageCode;
    // English-only until translated coverage clears 90% (see AppStrings).
    // A previously stored 'hi'/'or' is ignored rather than half-applied.
    if (!kEnablePartialLocalization) return 'en';
    return kOfferedLanguageCodes.contains(stored) ? stored : 'en';
  }

  Future<void> setLanguage(String code) async {
    if (!kOfferedLanguageCodes.contains(code)) return;
    state = code;
    await ref.read(settingsStoreProvider).setLanguageCode(code);
    // Keep ThemeSettings.languageCode in sync so Profile's language subtitle
    // and any theme-driven surface reflect the change immediately too.
    await ref.read(themeControllerProvider.notifier).setLanguage(code);
  }
}
