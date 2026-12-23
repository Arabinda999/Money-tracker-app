import 'package:flutter/material.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';

/// Four PIN dots that fill as digits are entered.
class PinDots extends StatelessWidget {
  final int filled;
  final int length;
  final bool error;
  const PinDots({
    super.key,
    required this.filled,
    this.length = 4,
    this.error = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < length; i++)
          AnimatedContainer(
            duration: AppMotion.maybe(context, AppMotion.fast),
            curve: Curves.easeOut,
            width: 14,
            height: 14,
            margin: const EdgeInsets.symmetric(horizontal: 7),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < filled
                  ? (error ? scheme.error : scheme.primary)
                  : Colors.transparent,
              border: Border.all(
                color: error
                    ? scheme.error
                    : (i < filled ? scheme.primary : scheme.outline),
                width: 1.6,
              ),
            ),
          ),
      ],
    );
  }
}

/// Numeric keypad used by the app-lock screen and PIN setup.
class PinKeypad extends StatelessWidget {
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback? onBiometric;
  final bool enabled;

  const PinKeypad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.onBiometric,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);

    Widget key(String label, {VoidCallback? onTap, Widget? child}) {
      return Expanded(
        child: AspectRatio(
          aspectRatio: 1.45,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Material(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                key: ValueKey('pin_key_$label'),
                borderRadius: BorderRadius.circular(18),
                onTap: enabled ? onTap : null,
                child: Center(
                  child:
                      child ??
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            children: [
              for (final digit in row) key(digit, onTap: () => onDigit(digit)),
            ],
          ),
        Row(
          children: [
            Expanded(
              child: AspectRatio(
                aspectRatio: 1.45,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: onBiometric == null
                      ? const SizedBox.shrink()
                      : Semantics(
                          button: true,
                          label: s.text('appLockBiometricUnlock'),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: const ValueKey('pin_biometric'),
                              borderRadius: BorderRadius.circular(18),
                              onTap: enabled ? onBiometric : null,
                              child: Center(
                                child: Icon(
                                  Icons.fingerprint_rounded,
                                  size: 30,
                                  color: scheme.primary,
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ),
            key('0', onTap: () => onDigit('0')),
            Expanded(
              child: AspectRatio(
                aspectRatio: 1.45,
                child: Padding(
                  padding: const EdgeInsets.all(5),
                  child: Semantics(
                    button: true,
                    label: s.text('pinBackspace'),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('pin_backspace'),
                        borderRadius: BorderRadius.circular(18),
                        onTap: enabled ? onBackspace : null,
                        child: Center(
                          child: Icon(
                            Icons.backspace_outlined,
                            size: 23,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
