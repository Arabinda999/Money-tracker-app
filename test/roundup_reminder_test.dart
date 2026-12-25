import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/roundup_plan.dart';
import 'package:dhan_diary/domain/models/roundup_reminder.dart';
import 'package:dhan_diary/features/goals/goals_screen.dart';
import 'package:dhan_diary/features/reminders/reminder_notifications.dart';
import 'package:dhan_diary/features/reminders/reminders_providers.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

class _RecordingScheduler extends NoopReminderScheduler {
  bool notificationsEnabled = true;
  bool requestResult = true;
  int requestCount = 0;
  final calls = <({bool enabled, int savingsMinor, bool privacy})>[];

  @override
  Future<bool> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool> requestNotifications() async {
    requestCount++;
    notificationsEnabled = requestResult;
    return requestResult;
  }

  @override
  Future<void> syncRoundUpReminder({
    required bool enabled,
    required int savingsMinor,
    required bool privacy,
    DateTime? now,
  }) async {
    calls.add((enabled: enabled, savingsMinor: savingsMinor, privacy: privacy));
  }
}

/// Roadmap B7: optional weekly round-up save prompt (no automatic debits).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
  });

  tearDown(() => db.close());

  group('RoundUpReminder', () {
    test('next prompt is today when Monday is before 09:00', () {
      expect(
        RoundUpReminder.nextPrompt(DateTime(2026, 12, 21, 8, 30)),
        DateTime(2026, 12, 21, 9),
      );
    });

    test('next prompt skips a full week on Monday at/after 09:00', () {
      expect(
        RoundUpReminder.nextPrompt(DateTime(2026, 12, 21, 9)),
        DateTime(2026, 12, 28, 9),
      );
      expect(
        RoundUpReminder.nextPrompt(DateTime(2026, 12, 21, 9, 1)),
        DateTime(2026, 12, 28, 9),
      );
    });

    test('next prompt is the coming Monday from other days', () {
      expect(
        RoundUpReminder.nextPrompt(DateTime(2026, 12, 23, 18, 45)),
        DateTime(2026, 12, 28, 9),
      );
      expect(
        RoundUpReminder.nextPrompt(DateTime(2026, 12, 20, 23, 59)),
        DateTime(2026, 12, 21, 9),
      );
    });

    test('normalizeStep keeps valid steps and falls back to ₹10', () {
      expect(RoundUpPlan.normalizeStep(null), 1000);
      expect(RoundUpPlan.normalizeStep(500), 1000);
      expect(RoundUpPlan.normalizeStep(2000), 2000);
      expect(RoundUpPlan.normalizeStep(5000), 5000);
    });

    test('notification copy formats the amount and masks in privacy mode', () {
      final en = AppStrings('en');
      expect(
        roundUpReminderBody(en, 1100, privacy: false),
        'Set aside ₹11 this week',
      );
      expect(
        roundUpReminderBody(en, 1100, privacy: true),
        'Set aside ₹•••• this week',
      );
      for (final code in ['hi', 'or']) {
        final s = AppStrings(code);
        expect(roundUpReminderBody(s, 1100, privacy: true), contains('₹••••'));
        expect(roundUpReminderBody(s, 1100, privacy: false), contains('₹11'));
      }
    });
  });

  Future<void> pumpGoals(
    WidgetTester tester,
    _RecordingScheduler scheduler, {
    double textScale = 1.0,
    Size size = const Size(420, 1800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          reminderSchedulerProvider.overrideWithValue(scheduler),
        ],
        child: const MaterialApp(
          home: Scaffold(body: GoalsScreen(embedded: true)),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<void> settleAsync(WidgetTester tester) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  Future<void> seedWeekExpenses() async {
    await seedBasic(db);
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 12500, // ₹125 -> ₹130 at ₹10 step (+₹5)
      accountId: 1,
      categoryId: 1,
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 3400, // ₹34 -> ₹40 (+₹6)
      accountId: 1,
      categoryId: 1,
      at: now,
    );
  }

  testWidgets('opt-in schedules this week spare change and opt-out cancels', (
    tester,
  ) async {
    await seedWeekExpenses();
    final scheduler = _RecordingScheduler();
    await pumpGoals(tester, scheduler);

    expect(find.text('Weekly round-up reminder'), findsOneWidget);
    expect(scheduler.calls, isEmpty);

    await tester.tap(find.text('Weekly round-up reminder'));
    await tester.pump();
    await settleAsync(tester);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(RoundUpReminder.prefsKeyEnabled), isTrue);
    expect(scheduler.calls, isNotEmpty);
    expect(scheduler.calls.last.enabled, isTrue);
    expect(scheduler.calls.last.savingsMinor, 1100); // ₹5 + ₹6
    expect(scheduler.calls.last.privacy, isFalse);

    await tester.tap(find.text('Weekly round-up reminder'));
    await tester.pump();
    await settleAsync(tester);

    expect(prefs.getBool(RoundUpReminder.prefsKeyEnabled), isFalse);
    expect(scheduler.calls.last.enabled, isFalse);
    await unmount(tester);
  });

  testWidgets('denied notification permission keeps the reminder off', (
    tester,
  ) async {
    await seedWeekExpenses();
    final scheduler = _RecordingScheduler()
      ..notificationsEnabled = false
      ..requestResult = false;
    await pumpGoals(tester, scheduler);

    await tester.tap(find.text('Weekly round-up reminder'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(scheduler.requestCount, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(RoundUpReminder.prefsKeyEnabled), isNull);
    expect(scheduler.calls, isEmpty);
    expect(
      find.text('Allow notifications to get the weekly round-up reminder.'),
      findsOneWidget,
    );
    await unmount(tester);
  });

  testWidgets('privacy mode masks the scheduled prompt amount', (tester) async {
    SharedPreferences.setMockInitialValues({'privacy_mode': true});
    await seedWeekExpenses();
    final scheduler = _RecordingScheduler();
    await pumpGoals(tester, scheduler);

    await tester.tap(find.text('Weekly round-up reminder'));
    await tester.pump();
    await settleAsync(tester);

    expect(scheduler.calls.last.enabled, isTrue);
    expect(scheduler.calls.last.privacy, isTrue);
    await unmount(tester);
  });

  testWidgets('round-up reminder toggle fits 360dp at 200% text', (
    tester,
  ) async {
    await seedWeekExpenses();
    final scheduler = _RecordingScheduler();
    await pumpGoals(
      tester,
      scheduler,
      textScale: 2.0,
      size: const Size(360, 2400),
    );

    expect(find.text('Weekly round-up reminder'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });
}
