import 'dart:convert';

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
  static const _kDismissedRecurringPatterns = 'dismissed_recurring_patterns_v1';
  static const _kDismissedMandateSuggestions =
      'dismissed_mandate_suggestions_v1';
  static const _kDocAiConsent = 'doc_ai_consent';
  static const _kSyncEnabled = 'sync_enabled';
  static const _kSyncFolder = 'sync_folder';
  static const _kSyncDeviceId = 'sync_device_id';
  static const _kSyncDeviceName = 'sync_device_name';
  static const _kSyncConsentAt = 'sync_consent_at';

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
  Future<void> setBlockScreenshots(bool v) => sp.setBool(_kBlockScreenshots, v);

  bool get smsAutoScan => sp.getBool(_kSmsAutoScan) ?? false;
  Future<void> setSmsAutoScan(bool v) => sp.setBool(_kSmsAutoScan, v);

  bool get smsBackgroundCapture => sp.getBool(_kSmsBackgroundCapture) ?? false;
  Future<void> setSmsBackgroundCapture(bool v) =>
      sp.setBool(_kSmsBackgroundCapture, v);

  String get languageCode => sp.getString(_kLanguage) ?? 'en';
  Future<void> setLanguageCode(String v) => sp.setString(_kLanguage, v);

  /// Explicit opt-in for the optional AI assist on document scans. Off by
  /// default; only masked text can ever be sent, and only when the build was
  /// configured with an assist endpoint.
  bool get docAiConsent => sp.getBool(_kDocAiConsent) ?? false;
  Future<void> setDocAiConsent(bool v) => sp.setBool(_kDocAiConsent, v);

  bool get syncEnabled => sp.getBool(_kSyncEnabled) ?? false;
  Future<void> setSyncEnabled(bool v) => sp.setBool(_kSyncEnabled, v);

  String? get syncFolder => sp.getString(_kSyncFolder);
  Future<void> setSyncFolder(String? v) async {
    if (v == null) {
      await sp.remove(_kSyncFolder);
    } else {
      await sp.setString(_kSyncFolder, v);
    }
  }

  String? get syncDeviceId => sp.getString(_kSyncDeviceId);
  Future<void> setSyncDeviceId(String v) => sp.setString(_kSyncDeviceId, v);

  String? get syncDeviceName => sp.getString(_kSyncDeviceName);
  Future<void> setSyncDeviceName(String v) => sp.setString(_kSyncDeviceName, v);

  int? get syncConsentAt => sp.getInt(_kSyncConsentAt);
  Future<void> setSyncConsentAt(int v) => sp.setInt(_kSyncConsentAt, v);

  /// Dismissed recurring patterns - stored as JSON array of pattern keys.
  /// Pattern key format: "merchant|categoryId|amountMinor|frequency|interval"
  List<String> get dismissedRecurringPatterns {
    final json = sp.getString(_kDismissedRecurringPatterns);
    if (json == null || json.isEmpty) return [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) {
        return decoded.cast<String>().toList();
      }
      // Migration: legacy pipe-delimited string
      final list = json.split('|');
      return list.where((s) => s.isNotEmpty).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> addDismissedRecurringPattern(String patternKey) async {
    final current = dismissedRecurringPatterns.toSet();
    current.add(patternKey);
    await sp.setString(
      _kDismissedRecurringPatterns,
      jsonEncode(current.toList()),
    );
  }

  Future<void> clearDismissedRecurringPatterns() async {
    await sp.remove(_kDismissedRecurringPatterns);
  }

  /// Dismissed statement-derived UPI mandate suggestions, stored as a JSON
  /// array of normalized merchant keys (device-local, never leaves the phone).
  Set<String> get dismissedMandateSuggestions {
    final json = sp.getString(_kDismissedMandateSuggestions);
    if (json == null || json.isEmpty) return {};
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) {
        return decoded
            .whereType<String>()
            .map((s) => s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' '))
            .where((s) => s.isNotEmpty)
            .toSet();
      }
    } catch (_) {
      // Corrupt value: treat as no dismissals rather than hiding every
      // suggestion or crashing the tracker.
    }
    return {};
  }

  Future<void> addDismissedMandateSuggestion(String merchantKey) async {
    final key = merchantKey.trim().toLowerCase().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    if (key.isEmpty) return;
    final keys = dismissedMandateSuggestions..add(key);
    await sp.setString(
      _kDismissedMandateSuggestions,
      jsonEncode(keys.toList()..sort()),
    );
  }

  Future<void> clearDismissedMandateSuggestions() async {
    await sp.remove(_kDismissedMandateSuggestions);
  }

  Future<void> resetAll() async {
    await sp.clear();
  }
}
