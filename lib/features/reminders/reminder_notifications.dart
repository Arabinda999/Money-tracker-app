import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../data/db/app_database.dart' show Reminder;
import '../../domain/models/reminder_math.dart';
import '../../domain/models/roundup_reminder.dart';

/// A tap on a reminder notification or one of its action buttons.
class ReminderNotificationEvent {
  final int reminderId;

  /// `open`, `snooze`, or `mark_paid`.
  final String action;
  const ReminderNotificationEvent(this.reminderId, this.action);
}

/// Scheduling seam so widget tests never touch platform channels.
abstract class ReminderScheduler {
  Stream<ReminderNotificationEvent> get events;

  /// Reconciles pending alarms with the current reminder rows.
  ///
  /// Only notifications whose id disappeared *or* whose fire time changed are
  /// cancelled, so a notification already sitting in the tray survives an
  /// unrelated table update.
  Future<void> sync(
    List<Reminder> reminders, {
    required bool privacy,
    required bool notificationsEnabled,
    DateTime? now,
  });

  /// Notification that launched the app from a cold start, consumed once.
  Future<ReminderNotificationEvent?> takeLaunchEvent();

  Future<bool> areNotificationsEnabled();
  Future<bool> requestNotifications();
  Future<bool> canScheduleExact();
  Future<bool> requestExactAlarms();

  Future<void> showTest(Reminder reminder, {required bool privacy});

  /// Schedules or cancels the optional weekly round-up save prompt (B7).
  ///
  /// [enabled] is false (or [savingsMinor] is zero) when the prompt should be
  /// removed. It never moves money — it only posts a local reminder.
  Future<void> syncRoundUpReminder({
    required bool enabled,
    required int savingsMinor,
    required bool privacy,
    DateTime? now,
  });
}

/// The exact notification body for a round-up prompt, with privacy masking.
String roundUpReminderBody(
  AppStrings s,
  int savingsMinor, {
  required bool privacy,
}) {
  final amount = privacy
      ? '₹••••'
      : Money.inr(savingsMinor, withSymbol: true);
  return s.roundupReminderNotificationBody(amount);
}

/// Test/dev implementation: records syncs, never schedules.
class NoopReminderScheduler implements ReminderScheduler {
  @override
  final Stream<ReminderNotificationEvent> events = const Stream.empty();

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> canScheduleExact() async => true;

  @override
  Future<bool> requestExactAlarms() async => true;

  @override
  Future<bool> requestNotifications() async => true;

  @override
  Future<void> showTest(Reminder reminder, {required bool privacy}) async {}

  @override
  Future<void> syncRoundUpReminder({
    required bool enabled,
    required int savingsMinor,
    required bool privacy,
    DateTime? now,
  }) async {}

  @override
  Future<void> sync(
    List<Reminder> reminders, {
    required bool privacy,
    required bool notificationsEnabled,
    DateTime? now,
  }) async {}

  @override
  Future<ReminderNotificationEvent?> takeLaunchEvent() async => null;
}

/// Android implementation backed by flutter_local_notifications + timezone.
class LocalReminderScheduler implements ReminderScheduler {
  static const _prefsKey = 'reminder_scheduled_v1';
  static const _channelId = 'reminders';
  static const _payloadPrefix = 'reminder:';

  /// Leave room for the test/preview notification id.
  static const int _maxPerReminder = 12;
  static const int _testSlot = 99;

  static const _roundUpChannelId = 'roundup_reminders';
  static const int _roundUpNotificationId = 990000000;

  final FlutterLocalNotificationsPlugin _plugin;
  final SharedPreferences _sp;
  final StreamController<ReminderNotificationEvent> _events =
      StreamController<ReminderNotificationEvent>.broadcast();

  ReminderNotificationEvent? _launchEvent;
  Future<void> _queue = Future<void>.value();

  LocalReminderScheduler._(this._plugin, this._sp);

  @override
  Stream<ReminderNotificationEvent> get events => _events.stream;

  /// Initialises timezone data + the plugin. Safe to call once per process.
  static Future<LocalReminderScheduler> create(SharedPreferences sp) async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Unknown zone (rare) — IST is the app's home timezone.
      try {
        tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
      } catch (_) {
        // Keep the package default rather than crash on a clock issue.
      }
    }

    final plugin = FlutterLocalNotificationsPlugin();
    final scheduler = LocalReminderScheduler._(plugin, sp);

    const init = InitializationSettings(
      android: AndroidInitializationSettings('ic_notification'),
    );
    await plugin.initialize(
      settings: init,
      onDidReceiveNotificationResponse: scheduler._onResponse,
    );

    try {
      final launch = await plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) {
        scheduler._launchEvent =
            _parse(launch?.notificationResponse, defaultAction: 'open');
      }
    } catch (_) {
      // Launch details are best-effort (e.g. desktop dev builds).
    }
    return scheduler;
  }

  static ReminderNotificationEvent? _parse(
    NotificationResponse? response, {
    required String defaultAction,
  }) {
    final payload = response?.payload;
    if (payload == null || !payload.startsWith(_payloadPrefix)) return null;
    final id = int.tryParse(payload.substring(_payloadPrefix.length));
    if (id == null) return null;
    final action = response?.actionId ?? defaultAction;
    return ReminderNotificationEvent(
      id,
      action.isEmpty ? defaultAction : action,
    );
  }

  void _onResponse(NotificationResponse response) {
    final event = _parse(response, defaultAction: 'open');
    if (event != null) _events.add(event);
  }

  @override
  Future<ReminderNotificationEvent?> takeLaunchEvent() async {
    final event = _launchEvent;
    _launchEvent = null;
    return event;
  }

  // ---------- permissions ----------

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<bool> areNotificationsEnabled() async =>
      await _android?.areNotificationsEnabled() ?? true;

  @override
  Future<bool> requestNotifications() async =>
      await _android?.requestNotificationsPermission() ?? true;

  @override
  Future<bool> canScheduleExact() async =>
      await _android?.canScheduleExactNotifications() ?? true;

  @override
  Future<bool> requestExactAlarms() async =>
      await _android?.requestExactAlarmsPermission() ?? true;

  // ---------- scheduling ----------

  @override
  Future<void> sync(
    List<Reminder> reminders, {
    required bool privacy,
    required bool notificationsEnabled,
    DateTime? now,
  }) {
    final next = _queue.then(
      (_) => _sync(
        reminders,
        privacy: privacy,
        notificationsEnabled: notificationsEnabled,
        now: now ?? DateTime.now(),
      ),
    );
    // Keep the chain alive even if one run throws.
    _queue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _sync(
    List<Reminder> reminders, {
    required bool privacy,
    required bool notificationsEnabled,
    required DateTime now,
  }) async {
    final desired = <int, ({Reminder reminder, DateTime at})>{};
    if (notificationsEnabled) {
      for (final r in reminders) {
        final fires = ReminderMath.upcomingFires(
          dueDate: r.dueDate,
          anchorDay: r.anchorDay > 0
              ? r.anchorDay
              : ReminderMath.anchorDayOf(r.dueDate),
          dueTime: r.dueTime,
          leadsCsv: r.leads,
          repeat: r.repeat,
          isDone: r.isDone,
          isActive: r.isActive,
          now: now,
          snoozeUntil: r.snoozeUntil == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(r.snoozeUntil!),
          notificationsEnabled: true,
          maxFires: _maxPerReminder,
        );
        var slot = 0;
        for (final fire in fires) {
          desired[r.id * 100 + slot++] = (reminder: r, at: fire);
        }
      }
    }

    final previous = _readScheduled();
    final exact = await canScheduleExact();
    final mode = exact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    for (final entry in previous.entries) {
      final want = desired[entry.key];
      if (want == null || want.at.millisecondsSinceEpoch != entry.value) {
        try {
          await _plugin.cancel(id: entry.key);
        } catch (e) {
          debugPrint('reminder cancel ${entry.key} failed: $e');
        }
      }
    }

    for (final entry in desired.entries) {
      if (previous[entry.key] == entry.value.at.millisecondsSinceEpoch) {
        continue;
      }
      await _schedule(
        id: entry.key,
        reminder: entry.value.reminder,
        at: entry.value.at,
        privacy: privacy,
        mode: mode,
      );
    }

    await _writeScheduled({
      for (final entry in desired.entries)
        entry.key: entry.value.at.millisecondsSinceEpoch,
    });
  }

  Future<void> _schedule({
    required int id,
    required Reminder reminder,
    required DateTime at,
    required bool privacy,
    required AndroidScheduleMode mode,
  }) async {
    final details = _details(privacy);
    final title = reminder.title;
    final body = _body(reminder, at, privacy);
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: details,
        androidScheduleMode: mode,
        payload: '$_payloadPrefix${reminder.id}',
      );
    } on PlatformException catch (e) {
      // Exact-alarm permission can be revoked between the check and the call.
      debugPrint('exact schedule failed ($e) — retrying inexact');
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: '$_payloadPrefix${reminder.id}',
        );
      } catch (e2) {
        debugPrint('reminder schedule $id failed: $e2');
      }
    }
  }

  NotificationDetails _details(bool privacy) {
    final s = AppStrings(AppStrings.currentLanguageCode);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        s.reminderChannelName,
        channelDescription: s.reminderChannelDesc,
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        visibility: privacy
            ? NotificationVisibility.private
            : NotificationVisibility.public,
        actions: [
          AndroidNotificationAction(
            'mark_paid',
            s.markPaid,
            showsUserInterface: true,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            'snooze',
            s.reminderSnooze1h,
            showsUserInterface: true,
            cancelNotification: true,
          ),
          AndroidNotificationAction(
            'open',
            s.reminderOpen,
            showsUserInterface: true,
            cancelNotification: false,
          ),
        ],
      ),
    );
  }

  String _body(Reminder r, DateTime at, bool privacy) {
    final due = ReminderMath.parseDateKey(r.dueDate);
    final label = ReminderMath.notificationDueLabel(due, at);
    if (r.amountMinor <= 0) return label;
    final amount =
        privacy ? '₹••••' : Money.inr(r.amountMinor, withSymbol: true);
    return '$label · $amount';
  }

  @override
  Future<void> showTest(Reminder reminder, {required bool privacy}) async {
    final details = _details(privacy);
    final s = AppStrings(AppStrings.currentLanguageCode);
    await _plugin.show(
      id: reminder.id * 100 + _testSlot,
      title: reminder.title,
      body: '${s.reminderTestLabel} · ${_body(reminder, DateTime.now(), privacy)}',
      notificationDetails: details,
      payload: '$_payloadPrefix${reminder.id}',
    );
  }

  // ---------- weekly round-up reminder (B7) ----------

  @override
  Future<void> syncRoundUpReminder({
    required bool enabled,
    required int savingsMinor,
    required bool privacy,
    DateTime? now,
  }) {
    final next = _queue.then(
      (_) => _syncRoundUpReminder(
        enabled: enabled,
        savingsMinor: savingsMinor,
        privacy: privacy,
        now: now ?? DateTime.now(),
      ),
    );
    _queue = next.catchError((Object _) {});
    return next;
  }

  Future<void> _syncRoundUpReminder({
    required bool enabled,
    required int savingsMinor,
    required bool privacy,
    required DateTime now,
  }) async {
    try {
      final allowed = await areNotificationsEnabled();
      if (!enabled || savingsMinor <= 0 || !allowed) {
        await _plugin.cancel(id: _roundUpNotificationId);
        return;
      }
      final s = AppStrings(AppStrings.currentLanguageCode);
      final at = RoundUpReminder.nextPrompt(now);
      final exact = await canScheduleExact();
      final mode = exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
      await _plugin.zonedSchedule(
        id: _roundUpNotificationId,
        title: s.roundupReminderNotificationTitle,
        body: roundUpReminderBody(s, savingsMinor, privacy: privacy),
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: _roundUpDetails(privacy),
        androidScheduleMode: mode,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        payload: 'roundup:weekly',
      );
    } on PlatformException catch (e) {
      // Exact-alarm permission can be revoked between the check and the call.
      debugPrint('round-up exact schedule failed ($e) — retrying inexact');
      try {
        final s = AppStrings(AppStrings.currentLanguageCode);
        final at = RoundUpReminder.nextPrompt(now);
        await _plugin.zonedSchedule(
          id: _roundUpNotificationId,
          title: s.roundupReminderNotificationTitle,
          body: roundUpReminderBody(s, savingsMinor, privacy: privacy),
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: _roundUpDetails(privacy),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: 'roundup:weekly',
        );
      } catch (e2) {
        debugPrint('round-up reminder schedule failed: $e2');
      }
    } catch (e) {
      debugPrint('round-up reminder sync failed: $e');
    }
  }

  NotificationDetails _roundUpDetails(bool privacy) {
    final s = AppStrings(AppStrings.currentLanguageCode);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _roundUpChannelId,
        s.roundupReminderChannelName,
        channelDescription: s.roundupReminderChannelDesc,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        category: AndroidNotificationCategory.reminder,
        visibility: privacy
            ? NotificationVisibility.private
            : NotificationVisibility.public,
      ),
    );
  }

  // ---------- persisted id bookkeeping ----------

  Map<int, int> _readScheduled() {
    final raw = _sp.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return {
        for (final entry in map.entries)
          if (int.tryParse(entry.key) != null &&
              entry.value is num)
            int.parse(entry.key): (entry.value as num).toInt(),
      };
    } catch (_) {
      return const {};
    }
  }

  Future<void> _writeScheduled(Map<int, int> map) async {
    await _sp.setString(
      _prefsKey,
      jsonEncode({
        for (final entry in map.entries) '${entry.key}': entry.value,
      }),
    );
  }
}
