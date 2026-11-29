import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/i18n/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'features/onboarding/bootstrap_provider.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/security/app_lock_overlay.dart';
import 'features/settings/language_controller.dart';
import 'features/settings/theme_controller.dart';
import 'features/shell/app_shell.dart';

class ArabindaMoneyApp extends ConsumerWidget {
  const ArabindaMoneyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(themeControllerProvider);
    final language = ref.watch(languageControllerProvider);
    final seed = accentOptions[t.accentIndex.clamp(0, accentOptions.length - 1)].color;
    return MaterialApp(
      title: 'Arabinda Money',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(seed),
      darkTheme: AppTheme.dark(seed, amoled: t.amoled),
      themeMode: t.mode,
      locale: Locale(language),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // The lock overlay sits above the Navigator, so it also covers open
      // sheets and dialogs if the app is backgrounded.
      builder: (context, child) =>
          AppLockOverlay(child: child ?? const SizedBox.shrink()),
      home: const _Gate(),
    );
  }
}

class _Gate extends ConsumerWidget {
  const _Gate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final boot = ref.watch(bootstrapProvider);
    return boot.when(
      loading: () => const _BrandSplash(),
      error: (e, _) => Scaffold(
        body: Center(child: Text('Something went wrong: $e')),
      ),
      data: (onboarded) =>
          onboarded ? const AppShell() : const OnboardingScreen(),
    );
  }
}

class _BrandSplash extends StatelessWidget {
  const _BrandSplash();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                '₹',
                style: TextStyle(
                  fontSize: 40,
                  fontWeight: FontWeight.w800,
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Arabinda Money',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}
