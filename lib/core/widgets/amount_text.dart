import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../formatting/money.dart';
import '../theme/app_theme.dart';
import 'animations/count_up.dart';
import '../../features/settings/theme_controller.dart';

/// Money display that respects privacy mode ("₹••••" hides amounts).
class AmountText extends ConsumerWidget {
  final int minor;
  final bool decimals;
  final bool withSign;
  final bool withSymbol;
  final TextStyle? style;
  final bool colored;
  final bool animate;
  const AmountText(
    this.minor, {
    super.key,
    this.decimals = false,
    this.withSign = false,
    this.withSymbol = true,
    this.style,
    this.colored = false,
    this.animate = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    Color? color;
    if (colored) {
      color = minor >= 0 ? palette.success : scheme.onSurface;
    }
    if (privacy) {
      return Text(
        '${withSymbol ? "₹" : ""}••••',
        style: (style ?? const TextStyle()).copyWith(
          color: color,
          fontFeatures: AppType.moneyFeatures,
        ),
      );
    }
    if (animate) {
      return CountUpAnimation(
        endValue: minor / 100.0,
        formatter: (val) => Money.inr(
          (val * 100).round(),
          decimals: decimals,
          withSymbol: withSymbol,
          withSign: withSign,
        ),
        style: (style ?? const TextStyle()).copyWith(
          color: color,
          fontFeatures: AppType.moneyFeatures,
        ),
      );
    }
    final text = Money.inr(
      minor,
      decimals: decimals,
      withSymbol: withSymbol,
      withSign: withSign,
    );
    return Text(
      text,
      style: (style ?? const TextStyle()).copyWith(
        color: color,
        fontFeatures: AppType.moneyFeatures,
      ),
    );
  }
}
