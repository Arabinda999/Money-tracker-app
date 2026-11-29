import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'features/reminders/reminder_notifications.dart';
import 'features/reminders/reminders_providers.dart';
import 'features/settings/theme_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  final sp = await SharedPreferences.getInstance();

  // Local notifications are Android-only; every other platform (including
  // widget tests) gets the no-op scheduler.
  ReminderScheduler scheduler = NoopReminderScheduler();
  if (!kIsWeb && Platform.isAndroid) {
    try {
      scheduler = await LocalReminderScheduler.create(sp);
    } catch (e) {
      debugPrint('Local notifications unavailable: $e');
    }
  }

  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(sp),
        reminderSchedulerProvider.overrideWithValue(scheduler),
      ],
      child: const ArabindaMoneyApp(),
    ),
  );
}
