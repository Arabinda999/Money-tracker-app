import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/prefs/settings_store.dart';
import '../settings/theme_controller.dart';
import 'security_store.dart';

/// PBKDF2-HMAC-SHA256 parameters for the app-lock PIN. Deliberately slow.
/// Release builds use 120k iterations; debug/profile use 1 for fast iteration.
const int kPinIterations = kReleaseMode ? 120000 : 1;
const int kPinLength = 4;
const int kMaxPinAttempts = 5;

/// Escalating lockout ladder. The first lockout is 30 s; repeat offenders wait
/// progressively longer, capped at 30 min. The level is persisted, so
/// force-quitting the app does not reset the penalty.
const List<Duration> kPinLockoutLadder = [
  Duration(seconds: 30),
  Duration(minutes: 1),
  Duration(minutes: 5),
  Duration(minutes: 15),
  Duration(minutes: 30),
];

const Duration kPinLockout = Duration(seconds: 30);
const Duration kAutoLockGrace = Duration(seconds: 30);

/// Duration for the [level]-th lockout (1-based), clamped to the ladder cap.
Duration pinLockoutDuration(int level) {
  final index = (level - 1).clamp(0, kPinLockoutLadder.length - 1);
  return kPinLockoutLadder[index];
}

class PinCredential {
  final Uint8List salt;
  final Uint8List hash;
  const PinCredential(this.salt, this.hash);
}

/// Pure PIN derivation helpers (unit tested).
class PinCodec {
  static final _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: kPinIterations,
    bits: 256,
  );

  static Uint8List randomBytes(int length) {
    final rnd = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => rnd.nextInt(256)),
    );
  }

  static Future<Uint8List> derive(String pin, Uint8List salt) async {
    final key = await _kdf.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    return Uint8List.fromList(await key.extractBytes());
  }

  /// Length-independent comparison is not needed for a fixed-size hash, but
  /// compare without an early exit so timing does not leak the matched prefix.
  static bool equals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static bool isWellFormed(String pin) =>
      RegExp('^[0-9]{$kPinLength}\$').hasMatch(pin);
}

class SecurityState {
  final bool enabled;
  final bool biometricEnabled;
  final bool locked;
  final int failedAttempts;
  final DateTime? lockoutUntil;

  const SecurityState({
    required this.enabled,
    required this.biometricEnabled,
    required this.locked,
    this.failedAttempts = 0,
    this.lockoutUntil,
  });

  bool get lockedOut =>
      lockoutUntil != null && DateTime.now().isBefore(lockoutUntil!);

  Duration get lockoutRemaining {
    final until = lockoutUntil;
    if (until == null) return Duration.zero;
    final left = until.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  SecurityState copyWith({
    bool? enabled,
    bool? biometricEnabled,
    bool? locked,
    int? failedAttempts,
    DateTime? lockoutUntil,
    bool clearLockout = false,
  }) {
    return SecurityState(
      enabled: enabled ?? this.enabled,
      biometricEnabled: biometricEnabled ?? this.biometricEnabled,
      locked: locked ?? this.locked,
      failedAttempts: failedAttempts ?? this.failedAttempts,
      lockoutUntil: clearLockout ? null : (lockoutUntil ?? this.lockoutUntil),
    );
  }
}

final securityControllerProvider =
    NotifierProvider<SecurityController, SecurityState>(SecurityController.new);

class SecurityController extends Notifier<SecurityState> {
  static const _kHash = 'app_lock_pin_hash';
  static const _kSalt = 'app_lock_pin_salt';

  // Throttle counters persisted in secure storage so they survive a restart.
  static const _kFailedAttempts = 'app_lock_failed_attempts';
  static const _kLockoutUntil = 'app_lock_lockout_until';
  static const _kLockoutLevel = 'app_lock_lockout_level';

  bool _throttleLoaded = false;
  int _lockoutLevel = 0;

  @override
  SecurityState build() {
    final store = ref.watch(settingsStoreProvider);
    final enabled = store.lockEnabled;
    return SecurityState(
      enabled: enabled,
      biometricEnabled: enabled && store.biometricEnabled,
      // A protected app opens locked. Onboarding has no PIN, so this is false.
      locked: enabled,
    );
  }

  SettingsStore get _settings => ref.read(settingsStoreProvider);
  SecretStore get _secrets => ref.read(secretStoreProvider);

  /// Loads persisted failed-attempt/lockout counters exactly once. Called from
  /// [init] on cold start and lazily before the first PIN check, so a restart
  /// (or a race with [init]) can never hand out a fresh set of attempts.
  Future<void> _ensureThrottleLoaded() async {
    if (_throttleLoaded) return;
    _throttleLoaded = true;

    final attempts =
        int.tryParse(await _secrets.read(_kFailedAttempts) ?? '') ?? 0;
    final level = int.tryParse(await _secrets.read(_kLockoutLevel) ?? '') ?? 0;
    final untilMs = int.tryParse(await _secrets.read(_kLockoutUntil) ?? '');

    _lockoutLevel = level < 0 ? 0 : level;
    var until = untilMs == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(untilMs);
    // An expired lockout is cleared, but the level is kept so the next
    // lockout escalates.
    if (until != null && !DateTime.now().isBefore(until)) {
      until = null;
    }

    _applyThrottle(
      attempts: attempts.clamp(0, kMaxPinAttempts - 1),
      until: until,
    );
  }

  void _applyThrottle({required int attempts, DateTime? until}) {
    state = SecurityState(
      enabled: state.enabled,
      biometricEnabled: state.biometricEnabled,
      locked: state.locked,
      failedAttempts: attempts,
      lockoutUntil: until,
    );
  }

  Future<void> _persistThrottle({
    required int attempts,
    DateTime? until,
    int? level,
  }) async {
    await _secrets.write(_kFailedAttempts, '$attempts');
    if (until != null) {
      await _secrets.write(_kLockoutUntil, '${until.millisecondsSinceEpoch}');
    } else {
      await _secrets.delete(_kLockoutUntil);
    }
    if (level != null) {
      await _secrets.write(_kLockoutLevel, '$level');
    }
  }

  Future<void> _clearThrottle() async {
    _lockoutLevel = 0;
    _throttleLoaded = true;
    await _secrets.delete(_kFailedAttempts);
    await _secrets.delete(_kLockoutUntil);
    await _secrets.delete(_kLockoutLevel);
  }

  /// Repairs an inconsistent state where the preference says "on" but the
  /// Keystore entry is gone (for example after a device restore).
  Future<void> init() async {
    if (!state.enabled) return;
    final hash = await _secrets.read(_kHash);
    final salt = await _secrets.read(_kSalt);
    if (hash == null || salt == null) {
      await _settings.setLockEnabled(false);
      await _settings.setBiometricEnabled(false);
      state = state.copyWith(
        enabled: false,
        biometricEnabled: false,
        locked: false,
      );
      return;
    }
    await _ensureThrottleLoaded();
    state = state.copyWith(locked: true);
  }

  Future<bool> enable({required String pin, required bool biometric}) async {
    if (!PinCodec.isWellFormed(pin)) return false;
    final salt = PinCodec.randomBytes(16);
    final hash = await PinCodec.derive(pin, salt);
    await _secrets.write(_kHash, base64Encode(hash));
    await _secrets.write(_kSalt, base64Encode(salt));
    await _clearThrottle();
    await _settings.setLockEnabled(true);
    await _settings.setBiometricEnabled(biometric);
    state = SecurityState(
      enabled: true,
      biometricEnabled: biometric,
      locked: false,
    );
    return true;
  }

  Future<({Uint8List hash, Uint8List salt})?> _storedPin() async {
    final hashB64 = await _secrets.read(_kHash);
    final saltB64 = await _secrets.read(_kSalt);
    if (hashB64 == null || saltB64 == null) return null;
    return (
      hash: Uint8List.fromList(base64Decode(hashB64)),
      salt: Uint8List.fromList(base64Decode(saltB64)),
    );
  }

  /// Checks a PIN without affecting lock state or attempt counters. Used by
  /// settings screens (change PIN / turn off) where the app is already open.
  Future<bool> checkPin(String pin) async {
    final stored = await _storedPin();
    if (stored == null) return false;
    final actual = await PinCodec.derive(pin, stored.salt);
    return PinCodec.equals(stored.hash, actual);
  }

  Future<bool> verifyPin(String pin) async {
    if (!state.enabled) return true;
    await _ensureThrottleLoaded();
    if (state.lockedOut) return false;

    final stored = await _storedPin();
    if (stored == null) {
      // Do not brick the app if secure storage was cleared.
      await _settings.setLockEnabled(false);
      await _settings.setBiometricEnabled(false);
      state = state.copyWith(
        enabled: false,
        biometricEnabled: false,
        locked: false,
      );
      return true;
    }

    final actual = await PinCodec.derive(pin, stored.salt);

    if (PinCodec.equals(stored.hash, actual)) {
      await _clearThrottle();
      state = state.copyWith(
        locked: false,
        failedAttempts: 0,
        clearLockout: true,
      );
      return true;
    }

    final failures = state.failedAttempts + 1;
    if (failures >= kMaxPinAttempts) {
      _lockoutLevel += 1;
      final until = DateTime.now().add(pinLockoutDuration(_lockoutLevel));
      await _persistThrottle(attempts: 0, until: until, level: _lockoutLevel);
      state = state.copyWith(
        failedAttempts: 0,
        lockoutUntil: until,
        locked: true,
      );
    } else {
      await _persistThrottle(attempts: failures);
      state = state.copyWith(failedAttempts: failures, locked: true);
    }
    return false;
  }

  Future<bool> unlockWithBiometrics() async {
    if (!state.enabled || !state.biometricEnabled) return false;
    final ok = await ref
        .read(biometricServiceProvider)
        .authenticate('Unlock Arabinda Money');
    if (ok) {
      await _clearThrottle();
      state = state.copyWith(
        locked: false,
        failedAttempts: 0,
        clearLockout: true,
      );
    }
    return ok;
  }

  Future<void> setBiometricEnabled(bool value) async {
    await _settings.setBiometricEnabled(value);
    state = state.copyWith(biometricEnabled: value && state.enabled);
  }

  Future<bool> changePin({
    required String currentPin,
    required String newPin,
  }) async {
    if (!PinCodec.isWellFormed(newPin)) return false;
    if (!await checkPin(currentPin)) return false;

    final newSalt = PinCodec.randomBytes(16);
    final newHash = await PinCodec.derive(newPin, newSalt);
    await _secrets.write(_kHash, base64Encode(newHash));
    await _secrets.write(_kSalt, base64Encode(newSalt));
    return true;
  }

  Future<void> disable() async {
    await _secrets.delete(_kHash);
    await _secrets.delete(_kSalt);
    await _clearThrottle();
    await _settings.setLockEnabled(false);
    await _settings.setBiometricEnabled(false);
    state = const SecurityState(
      enabled: false,
      biometricEnabled: false,
      locked: false,
    );
  }

  void lockNow() {
    if (!state.enabled) return;
    state = state.copyWith(locked: true);
  }

  /// Used by "Forgot PIN" after the caller has erased all data.
  Future<void> reset() async {
    await _secrets.delete(_kHash);
    await _secrets.delete(_kSalt);
    await _clearThrottle();
    await _settings.setLockEnabled(false);
    await _settings.setBiometricEnabled(false);
    state = const SecurityState(
      enabled: false,
      biometricEnabled: false,
      locked: false,
    );
  }
}
