import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import 'pin_widgets.dart';
import 'screen_security_controller.dart';
import 'security_controller.dart';
import 'security_store.dart';

// ---------------------------------------------------------------------------
// Public entry points used by Settings.
// ---------------------------------------------------------------------------

Future<void> showAppLockSetup(BuildContext context) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const _PinFlowSheet(mode: _PinMode.setup),
  );
  if (ok == true && context.mounted) {
    showSnack(
      ScaffoldMessenger.of(context),
      snack('App lock is on. The app will ask for your PIN when it opens.'),
    );
  }
}

Future<void> showAppLockManager(BuildContext context) async {
  final action = await showModalBottomSheet<_ManageAction>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const _AppLockManagerSheet(),
  );
  if (action == null || !context.mounted) return;

  switch (action) {
    case _ManageAction.changePin:
      final changed = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        sheetAnimationStyle: AppMotion.sheet(context),
        builder: (_) => const _PinFlowSheet(mode: _PinMode.change),
      );
      if (changed == true && context.mounted) {
        showSnack(ScaffoldMessenger.of(context), snack('PIN updated.'));
      }
    case _ManageAction.disable:
      await _confirmDisable(context);
    case _ManageAction.lockNow:
      break; // Handled inside the sheet.
  }
}

Future<void> _confirmDisable(BuildContext context) async {
  final off = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const _PinFlowSheet(mode: _PinMode.disable),
  );
  if (off == true && context.mounted) {
    showSnack(ScaffoldMessenger.of(context), snack('App lock turned off.'));
  }
}

// ---------------------------------------------------------------------------
// Settings tiles
// ---------------------------------------------------------------------------

/// "App lock" row: switch on the right, tap the row to manage when enabled.
class AppLockListTile extends ConsumerWidget {
  const AppLockListTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final security = ref.watch(securityControllerProvider);
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);

    final subtitle = !security.enabled
        ? s.text('appLockPinRequired')
        : security.biometricEnabled
        ? s.text('appLockPinBiometricOn')
        : s.text('appLockPinOn');

    return ListTile(
      key: const ValueKey('app_lock_tile'),
      leading: Icon(
        security.enabled ? Icons.lock : Icons.lock_open_outlined,
        color: security.enabled ? scheme.primary : scheme.onSurfaceVariant,
      ),
      title: Text(s.text('appLock')),
      subtitle: Text(subtitle),
      onTap: () => security.enabled
          ? showAppLockManager(context)
          : showAppLockSetup(context),
      trailing: Switch.adaptive(
        key: const ValueKey('app_lock_switch'),
        value: security.enabled,
        onChanged: (value) {
          if (value) {
            showAppLockSetup(context);
          } else {
            _confirmDisable(context);
          }
        },
      ),
    );
  }
}

/// "Block screenshots" row, wired to the Android FLAG_SECURE bridge.
class BlockScreenshotsTile extends ConsumerWidget {
  const BlockScreenshotsTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(blockScreenshotsProvider);
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);

    return SwitchListTile.adaptive(
      key: const ValueKey('block_screenshots_tile'),
      secondary: Icon(
        Icons.admin_panel_settings_outlined,
        color: enabled ? scheme.primary : scheme.onSurfaceVariant,
      ),
      title: Text(s.text('blockScreenshotsTitle')),
      subtitle: Text(s.text('blockScreenshotsSubtitle')),
      value: enabled,
      onChanged: (value) =>
          ref.read(blockScreenshotsProvider.notifier).setEnabled(value),
    );
  }
}

// ---------------------------------------------------------------------------
// Management sheet
// ---------------------------------------------------------------------------

enum _ManageAction { changePin, lockNow, disable }

class _AppLockManagerSheet extends ConsumerStatefulWidget {
  const _AppLockManagerSheet();

  @override
  ConsumerState<_AppLockManagerSheet> createState() =>
      _AppLockManagerSheetState();
}

class _AppLockManagerSheetState extends ConsumerState<_AppLockManagerSheet> {
  bool _bioBusy = false;
  String? _bioError;

  Future<void> _setBiometric(bool value) async {
    if (!value) {
      await ref
          .read(securityControllerProvider.notifier)
          .setBiometricEnabled(false);
      return;
    }
    setState(() {
      _bioBusy = true;
      _bioError = null;
    });
    final ok = await ref
        .read(biometricServiceProvider)
        .authenticate('Enable biometric unlock');
    if (!mounted) return;
    if (ok) {
      await ref
          .read(securityControllerProvider.notifier)
          .setBiometricEnabled(true);
    }
    if (!mounted) return;
    setState(() {
      _bioBusy = false;
      if (!ok) _bioError = 'Biometric check was cancelled.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final security = ref.watch(securityControllerProvider);
    final bioAvailable = ref.watch(biometricAvailableProvider).value ?? false;
    final scheme = Theme.of(context).colorScheme;
    final danger = AppColors.danger;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.lock, color: scheme.onPrimaryContainer),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'App lock',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Locks after 30s in the background or on a fresh start.',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (bioAvailable)
              Card(
                margin: EdgeInsets.zero,
                child: SwitchListTile.adaptive(
                  key: const ValueKey('biometric_switch'),
                  secondary: const Icon(Icons.fingerprint_rounded),
                  title: const Text('Biometric unlock'),
                  subtitle: const Text(
                    'Fingerprint or face, with PIN as fallback',
                  ),
                  value: security.biometricEnabled,
                  onChanged: _bioBusy ? null : _setBiometric,
                ),
              ),
            if (_bioBusy)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: LinearProgressIndicator(),
              ),
            if (_bioError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _bioError!,
                  style: TextStyle(color: danger, fontSize: 12.5),
                ),
              ),
            Card(
              margin: const EdgeInsets.only(top: 12),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.pin_outlined),
                    title: const Text('Change PIN'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () =>
                        Navigator.of(context).pop(_ManageAction.changePin),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.lock_clock_outlined),
                    title: const Text('Lock now'),
                    onTap: () {
                      final controller = ref.read(
                        securityControllerProvider.notifier,
                      );
                      Navigator.of(context).pop(_ManageAction.lockNow);
                      controller.lockNow();
                    },
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.lock_open_outlined, color: danger),
                    title: Text(
                      'Turn off app lock',
                      style: TextStyle(color: danger),
                    ),
                    onTap: () =>
                        Navigator.of(context).pop(_ManageAction.disable),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Your PIN is stored as a salted hash in Android Keystore-backed '
              'storage. It cannot be recovered — if you forget it, the only '
              'way back in is to erase the app data.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// PIN flow sheet (setup / change / disable)
// ---------------------------------------------------------------------------

enum _PinMode { setup, change, disable }

enum _PinStep { current, create, confirm }

class _PinFlowSheet extends ConsumerStatefulWidget {
  final _PinMode mode;
  const _PinFlowSheet({required this.mode});

  @override
  ConsumerState<_PinFlowSheet> createState() => _PinFlowSheetState();
}

class _PinFlowSheetState extends ConsumerState<_PinFlowSheet> {
  late _PinStep _step = widget.mode == _PinMode.setup
      ? _PinStep.create
      : _PinStep.current;

  String _pin = '';
  String _currentPin = '';
  String _newPin = '';
  bool _busy = false;
  bool _bioBusy = false;
  bool _biometric = false;
  String? _error;

  bool get _isSetup => widget.mode == _PinMode.setup;

  String get _title => switch (_step) {
    _PinStep.current =>
      widget.mode == _PinMode.disable ? 'Turn off app lock' : 'Current PIN',
    _PinStep.create => _isSetup ? 'Create a PIN' : 'Choose a new PIN',
    _PinStep.confirm => _isSetup ? 'Confirm your PIN' : 'Confirm new PIN',
  };

  String get _subtitle => switch (_step) {
    _PinStep.current =>
      widget.mode == _PinMode.disable
          ? 'Enter your 4-digit PIN to confirm.'
          : 'Enter your 4-digit PIN to continue.',
    _PinStep.create =>
      _isSetup
          ? 'Pick 4 digits you will remember. There is no way to recover it.'
          : 'Pick 4 new digits. There is no way to recover them.',
    _PinStep.confirm => 'Enter the same 4 digits again.',
  };

  void _enter(String digit) {
    if (_busy || _pin.length >= kPinLength) return;
    setState(() {
      _error = null;
      _pin += digit;
    });
    if (_pin.length == kPinLength) {
      unawaited(_submit());
    }
  }

  void _backspace() {
    if (_busy || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  void _fail(String message, {bool restart = false}) {
    setState(() {
      _busy = false;
      _pin = '';
      _error = message;
      if (restart) {
        _newPin = '';
        _step = _PinStep.create;
      }
    });
  }

  Future<void> _submit() async {
    final pin = _pin;
    setState(() {
      _busy = true;
      _error = null;
    });
    final controller = ref.read(securityControllerProvider.notifier);

    switch (_step) {
      case _PinStep.current:
        final ok = await controller.checkPin(pin);
        if (!mounted) return;
        if (!ok) {
          _fail('Wrong PIN. Try again.');
          return;
        }
        if (widget.mode == _PinMode.disable) {
          await controller.disable();
          if (!mounted) return;
          Navigator.of(context).pop(true);
          return;
        }
        setState(() {
          _currentPin = pin;
          _pin = '';
          _busy = false;
          _step = _PinStep.create;
        });
      case _PinStep.create:
        setState(() {
          _newPin = pin;
          _pin = '';
          _busy = false;
          _step = _PinStep.confirm;
        });
      case _PinStep.confirm:
        if (pin != _newPin) {
          _fail('PINs did not match. Choose again.', restart: true);
          return;
        }
        final ok = _isSetup
            ? await controller.enable(pin: _newPin, biometric: _biometric)
            : await controller.changePin(
                currentPin: _currentPin,
                newPin: _newPin,
              );
        if (!mounted) return;
        if (!ok) {
          _fail('Could not save the PIN. Try again.', restart: true);
          return;
        }
        Navigator.of(context).pop(true);
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    if (!value) {
      setState(() => _biometric = false);
      return;
    }
    setState(() {
      _bioBusy = true;
      _error = null;
    });
    final ok = await ref
        .read(biometricServiceProvider)
        .authenticate('Enable biometric unlock');
    if (!mounted) return;
    setState(() {
      _bioBusy = false;
      _biometric = ok;
      if (!ok) _error = 'Biometric check was cancelled.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showBio =
        _isSetup &&
        _step == _PinStep.create &&
        (ref.watch(biometricAvailableProvider).value ?? false);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _subtitle,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  PinDots(
                    filled: _pin.length,
                    length: kPinLength,
                    error: _error != null,
                  ),
                  SizedBox(
                    height: 34,
                    child: Center(
                      child: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                              ),
                            )
                          : Text(
                              _error ?? '',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: AppColors.danger,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  PinKeypad(
                    enabled: !_busy && !_bioBusy,
                    onDigit: _enter,
                    onBackspace: _backspace,
                  ),
                  if (showBio) ...[
                    const SizedBox(height: 12),
                    Card(
                      margin: EdgeInsets.zero,
                      child: SwitchListTile.adaptive(
                        key: const ValueKey('setup_biometric_switch'),
                        secondary: const Icon(Icons.fingerprint_rounded),
                        title: const Text('Enable biometric unlock'),
                        subtitle: const Text('Confirm once to turn it on'),
                        value: _biometric,
                        onChanged: _bioBusy ? null : _toggleBiometric,
                      ),
                    ),
                  ],
                  if (_isSetup) ...[
                    const SizedBox(height: 14),
                    Text(
                      'If you forget this PIN you will have to erase the app '
                      'data. Set up an encrypted backup after enabling the lock.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11.5,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
