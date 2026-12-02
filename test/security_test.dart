import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arabinda_money/data/prefs/settings_store.dart';
import 'package:arabinda_money/features/security/app_lock_overlay.dart';
import 'package:arabinda_money/features/security/lock_screen.dart';
import 'package:arabinda_money/features/security/pin_widgets.dart';
import 'package:arabinda_money/features/security/security_controller.dart';
import 'package:arabinda_money/features/security/security_store.dart';
import 'package:arabinda_money/features/settings/theme_controller.dart';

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
  bool result = true;
  int calls = 0;
  String? reason;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> authenticate(String reason) async {
    calls++;
    this.reason = reason;
    return result;
  }
}

class _Harness {
  final ProviderContainer container;
  final SecurityController controller;
  final _FakeSecrets secrets;
  final _FakeBiometrics biometrics;
  final SettingsStore settings;

  _Harness(
    this.container,
    this.controller,
    this.secrets,
    this.biometrics,
    this.settings,
  );
}

Future<_Harness> _harness({
  Map<String, Object> prefs = const {},
  Map<String, String> secrets = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final store = SettingsStore(sp);
  final fakeSecrets = _FakeSecrets()..values.addAll(secrets);
  final biometrics = _FakeBiometrics();
  final container = ProviderContainer(
    overrides: [
      settingsStoreProvider.overrideWithValue(store),
      secretStoreProvider.overrideWithValue(fakeSecrets),
      biometricServiceProvider.overrideWithValue(biometrics),
    ],
  );
  addTearDown(container.dispose);
  return _Harness(
    container,
    container.read(securityControllerProvider.notifier),
    fakeSecrets,
    biometrics,
    store,
  );
}

/// A controller that starts locked without paying the PBKDF2 cost — the UI
/// never reads the stored hash until a PIN is submitted.
Future<_Harness> _lockedHarness() => _harness(
  prefs: {'app_lock_enabled': true},
  secrets: {'app_lock_pin_hash': 'aGFzaA==', 'app_lock_pin_salt': 'c2FsdA=='},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PinCodec', () {
    test('rejects pins that are not four digits', () {
      expect(PinCodec.isWellFormed('1234'), isTrue);
      expect(PinCodec.isWellFormed('123'), isFalse);
      expect(PinCodec.isWellFormed('12345'), isFalse);
      expect(PinCodec.isWellFormed('12a4'), isFalse);
      expect(PinCodec.isWellFormed(''), isFalse);
    });

    test('derives a stable, salt-dependent 32-byte hash', () async {
      final salt = PinCodec.randomBytes(16);
      final otherSalt = PinCodec.randomBytes(16);
      final a = await PinCodec.derive('1234', salt);
      final b = await PinCodec.derive('1234', salt);
      final c = await PinCodec.derive('1234', otherSalt);
      final d = await PinCodec.derive('4321', salt);

      expect(a, hasLength(32));
      expect(PinCodec.equals(a, b), isTrue);
      expect(PinCodec.equals(a, c), isFalse);
      expect(PinCodec.equals(a, d), isFalse);

      final tampered = List<int>.from(a)..[0] ^= 1;
      expect(PinCodec.equals(a, tampered), isFalse);
      expect(PinCodec.equals(a, a.sublist(0, 16)), isFalse);
    });
  });

  group('SecurityController', () {
    test('enables the lock, verifies the PIN and counts failures', () async {
      final h = await _harness();

      expect(await h.controller.enable(pin: '1234', biometric: false), isTrue);
      expect(h.settings.lockEnabled, isTrue);
      expect(h.settings.biometricEnabled, isFalse);
      expect(h.secrets.values.keys, contains('app_lock_pin_hash'));
      expect(h.secrets.values.keys, contains('app_lock_pin_salt'));
      expect(h.controller.state.enabled, isTrue);
      expect(h.controller.state.locked, isFalse);

      h.controller.lockNow();
      expect(h.controller.state.locked, isTrue);

      expect(await h.controller.verifyPin('0000'), isFalse);
      expect(h.controller.state.failedAttempts, 1);
      expect(h.controller.state.locked, isTrue);

      expect(await h.controller.verifyPin('1234'), isTrue);
      expect(h.controller.state.locked, isFalse);
      expect(h.controller.state.failedAttempts, 0);
      expect(h.controller.state.lockedOut, isFalse);
    });

    test('five wrong attempts trigger a timed lockout', () async {
      final h = await _harness();
      await h.controller.enable(pin: '1234', biometric: false);
      h.controller.lockNow();

      for (var i = 0; i < kMaxPinAttempts - 1; i++) {
        expect(await h.controller.verifyPin('9999'), isFalse);
      }
      expect(h.controller.state.failedAttempts, kMaxPinAttempts - 1);
      expect(h.controller.state.lockedOut, isFalse);

      expect(await h.controller.verifyPin('9999'), isFalse);
      expect(h.controller.state.failedAttempts, 0);
      expect(h.controller.state.lockedOut, isTrue);
      expect(h.controller.state.lockoutRemaining.inSeconds, greaterThan(20));

      // Even the correct PIN is refused while locked out.
      expect(await h.controller.verifyPin('1234'), isFalse);
      expect(h.controller.state.locked, isTrue);
    });

    test('biometric unlock requires it to be enabled', () async {
      final h = await _harness();
      await h.controller.enable(pin: '1234', biometric: true);
      h.controller.lockNow();

      expect(h.controller.state.biometricEnabled, isTrue);
      h.biometrics.result = false;
      expect(await h.controller.unlockWithBiometrics(), isFalse);
      expect(h.controller.state.locked, isTrue);

      h.biometrics.result = true;
      expect(await h.controller.unlockWithBiometrics(), isTrue);
      expect(h.controller.state.locked, isFalse);
      expect(h.biometrics.calls, 2);
      expect(h.biometrics.reason, contains('Unlock'));

      h.controller.lockNow();
      await h.controller.setBiometricEnabled(false);
      expect(h.settings.biometricEnabled, isFalse);
      expect(await h.controller.unlockWithBiometrics(), isFalse);
      expect(h.biometrics.calls, 2);
    });

    test('changes the PIN only after checking the current one', () async {
      final h = await _harness();
      await h.controller.enable(pin: '1234', biometric: false);

      expect(
        await h.controller.changePin(currentPin: '0000', newPin: '5678'),
        isFalse,
      );
      expect(await h.controller.checkPin('1234'), isTrue);

      expect(
        await h.controller.changePin(currentPin: '1234', newPin: '5678'),
        isTrue,
      );
      expect(await h.controller.checkPin('1234'), isFalse);
      expect(await h.controller.checkPin('5678'), isTrue);

      // A malformed replacement is refused even with the right current PIN.
      expect(
        await h.controller.changePin(currentPin: '5678', newPin: '12'),
        isFalse,
      );
      expect(await h.controller.checkPin('5678'), isTrue);
    });

    test(
      'disable and reset remove the secrets and switch the lock off',
      () async {
        final h = await _harness();
        await h.controller.enable(pin: '1234', biometric: true);
        h.controller.lockNow();

        await h.controller.disable();
        expect(h.secrets.values, isEmpty);
        expect(h.settings.lockEnabled, isFalse);
        expect(h.settings.biometricEnabled, isFalse);
        expect(h.controller.state.enabled, isFalse);
        expect(h.controller.state.locked, isFalse);
        expect(await h.controller.verifyPin('1234'), isTrue);

        // Locking is a no-op without a PIN, so onboarding stays unlocked.
        h.controller.lockNow();
        expect(h.controller.state.locked, isFalse);
      },
    );

    test('rejects malformed PINs on enable', () async {
      final h = await _harness();
      expect(await h.controller.enable(pin: '12', biometric: false), isFalse);
      expect(h.settings.lockEnabled, isFalse);
      expect(h.secrets.values, isEmpty);
      expect(h.controller.state.enabled, isFalse);
    });

    test(
      'init repairs a lock flag whose secure-storage entry is gone',
      () async {
        final h = await _harness(prefs: {'app_lock_enabled': true});
        expect(h.controller.state.enabled, isTrue);
        expect(h.controller.state.locked, isTrue);

        await h.controller.init();
        expect(h.controller.state.enabled, isFalse);
        expect(h.controller.state.locked, isFalse);
        expect(h.settings.lockEnabled, isFalse);
      },
    );

    test('a stored PIN lets init keep the app locked', () async {
      SharedPreferences.setMockInitialValues({'app_lock_enabled': true});
      final sp = await SharedPreferences.getInstance();
      final store = SettingsStore(sp);
      final secrets = _FakeSecrets()
        ..values['app_lock_pin_hash'] = 'aGFzaA=='
        ..values['app_lock_pin_salt'] = 'c2FsdA==';
      final container = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(store),
          secretStoreProvider.overrideWithValue(secrets),
          biometricServiceProvider.overrideWithValue(_FakeBiometrics()),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(securityControllerProvider.notifier);
      expect(controller.state.locked, isTrue);
      await controller.init();
      expect(controller.state.enabled, isTrue);
      expect(controller.state.locked, isTrue);
    });

    test('failed attempts survive a restart', () async {
      final h1 = await _harness();
      await h1.controller.enable(pin: '1234', biometric: false);
      h1.controller.lockNow();

      for (var i = 0; i < 3; i++) {
        expect(await h1.controller.verifyPin('9999'), isFalse);
      }
      expect(h1.controller.state.failedAttempts, 3);

      // Simulate a cold start with the same secure storage.
      final persisted = Map<String, String>.from(h1.secrets.values);
      final h2 = await _harness(
        prefs: {'app_lock_enabled': true},
        secrets: persisted,
      );
      await h2.controller.init();
      expect(h2.controller.state.failedAttempts, 3);

      // Only two more wrong attempts are needed to hit the limit.
      expect(await h2.controller.verifyPin('9999'), isFalse);
      expect(h2.controller.state.lockedOut, isFalse);
      expect(await h2.controller.verifyPin('9999'), isFalse);
      expect(h2.controller.state.lockedOut, isTrue);
    });

    test('an active lockout survives a restart', () async {
      final h1 = await _harness();
      await h1.controller.enable(pin: '1234', biometric: false);
      h1.controller.lockNow();
      for (var i = 0; i < kMaxPinAttempts; i++) {
        await h1.controller.verifyPin('9999');
      }
      expect(h1.controller.state.lockedOut, isTrue);
      final until = h1.controller.state.lockoutUntil;

      final persisted = Map<String, String>.from(h1.secrets.values);
      final h2 = await _harness(
        prefs: {'app_lock_enabled': true},
        secrets: persisted,
      );
      await h2.controller.init();
      expect(h2.controller.state.lockedOut, isTrue);
      // Persisted as epoch millis, so compare at millisecond precision.
      expect(
        h2.controller.state.lockoutUntil?.millisecondsSinceEpoch,
        until?.millisecondsSinceEpoch,
      );

      // The correct PIN is still refused while the persisted lockout stands.
      expect(await h2.controller.verifyPin('1234'), isFalse);
    });

    test('lockout ladder escalates and caps', () {
      expect(pinLockoutDuration(1), const Duration(seconds: 30));
      expect(pinLockoutDuration(2), const Duration(minutes: 1));
      expect(pinLockoutDuration(3), const Duration(minutes: 5));
      expect(pinLockoutDuration(4), const Duration(minutes: 15));
      expect(pinLockoutDuration(5), const Duration(minutes: 30));
      // Out-of-range levels clamp to the cap instead of throwing.
      expect(pinLockoutDuration(0), kPinLockoutLadder.first);
      expect(pinLockoutDuration(99), kPinLockoutLadder.last);
    });
  });

  group('lock UI', () {
    testWidgets('keypad forwards digits and backspace', (tester) async {
      final entered = <String>[];
      var backspaces = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 360,
                child: PinKeypad(
                  enabled: true,
                  onDigit: entered.add,
                  onBackspace: () => backspaces++,
                ),
              ),
            ),
          ),
        ),
      );

      for (var digit = 0; digit <= 9; digit++) {
        await tester.tap(find.byKey(ValueKey('pin_key_$digit')));
      }
      await tester.tap(find.byKey(const ValueKey('pin_backspace')));
      await tester.pump();

      expect(entered, ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9']);
      expect(backspaces, 1);
    });

    testWidgets('lock screen shows the reset panel in page', (tester) async {
      final h = await _lockedHarness();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const MaterialApp(home: LockScreen()),
        ),
      );
      await tester.pump();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Forgot PIN?'), findsOneWidget);

      await tester.ensureVisible(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();

      expect(find.text('Forgot your PIN?'), findsOneWidget);
      expect(find.text('Erase everything and reset'), findsOneWidget);

      await tester.ensureVisible(find.text('Back to PIN'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back to PIN'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
    });

    testWidgets('overlay hides the app while locked', (tester) async {
      final h = await _lockedHarness();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: h.container,
          child: const MaterialApp(
            home: AppLockOverlay(child: Text('Behind the lock')),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Behind the lock'), findsNothing);
    });
  });
}
