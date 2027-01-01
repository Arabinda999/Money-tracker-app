import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Accessible, theme-aware tonal colours for a category, account or any other
/// user-coloured entity.
///
/// Every entity keeps its own stored colour (so History, Budgets, Reports,
/// Loans and widgets agree), but the raw hue is never painted straight onto a
/// surface: it is blended into a soft tonal container and the foreground is
/// adjusted until it clears WCAG AA (4.5:1) against that container. Light,
/// dark and AMOLED themes therefore all get a readable chip from the same
/// stored value without any per-theme tables.
@immutable
class EntityTone {
  /// Strong hue used for icons, rings and selected outlines. Always at least
  /// 3:1 against the surrounding surface.
  final Color accent;

  /// Soft tonal fill for unselected chips, badges and avatars.
  final Color container;

  /// Stronger tint for a selected chip.
  final Color selectedContainer;

  /// Foreground (label + icon) that clears 4.5:1 on [container].
  final Color onContainer;

  /// Foreground (label + icon) that clears 4.5:1 on [selectedContainer].
  final Color onSelectedContainer;

  const EntityTone({
    required this.accent,
    required this.container,
    required this.selectedContainer,
    required this.onContainer,
    required this.onSelectedContainer,
  });

  /// Resolves the tone for [colorValue] (ARGB int from the DB).
  ///
  /// A zero/transparent value means "no colour saved": a stable fallback from
  /// [entityFallbackColors] is chosen from [seed] (usually the row id) so two
  /// uncoloured entities do not end up looking identical.
  factory EntityTone.resolve(
    ColorScheme scheme,
    int colorValue, {
    int seed = 0,
  }) {
    final base = entityBaseColor(colorValue, seed: seed);
    final surface = scheme.surfaceContainerLow;
    final dark = scheme.brightness == Brightness.dark;
    final container = Color.alphaBlend(
      base.withValues(alpha: dark ? 0.22 : 0.14),
      surface,
    );
    final selected = Color.alphaBlend(
      base.withValues(alpha: dark ? 0.42 : 0.32),
      surface,
    );
    final accent = ensureContrast(base, surface, 3.0);
    return EntityTone(
      accent: accent,
      container: container,
      selectedContainer: selected,
      onContainer: ensureContrast(base, container, 4.5),
      onSelectedContainer: ensureContrast(base, selected, 4.5),
    );
  }

  static EntityTone of(
    BuildContext context,
    int colorValue, {
    int seed = 0,
  }) =>
      EntityTone.resolve(
        Theme.of(context).colorScheme,
        colorValue,
        seed: seed,
      );
}

/// Palette used when a row has no saved colour (0) and as the preset swatches
/// in the category/account editor. Twelve well-separated hues, each of which
/// still yields an AA foreground through [EntityTone.resolve].
const List<int> entityFallbackColors = <int>[
  0xFF5B63F3, // indigo
  0xFF2E9E6B, // emerald
  0xFFE05780, // rose
  0xFFF0742A, // orange
  0xFF0E9BD8, // ocean
  0xFF8B5CF6, // violet
  0xFF00897B, // teal
  0xFFC2185B, // magenta
  0xFF546E7A, // slate
  0xFFB7791F, // amber
  0xFF3F51B5, // deep indigo
  0xFF7B5EA7, // plum
];

/// Swatches offered by the colour picker (fallback palette + a few extras).
const List<int> entityPickerColors = <int>[
  ...entityFallbackColors,
  0xFF2E7DD4, // blue
  0xFF00875A, // forest
  0xFFD81B60, // pink
  0xFF6D4C41, // brown
];

/// Returns the stored colour when it has an alpha channel, else a stable
/// fallback derived from [seed].
Color entityBaseColor(int colorValue, {int seed = 0}) {
  if (colorValue != 0 && (colorValue >>> 24) != 0) {
    return Color(colorValue | 0xFF000000);
  }
  final i = seed.abs() % entityFallbackColors.length;
  return Color(entityFallbackColors[i]);
}

/// WCAG contrast ratio between two opaque colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// Returns [fg] when it already clears [minRatio] on [bg]; otherwise moves its
/// HSL lightness (away from the background) until it does. Falls back to pure
/// black/white when even the extreme cannot reach the target (only possible
/// for very low targets on mid-grey, which never happens for our tokens).
Color ensureContrast(Color fg, Color bg, double minRatio) {
  if (contrastRatio(fg, bg) >= minRatio) return fg;
  final hsl = HSLColor.fromColor(fg);
  final lighten = bg.computeLuminance() < 0.4;
  final target = lighten ? 1.0 : 0.0;
  var lo = hsl.lightness;
  var hi = target;
  // The target extreme should always satisfy the ratio, but guard anyway.
  final extreme = hsl.withLightness(target).toColor();
  if (contrastRatio(extreme, bg) < minRatio) return extreme;
  for (var i = 0; i < 24; i++) {
    final mid = (lo + hi) / 2;
    final c = hsl.withLightness(mid).toColor();
    if (contrastRatio(c, bg) >= minRatio) {
      hi = mid;
    } else {
      lo = mid;
    }
  }
  return hsl.withLightness(hi).toColor();
}
