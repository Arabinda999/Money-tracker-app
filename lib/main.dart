import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/startup/startup_error_app.dart';
import 'features/reminders/reminder_notifications.dart';
import 'features/reminders/reminders_providers.dart';
import 'features/settings/theme_controller.dart';

/// The startup step currently running. Surfaced on the fallback error screen so
/// a failure is diagnosable instead of a frozen splash.
String _startupStep = 'starting';

/// True once the real UI has been handed to Flutter. After this point, async
/// errors are ordinary runtime errors and must not replace the whole app.
bool _appStarted = false;

Future<void> main() async {
  await runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      FlutterError.onError = FlutterError.presentError;

      // Each await has a timeout: a wedged platform channel must never leave
      // the native splash on screen forever.
      _startupStep = 'system-ui';
      await SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
      ).timeout(const Duration(seconds: 4));

      _startupStep = 'preferences';
      final sp = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 8),
      );

      // Local notifications are Android-only; every other platform (including
      // widget tests) gets the no-op scheduler. Notifications are optional, so
      // a failure here is logged and ignored rather than blocking startup.
      _startupStep = 'notifications';
      ReminderScheduler scheduler = NoopReminderScheduler();
      if (!kIsWeb && Platform.isAndroid) {
        try {
          scheduler = await LocalReminderScheduler.create(
            sp,
          ).timeout(const Duration(seconds: 8));
        } catch (e) {
          debugPrint('Local notifications unavailable: $e');
        }
      }

      _startupStep = 'render';
      _appStarted = true;
      runApp(
        ProviderScope(
          overrides: [
            prefsProvider.overrideWithValue(sp),
            reminderSchedulerProvider.overrideWithValue(scheduler),
          ],
          child: const ArabindaMoneyApp(),
        ),
      );
    },
    (error, stack) {
      if (_appStarted) {
        // A post-startup async error: log it and let the normal Flutter error
        // handling take over. Do not tear down a working app.
        debugPrint('Uncaught error after startup: $error\n$stack');
        return;
      }
      debugPrint('Startup failed at "$_startupStep": $error\n$stack');
      runApp(StartupErrorApp(step: _startupStep, error: error, onRetry: main));
    },
  );
}
