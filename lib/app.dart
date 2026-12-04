import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/i18n/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'data/db/db.dart';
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
    final seed =
        accentOptions[t.accentIndex.clamp(0, accentOptions.length - 1)].color;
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
      error: (e, _) => _StartupErrorScreen(
        error: e,
        onRetry: () {
          // Recreate the connection too: a failed open leaves the old
          // executor unusable, so re-running the query alone would fail again.
          ref.invalidate(dbProvider);
          ref.invalidate(bootstrapProvider);
        },
      ),
      data: (onboarded) =>
          onboarded ? const AppShell() : const OnboardingScreen(),
    );
  }
}

/// Shown when the local database cannot be opened (or boot takes too long).
///
/// It never deletes data: the user can retry, and the message tells them their
/// data is still on the device. A reboot of the app is the fallback.
class _StartupErrorScreen extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;

  const _StartupErrorScreen({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.storage_rounded, size: 48, color: scheme.error),
                const SizedBox(height: 16),
                Text(
                  'Could not open your data',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Your data is still safe on this device — nothing was '
                  'deleted. Tap Retry. If this keeps happening, restart the '
                  'app, and only reinstall after exporting a backup from a '
                  'working build.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: scheme.error),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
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
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ],
        ),
      ),
    );
  }
}
