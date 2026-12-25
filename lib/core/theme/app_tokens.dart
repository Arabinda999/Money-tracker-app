import 'package:flutter/material.dart';

class AppColors {
  static const Color success = Color(0xFF2E7D32);
  static const Color warning = Color(0xFFED6C02);
  static const Color danger = Color(0xFFD32F2F);
  static const Color info = Color(0xFF0288D1);
}

class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration standard = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 350);

  static const Curve standardCurve = Curves.easeInOut;
  static const Curve springCurve = Curves.elasticOut;

  static Duration maybe(BuildContext context, Duration duration) {
    return MediaQuery.maybeDisableAnimationsOf(context) ?? false ? Duration.zero : duration;
  }

  static AnimationStyle sheet(BuildContext context) {
    return AnimationStyle(
      duration: maybe(context, standard),
      reverseDuration: maybe(context, fast),
    );
  }

  static AnimationStyle dialog(BuildContext context) {
    return AnimationStyle(
      duration: maybe(context, standard),
      reverseDuration: maybe(context, fast),
    );
  }
}

class AppPalette {
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  const AppPalette({
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
  });

  static AppPalette of(BuildContext context) {
    return const AppPalette(
      success: AppColors.success,
      warning: AppColors.warning,
      danger: AppColors.danger,
      info: AppColors.info,
    );
  }
}

class AppType {
  static const List<FontFeature> moneyFeatures = [FontFeature.tabularFigures()];
}
