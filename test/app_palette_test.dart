import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/theme/app_theme.dart';

/// WCAG 2.1 relative luminance.
double _luminance(Color color) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(color.r) +
      0.7152 * channel(color.g) +
      0.0722 * channel(color.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const seed = Color(0xFF5B63F3);

  test('the theme registers a palette for both brightnesses', () {
    expect(
      AppTheme.light(seed).extension<AppPalette>()?.success,
      AppPalette.light.success,
    );
    expect(
      AppTheme.dark(seed, amoled: false).extension<AppPalette>()?.success,
      AppPalette.dark.success,
    );
    expect(
      AppTheme.dark(seed, amoled: true).extension<AppPalette>()?.gold,
      AppPalette.dark.gold,
    );
  });

  test('semantic tokens meet AA on surface and card backgrounds', () {
    for (final brightness in Brightness.values) {
      final scheme = ColorScheme.fromSeed(
        seedColor: seed,
        brightness: brightness,
      );
      final palette = brightness == Brightness.light
          ? AppPalette.light
          : AppPalette.dark;
      final tokens = {
        'success': palette.success,
        'danger': palette.danger,
        'warning': palette.warning,
        'gold': palette.gold,
      };
      for (final token in tokens.entries) {
        for (final background in [scheme.surface, scheme.surfaceContainerLow]) {
          expect(
            _contrast(token.value, background),
            greaterThanOrEqualTo(4.5),
            reason: '${token.key} on $background ($brightness)',
          );
        }
      }
    }
  });

  test('chart palette is categorical and complete', () {
    for (final palette in [AppPalette.light, AppPalette.dark]) {
      expect(palette.chart, hasLength(6));
      expect(palette.chart.toSet(), hasLength(6));
    }
  });

  test('money uses tabular figures', () {
    expect(AppType.moneyFeatures, isNotEmpty);
    expect(AppType.moneyFeatures.first, const FontFeature.tabularFigures());
  });
}
