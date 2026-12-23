import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/db.dart';
import '../../data/providers.dart';
import '../onboarding/bootstrap_provider.dart';
import '../settings/theme_controller.dart';
import 'pin_widgets.dart';
import 'screen_security_controller.dart';
import 'security_controller.dart';
import 'security_store.dart';

/// Full-screen PIN/biometric gate. Rendered above the navigator by
/// [AppLockOverlay]; all secondary UI (reset confirmation) is in-page so no
/// dialog can be hidden underneath it.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String _pin = '';
  String? _error;
  bool _busy = false;
  bool _promptedBiometric = false;
  bool _confirmingReset = false;
  int _shake = 0;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeBiometric());
    // Only a lockout needs a ticking clock; wrong PINs start it on demand.
    if (ref.read(securityControllerProvider).lockoutUntil != null) {
      _startTicker();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final state = ref.read(securityControllerProvider);
      if (state.lockoutUntil == null) {
        _ticker?.cancel();
        _ticker = null;
      } else if (!state.lockedOut) {
        _ticker?.cancel();
        _ticker = null;
        _error = null;
      }
      setState(() {});
    });
  }

  Future<void> _maybeBiometric() async {
    if (!mounted || _promptedBiometric) return;
    final security = ref.read(securityControllerProvider);
    if (!security.biometricEnabled) return;
    _promptedBiometric = true;
    final available = await ref.read(biometricServiceProvider).isAvailable();
    if (!available || !mounted) return;
    await _biometric();
  }

  Future<void> _biometric() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(securityControllerProvider.notifier)
        .unlockWithBiometrics();
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _busy = false;
        _error = s.text('lockBiometricIncomplete');
      });
    } else {
      HapticFeedback.mediumImpact();
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    final s = AppStrings.of(context);
    final security = ref.read(securityControllerProvider);
    if (security.lockedOut) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final ok = await ref
        .read(securityControllerProvider.notifier)
        .verifyPin(_pin);
    if (!mounted) return;
    if (ok) {
      HapticFeedback.mediumImpact();
      return;
    }
    HapticFeedback.heavyImpact();
    final next = ref.read(securityControllerProvider);
    setState(() {
      _busy = false;
      _pin = '';
      _shake++;
      _error = next.lockedOut
          ? s.format('lockTooManyAttempts', {
              's': '${next.lockoutRemaining.inSeconds + 1}',
            })
          : s.text('appLockWrongPin');
    });
    _startTicker();
  }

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

  Future<void> _eraseEverything() async {
    final s = AppStrings.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(dbProvider).wipeAllData();
      await ref.read(settingsStoreProvider).resetAll();
      await ref.read(securityControllerProvider.notifier).reset();
      await ref.read(blockScreenshotsProvider.notifier).setEnabled(false);
      ref.invalidate(bootstrapProvider);
      ref.invalidate(themeControllerProvider);
      ref.invalidate(profileProvider);
      ref.invalidate(accountsOnceProvider);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = s.format('lockResetFailed', {'error': '$e'});
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    final security = ref.watch(securityControllerProvider);
    final lockout = security.lockoutRemaining.inSeconds;
    final canBiometric = security.biometricEnabled;

    // A persisted lockout may be loaded asynchronously after the first frame
    // (init() reads secure storage). Start the countdown when it appears.
    ref.listen<SecurityState>(securityControllerProvider, (previous, next) {
      if (next.lockoutUntil != null && !(_ticker?.isActive ?? false)) {
        _startTicker();
      }
    });

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: scheme.surface,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 390),
                      child: _confirmingReset
                          ? _ResetPanel(
                              busy: _busy,
                              onCancel: () => setState(() {
                                _confirmingReset = false;
                                _error = null;
                              }),
                              onErase: _eraseEverything,
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _brand(scheme),
                                const SizedBox(height: 26),
                                Text(
                                  s.text('lockWelcomeBack'),
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.5,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  s.text('lockEnterPin'),
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 13.5,
                                  ),
                                ),
                                const SizedBox(height: 30),
                                TweenAnimationBuilder<double>(
                                  key: ValueKey(_shake),
                                  tween: Tween(begin: -9, end: 0),
                                  duration: AppMotion.maybe(
                                    context,
                                    AppMotion.standard,
                                  ),
                                  curve: Curves.elasticOut,
                                  builder: (_, dx, child) =>
                                      Transform.translate(
                                        offset: Offset(dx, 0),
                                        child: child,
                                      ),
                                  child: PinDots(
                                    filled: _pin.length,
                                    length: kPinLength,
                                    error: _error != null,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                AnimatedSwitcher(
                                  duration: AppMotion.maybe(
                                    context,
                                    AppMotion.standard,
                                  ),
                                  child: SizedBox(
                                    key: ValueKey('$_error-$lockout'),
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
                                              security.lockedOut
                                                  ? s.format('lockTryAgainIn', {
                                                      's': '${lockout + 1}',
                                                    })
                                                  : (_error ?? ''),
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: AppColors.danger,
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                PinKeypad(
                                  enabled: !_busy && !security.lockedOut,
                                  onDigit: _enter,
                                  onBackspace: _backspace,
                                  onBiometric: canBiometric ? _biometric : null,
                                ),
                                const SizedBox(height: 16),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => setState(() {
                                          _confirmingReset = true;
                                          _error = null;
                                        }),
                                  child: Text(s.text('lockForgotPin')),
                                ),
                                const SizedBox(height: 8),
                              ],
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _brand(ColorScheme scheme) {
    return Column(
      children: [
        Container(
          width: 74,
          height: 74,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            '₹',
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'ARABINDA MONEY',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.6,
          ),
        ),
      ],
    );
  }
}

class _ResetPanel extends StatelessWidget {
  final bool busy;
  final VoidCallback onCancel;
  final VoidCallback onErase;

  const _ResetPanel({
    required this.busy,
    required this.onCancel,
    required this.onErase,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            color: AppColors.danger.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.danger,
            size: 32,
          ),
        ),
        const SizedBox(height: 18),
        Text(
          s.text('lockResetTitle'),
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          s.text('lockResetBody'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12.5,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 22),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.danger,
            minimumSize: const Size.fromHeight(50),
          ),
          onPressed: busy ? null : onErase,
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              : Text(s.text('lockResetErase')),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: busy ? null : onCancel,
          child: Text(s.text('lockResetBack')),
        ),
      ],
    );
  }
}
