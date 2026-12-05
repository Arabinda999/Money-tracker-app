import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// Central animation durations — respects reduce-motion accessibility setting.
class AppMotion {
  AppMotion._();

  /// Fast, snappy micro-interactions (chip press, FAB tap)
  static const fast = Duration(milliseconds: 120);

  /// Standard transitions (page, sheet, list reorder)
  static const standard = Duration(milliseconds: 240);

  /// Deliberate but still within the 300 ms motion budget (about sheets,
  /// success states). Never use a longer transition.
  static const slow = Duration(milliseconds: 300);

  /// Returns [duration] or zero if reduce-motion is enabled.
  static Duration maybe(BuildContext context, Duration duration) {
    return MediaQuery.of(context).disableAnimations ? Duration.zero : duration;
  }

  /// [AnimationStyle] for [showModalBottomSheet]. Uses zero duration when
  /// reduce-motion is enabled so sheets appear instantly instead of sliding.
  static AnimationStyle sheet(BuildContext context) {
    return MediaQuery.of(context).disableAnimations
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: standard,
            reverseDuration: standard,
          );
  }

  /// [AnimationStyle] for [showDialog]. Uses zero duration when reduce-motion
  /// is enabled so dialogs appear instantly instead of fading in.
  static AnimationStyle dialog(BuildContext context) {
    return MediaQuery.of(context).disableAnimations
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: standard,
            reverseDuration: standard,
          );
  }

  /// Curve for standard transitions — Material 3 default.
  static const standardCurve = Curves.easeInOutCubic;

  /// Spring-like curve for FAB morph / hero transitions.
  static const springCurve = Curves.easeOutBack;

  /// PageTransitionsTheme for a smooth Material 3 feel. Each builder is
  /// wrapped so that when the OS requests reduced motion, pages appear
  /// instantly instead of animating.
  static final pageTransitions = PageTransitionsTheme(
    builders: <TargetPlatform, PageTransitionsBuilder>{
      // Material 3 predictive-back-friendly zoom on Android.
      TargetPlatform.android: _ReducedMotionBuilder(ZoomPageTransitionsBuilder()),
      TargetPlatform.iOS: _ReducedMotionBuilder(CupertinoPageTransitionsBuilder()),
      TargetPlatform.macOS: _ReducedMotionBuilder(CupertinoPageTransitionsBuilder()),
      TargetPlatform.windows: _ReducedMotionBuilder(FadeUpwardsPageTransitionsBuilder()),
      TargetPlatform.linux: _ReducedMotionBuilder(FadeUpwardsPageTransitionsBuilder()),
      TargetPlatform.fuchsia: _ReducedMotionBuilder(FadeUpwardsPageTransitionsBuilder()),
    },
  );
}

/// Wraps a [PageTransitionsBuilder] so that when `MediaQuery.disableAnimations`
/// is true the page appears instantly instead of playing its transition.
class _ReducedMotionBuilder extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;
  const _ReducedMotionBuilder(this.inner);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return inner.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;
}

/// Accent choices shown in onboarding + settings.
class AccentOption {
  final String name;
  final Color color;
  const AccentOption(this.name, this.color);
}

const accentOptions = <AccentOption>[
  AccentOption('Indigo', Color(0xFF5B63F3)),
  AccentOption('Emerald', Color(0xFF2E9E6B)),
  AccentOption('Ocean', Color(0xFF0E9BD8)),
  AccentOption('Sunrise', Color(0xFFF0742A)),
  AccentOption('Rose', Color(0xFFE05780)),
  AccentOption('Violet', Color(0xFF8B5CF6)),
];

/// Shared semantic colors. These light-theme values are kept for older call
/// sites; new code should prefer [AppPalette.of] so dark mode stays AA.
class AppColors {
  AppColors._();
  static const success = Color(0xFF177A4F);
  static const warning = Color(0xFF8A5A00);
  static const danger = Color(0xFFFF3333);
  static const gold = Color(0xFF8A6508);
}

/// Theme-aware semantic + chart colours.
///
/// Registered as a [ThemeExtension] in [AppTheme._base], so every screen can
/// read the correct light/dark value with `AppPalette.of(context)` instead of
/// hard-coding `Colors.red/green/amber`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  final Color success;
  final Color danger;
  final Color warning;
  final Color gold;

  /// Categorical chart colours. Always pair a colour with a label or pattern.
  final List<Color> chart;

  const AppPalette({
    required this.success,
    required this.danger,
    required this.warning,
    required this.gold,
    required this.chart,
  });

  static const light = AppPalette(
    success: Color(0xFF0D5A38), // WCAG AA 4.5:1 on all light surfaces
    danger: Color(0xFFB0252C), // WCAG AA 4.5:1 on all light surfaces
    warning: Color(0xFF8A5A00), // Already passes 4.5:1 on all light surfaces
    gold: Color(0xFF7A5500), // WCAG AA 4.5:1 on all light surfaces
    chart: [
      Color(0xFF3A45D0), // Darker indigo — 3.5:1 on surfaceContainerLow
      Color(0xFFC04A20), // Darker orange — 3.5:1 on surfaceContainerLow
      Color(0xFF087A9A), // Darker teal — 3.5:1 on surfaceContainerLow
      Color(0xFFC04000), // Darker deep orange — 3.5:1 on surfaceContainerLow
      Color(0xFF8060D8), // Darker violet — 3.5:1 on surfaceContainerLow
      Color(0xFF146840), // Darker green — 4.5:1 on surfaceContainerLow
    ],
  );

  static const dark = AppPalette(
    success: Color(0xFF3DDC97),
    danger: Color(0xFFFFAAAA), // Lightened for WCAG AA 4.5:1 on all dark surfaces
    warning: Color(0xFFF5C451),
    gold: Color(0xFFE8C15A),
    chart: [
      Color(0xFF9AA0FF),
      Color(0xFFFF8FAB),
      Color(0xFF62C9F2),
      Color(0xFFFFA45E),
      Color(0xFFC4A6FF),
      Color(0xFF6FE3AE),
    ],
  );

  /// Falls back to the light palette when a widget is built outside a theme
  /// (for example a golden test with a bare `Directionality`).
  static AppPalette of(BuildContext context) =>
      Theme.of(context).extension<AppPalette>() ?? light;

  @override
  AppPalette copyWith({
    Color? success,
    Color? danger,
    Color? warning,
    Color? gold,
    List<Color>? chart,
  }) {
    return AppPalette(
      success: success ?? this.success,
      danger: danger ?? this.danger,
      warning: warning ?? this.warning,
      gold: gold ?? this.gold,
      chart: chart ?? this.chart,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      success: Color.lerp(success, other.success, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      chart: [
        for (var i = 0; i < chart.length; i++)
          Color.lerp(chart[i], other.chart[i % other.chart.length], t)!,
      ],
    );
  }
}

/// Shared chart geometry so every custom painter looks like one system.
class AppChart {
  AppChart._();
  static const lineWidth = 2.0;
  static const areaFill = 0.12;
  static const barRadius = 4.0;
  static const labelSize = 11.0;
  static const baselineWidth = 1.0;
  static const donutStroke = 20.0;
  static const sliceGap = 0.045;
}

/// Type tokens. Money uses tabular figures so columns line up.
class AppType {
  AppType._();
  static const moneyFeatures = <FontFeature>[FontFeature.tabularFigures()];
}

class AppTheme {
  AppTheme._();

  static ThemeData light(Color seed) => _base(
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light),
  );

  static ThemeData dark(Color seed, {required bool amoled}) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.dark,
    );
    if (!amoled) return _base(scheme);
    // AMOLED: true-black surfaces with a whisper of elevation tint.
    final black = scheme.copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF070707),
      surfaceContainer: const Color(0xFF0C0C0C),
      surfaceContainerHigh: const Color(0xFF121212),
      surfaceContainerHighest: const Color(0xFF171717),
    );
    return _base(black);
  }

  static ThemeData _base(ColorScheme scheme) {
    final radius = BorderRadius.circular(16);
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      extensions: [
        scheme.brightness == Brightness.dark
            ? AppPalette.dark
            : AppPalette.light,
      ],
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: AppMotion.pageTransitions,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
          letterSpacing: -0.2,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: radius),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.secondaryContainer,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
          ),
        ),
        // Six destinations on a 360 dp phone leave ~60 dp each; a slightly
        // smaller label keeps every word on one line at large text sizes.
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontSize: 10,
            letterSpacing: -0.1,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 3,
        shape: const CircleBorder(),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: radius),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.5),
      ),
    );
  }
}
