import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../data/prefs/settings_store.dart';
import '../../data/providers.dart' show prefsProvider;

export '../../data/providers.dart' show prefsProvider;

final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => SettingsStore(ref.watch(prefsProvider)),
);

/// Immutable snapshot of everything the theming/privacy UI needs.
class ThemeSettings {
  final ThemeMode mode;
  final bool amoled;
  final int accentIndex;
  final bool privacyMode;
  final bool smsAutoScan;
  final bool smsBackgroundCapture;
  final String languageCode;
  final bool appLockEnabled;
  const ThemeSettings({
    required this.mode,
    required this.amoled,
    required this.accentIndex,
    required this.privacyMode,
    required this.smsAutoScan,
    required this.smsBackgroundCapture,
    required this.languageCode,
    required this.appLockEnabled,
  });

  static ThemeSettings fromStore(SettingsStore s) {
    final mode = switch (s.themeModeName) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    return ThemeSettings(
      mode: mode,
      amoled: s.amoled,
      accentIndex: s.accentIndex.clamp(0, accentOptions.length - 1),
      privacyMode: s.privacyMode,
      smsAutoScan: s.smsAutoScan,
      smsBackgroundCapture: s.smsBackgroundCapture,
      languageCode: s.languageCode,
      appLockEnabled: s.lockEnabled,
    );
  }
}

final themeControllerProvider =
    NotifierProvider<ThemeController, ThemeSettings>(ThemeController.new);

class ThemeController extends Notifier<ThemeSettings> {
  @override
  ThemeSettings build() => ThemeSettings.fromStore(ref.watch(settingsStoreProvider));

  SettingsStore get _store => ref.read(settingsStoreProvider);

  Future<void> setMode(ThemeMode mode) async {
    state = ThemeSettings(
      mode: mode,
      amoled: state.amoled,
      accentIndex: state.accentIndex,
      privacyMode: state.privacyMode,
      smsAutoScan: state.smsAutoScan,
      smsBackgroundCapture: state.smsBackgroundCapture,
      languageCode: state.languageCode,
      appLockEnabled: state.appLockEnabled,
    );
    await _store.setThemeModeName(switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      _ => 'system',
    });
  }

  Future<void> setAmoled(bool v) async {
    state = ThemeSettings(
      mode: state.mode,
      amoled: v,
      accentIndex: state.accentIndex,
      privacyMode: state.privacyMode,
      smsAutoScan: state.smsAutoScan,
      smsBackgroundCapture: state.smsBackgroundCapture,
      languageCode: state.languageCode,
      appLockEnabled: state.appLockEnabled,
    );
    await _store.setAmoled(v);
  }

  Future<void> setAccent(int index) async {
    state = ThemeSettings(
      mode: state.mode,
      amoled: state.amoled,
      accentIndex: index,
      privacyMode: state.privacyMode,
      smsAutoScan: state.smsAutoScan,
      smsBackgroundCapture: state.smsBackgroundCapture,
      languageCode: state.languageCode,
      appLockEnabled: state.appLockEnabled,
    );
    await _store.setAccentIndex(index);
  }

  Future<void> setPrivacy(bool v) async {
    state = ThemeSettings(
      mode: state.mode,
      amoled: state.amoled,
      accentIndex: state.accentIndex,
      privacyMode: v,
      smsAutoScan: state.smsAutoScan,
      smsBackgroundCapture: state.smsBackgroundCapture,
      languageCode: state.languageCode,
      appLockEnabled: state.appLockEnabled,
    );
    await _store.setPrivacyMode(v);
  }

  Future<void> setSmsAutoScan(bool v) async {
    state = ThemeSettings(
      mode: state.mode,
      amoled: state.amoled,
      accentIndex: state.accentIndex,
      privacyMode: state.privacyMode,
      smsAutoScan: v,
      smsBackgroundCapture: state.smsBackgroundCapture,
      languageCode: state.languageCode,
      appLockEnabled: state.appLockEnabled,
    );
    await _store.setSmsAutoScan(v);
  }

  Future<void> setSmsBackgroundCapture(bool v) async {
    state = ThemeSettings(
      mode: state.mode,
      amoled: state.amoled,
      accentIndex: state.accentIndex,
      privacyMode: state.privacyMode,
      smsAutoScan: state.smsAutoScan,
      smsBackgroundCapture: v,
      languageCode: state.languageCode,
      appLockEnabled: state.appLockEnabled,
    );
    await _store.setSmsBackgroundCapture(v);
  }

  Future<void> setLanguage(String code) async {
    await _store.setLanguageCode(code);
    state = ThemeSettings(
      mode: state.mode,
      amoled: state.amoled,
      accentIndex: state.accentIndex,
      privacyMode: state.privacyMode,
      smsAutoScan: state.smsAutoScan,
      smsBackgroundCapture: state.smsBackgroundCapture,
      languageCode: code,
      appLockEnabled: state.appLockEnabled,
    );
  }
}
