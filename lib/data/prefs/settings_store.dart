import 'package:shared_preferences/shared_preferences.dart';

/// Device-local settings ( SharedPreferences). Data-attached settings live in
/// the Prefs table so they travel with backups.
class SettingsStore {
  final SharedPreferences sp;
  SettingsStore(this.sp);

  static const _kOnboarded = 'onboarded';
  static const _kAccent = 'accent_index';
  static const _kThemeMode = 'theme_mode'; // system|light|dark
  static const _kAmoled = 'amoled';
  static const _kPrivacy = 'privacy_mode';
  static const _kLockEnabled = 'app_lock_enabled';
  static const _kBiometricEnabled = 'app_lock_biometric';
  static const _kBlockScreenshots = 'block_screenshots';
  static const _kLanguage = 'language_code'; // en|hi|or
  static const _kSmsAutoScan = 'sms_auto_scan';
  static const _kSmsBackgroundCapture = 'sms_background_capture';

  bool get onboarded => sp.getBool(_kOnboarded) ?? false;
  Future<void> setOnboarded(bool v) => sp.setBool(_kOnboarded, v);

  int get accentIndex => sp.getInt(_kAccent) ?? 0;
  Future<void> setAccentIndex(int v) => sp.setInt(_kAccent, v);

  String get themeModeName => sp.getString(_kThemeMode) ?? 'system';
  Future<void> setThemeModeName(String v) => sp.setString(_kThemeMode, v);

  bool get amoled => sp.getBool(_kAmoled) ?? false;
  Future<void> setAmoled(bool v) => sp.setBool(_kAmoled, v);

  bool get privacyMode => sp.getBool(_kPrivacy) ?? false;
  Future<void> setPrivacyMode(bool v) => sp.setBool(_kPrivacy, v);

  bool get lockEnabled => sp.getBool(_kLockEnabled) ?? false;
  Future<void> setLockEnabled(bool v) => sp.setBool(_kLockEnabled, v);

  bool get biometricEnabled => sp.getBool(_kBiometricEnabled) ?? false;
  Future<void> setBiometricEnabled(bool v) => sp.setBool(_kBiometricEnabled, v);

  bool get blockScreenshots => sp.getBool(_kBlockScreenshots) ?? false;
  Future<void> setBlockScreenshots(bool v) =>
      sp.setBool(_kBlockScreenshots, v);

  bool get smsAutoScan => sp.getBool(_kSmsAutoScan) ?? false;
  Future<void> setSmsAutoScan(bool v) => sp.setBool(_kSmsAutoScan, v);

  bool get smsBackgroundCapture => sp.getBool(_kSmsBackgroundCapture) ?? false;
  Future<void> setSmsBackgroundCapture(bool v) => sp.setBool(_kSmsBackgroundCapture, v);

  String get languageCode => sp.getString(_kLanguage) ?? 'en';
  Future<void> setLanguageCode(String v) => sp.setString(_kLanguage, v);

  Future<void> resetAll() async {
    await sp.clear();
  }
}
