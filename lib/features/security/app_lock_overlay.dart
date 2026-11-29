import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'lock_screen.dart';
import 'screen_security_controller.dart';
import 'security_controller.dart';

/// Sits above the navigator (via `MaterialApp.builder`) so the lock screen
/// covers every route, bottom sheet and dialog. Also owns the app-lifecycle
/// timer that re-locks the app after [kAutoLockGrace] in the background.
class AppLockOverlay extends ConsumerStatefulWidget {
  final Widget child;

  const AppLockOverlay({super.key, required this.child});

  @override
  ConsumerState<AppLockOverlay> createState() => _AppLockOverlayState();
}

class _AppLockOverlayState extends ConsumerState<AppLockOverlay>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Reconcile SharedPreferences with secure storage, then re-apply the
      // screenshot preference to the Android window after a cold start.
      await ref.read(securityControllerProvider.notifier).init();
      await ref.read(blockScreenshotsProvider.notifier).apply();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        // Only time backgrounding while unlocked. A lock screen (or its
        // biometric prompt) is already protected and must not re-lock right
        // after a successful unlock.
        if (!ref.read(securityControllerProvider).locked) {
          _backgroundedAt ??= DateTime.now();
        }
      case AppLifecycleState.resumed:
        final since = _backgroundedAt;
        _backgroundedAt = null;
        if (since != null &&
            DateTime.now().difference(since) >= kAutoLockGrace) {
          FocusManager.instance.primaryFocus?.unfocus();
          ref.read(securityControllerProvider.notifier).lockNow();
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = ref.watch(
      securityControllerProvider.select((s) => s.locked),
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        // Keep the navigator alive (and its navigation stack intact) while
        // locked, but paint nothing and stop animations/semantics/focus.
        ExcludeFocus(
          excluding: locked,
          child: Offstage(
            offstage: locked,
            child: TickerMode(enabled: !locked, child: widget.child),
          ),
        ),
        if (locked) const LockScreen(),
      ],
    );
  }
}
