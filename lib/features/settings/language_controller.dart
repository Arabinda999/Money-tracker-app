import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/theme_controller.dart';

/// Device-local UI language. Applied to `MaterialApp.locale`; stored in
/// SharedPreferences so it survives restarts.
final languageControllerProvider =
    NotifierProvider<LanguageController, String>(LanguageController.new);

class LanguageController extends Notifier<String> {
  @override
  String build() => ref.watch(settingsStoreProvider).languageCode;

  Future<void> setLanguage(String code) async {
    if (!const ['en', 'hi', 'or'].contains(code)) return;
    state = code;
    await ref.read(settingsStoreProvider).setLanguageCode(code);
  }
}
