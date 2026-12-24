import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/reminders/bill_calendar_screen.dart';
import 'package:dhan_diary/features/reminders/reminder_notifications.dart';
import 'package:dhan_diary/features/reminders/reminder_ui.dart';
import 'package:dhan_diary/features/reminders/reminders_providers.dart';
import 'package:dhan_diary/features/reminders/reminders_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Phase 7 Reminders: urgency sections, privacy masking, calendar filtering,
/// mark-paid → Undo, editor validation and delete → Undo.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late ReminderRepository repo;
  final now = DateTime.now();
  final today = AppDate.civil(now);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    repo = ReminderRepository(db);
  });

  tearDown(() => db.close());

  Future<int> add({
    required String title,
    required DateTime due,
    int amount = 0,
    RepeatKind repeat = RepeatKind.once,
    String leads = '1,0',
    ReminderKind kind = ReminderKind.custom,
    String time = '09:00',
  }) => repo.create(
    title: title,
    kind: kind,
    dueDate: due,
    amountMinor: amount,
    dueTime: time,
    leads: leads.split(',').map(int.parse).toList(),
    repeat: repeat,
  );

  Future<void> pumpScreen(
    WidgetTester tester, {
    bool privacy = false,
    ReminderScheduler? scheduler,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          reminderSchedulerProvider.overrideWithValue(
            scheduler ?? NoopReminderScheduler(),
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          ),
          home: const RemindersScreen(),
        ),
      ),
    );
    if (privacy) {
      final container = ProviderScope.containerOf(
        tester.element(find.byType(RemindersScreen)),
      );
      await container.read(themeControllerProvider.notifier).setPrivacy(true);
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> pumpLocalizedScreen(WidgetTester tester, String code) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          reminderSchedulerProvider.overrideWithValue(NoopReminderScheduler()),
        ],
        child: MaterialApp(
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
          ),
          locale: Locale(code),
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const RemindersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> clearSnackbars(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  /// Disposes the ProviderScope (and its drift stream) *inside* the fake async
  /// zone, otherwise a zero-duration close timer leaks into teardown.
  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('lists reminders by urgency and masks amounts in privacy mode', (
    tester,
  ) async {
    await add(
      title: 'LIC premium',
      due: today.subtract(const Duration(days: 3)),
      amount: 1525000,
      repeat: RepeatKind.untilPaid,
      kind: ReminderKind.insurance,
      leads: '7,3,1,0',
    );
    await add(
      title: 'House rent',
      due: today,
      amount: 2500000,
      repeat: RepeatKind.monthly,
      kind: ReminderKind.rent,
      leads: '3,1,0',
    );
    await add(
      title: 'Electricity bill',
      due: today.add(const Duration(days: 3)),
      amount: 186000,
      kind: ReminderKind.bill,
      leads: '3,1,0',
    );
    await add(
      title: 'Term insurance',
      due: today.add(const Duration(days: 20)),
      amount: 800000,
    );
    final doneId = await add(
      title: 'Passport fee',
      due: today.subtract(const Duration(days: 10)),
      amount: 150000,
    );
    await repo.markHandled(doneId);

    await pumpScreen(tester);

    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Next 7 days'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Overdue by 3 days'), findsOneWidget);
    expect(find.text('Due today'), findsOneWidget);
    expect(find.text('Due in 3 days'), findsOneWidget);
    expect(find.text('₹15,250'), findsOneWidget);
    expect(find.text('₹25,000'), findsOneWidget);

    // Privacy mode replaces every amount with dots after a refresh.
    await pumpScreen(tester, privacy: true);
    expect(find.text('₹15,250'), findsNothing);
    expect(find.text('₹25,000'), findsNothing);
    expect(find.textContaining('₹••••'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('mark done moves a one-off to Done and Undo restores it', (
    tester,
  ) async {
    await add(title: 'Water bill', due: today, amount: 45000);
    await pumpScreen(tester);

    expect(find.text('Marked done'), findsNothing);
    await tester.tap(find.byTooltip('Mark paid / done'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('Marked done'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Today'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Done'), findsNothing);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('calendar filters to a selected day and shows empty days', (
    tester,
  ) async {
    await add(title: 'Water bill', due: today, amount: 45000);
    await pumpScreen(tester);

    await tester.tap(find.byTooltip('Show calendar'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('Mon'), findsOneWidget);

    // Pick a different day in the same month (never the 1st if today is the
    // 1st, so the header is not "Today").
    final other = today.day == 1
        ? DateTime(today.year, today.month, 15)
        : DateTime(today.year, today.month, 1);
    await tester.tap(find.text('${other.day}'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    // The calendar fills the first screen; scroll to the selected-day list.
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    expect(find.text('Water bill'), findsNothing);
    expect(find.text('Nothing due on this day.'), findsOneWidget);
    expect(find.text('Due ${AppDate.fmtDate(other)}'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('editor validates and adds a reminder to the database', (
    tester,
  ) async {
    await pumpScreen(tester);
    expect(find.text('No reminders yet'), findsOneWidget);

    await tester.tap(find.byTooltip('New reminder'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('New reminder'), findsOneWidget);

    await tester.ensureVisible(find.text('Add reminder'));
    await tester.tap(find.text('Add reminder'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Give the reminder a name'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'What is it?'),
      'Term insurance',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Amount (optional)'),
      '2500',
    );
    await tester.ensureVisible(find.text('Add reminder'));
    await tester.tap(find.text('Add reminder'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    final rows = await repo.allOnce();
    expect(rows, hasLength(1));
    expect(rows.single.title, 'Term insurance');
    expect(rows.single.amountMinor, 250000);
    expect(rows.single.dueDate, AppDate.dateKey(today));
    expect(find.text('Term insurance'), findsOneWidget);
    expect(find.text('Reminder added'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('delete from the editor can be undone', (tester) async {
    await add(title: 'Gym membership', due: today, amount: 199900);
    await pumpScreen(tester);

    await tester.tap(find.text('Gym membership'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('Edit reminder'), findsOneWidget);

    await tester.ensureVisible(find.text('Delete'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(await repo.allOnce(), isEmpty);
    expect(find.text('Reminder deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(await repo.allOnce(), hasLength(1));
    expect(find.text('Gym membership'), findsOneWidget);

    await clearSnackbars(tester);
    await unmount(tester);
  });

  testWidgets('shows the exact-alarm banner when reminders are downgraded', (
    tester,
  ) async {
    await add(title: 'Electricity bill', due: today, amount: 186000);
    final scheduler = _ExactOffScheduler();
    await pumpScreen(tester, scheduler: scheduler);

    expect(find.text('Allow exact alarms'), findsOneWidget);
    expect(
      find.textContaining('Android may delay reminders by minutes'),
      findsOneWidget,
    );

    await unmount(tester);
  });

  testWidgets(
    'points to Settings when Android refuses the exact-alarm prompt',
    (tester) async {
      await add(title: 'Electricity bill', due: today, amount: 186000);
      final scheduler = _ExactOffScheduler();
      await pumpScreen(tester, scheduler: scheduler);

      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle(const Duration(milliseconds: 300));

      expect(scheduler.exactRequests, 1);
      expect(
        find.textContaining('Settings → Apps → Dhan Diary'),
        findsOneWidget,
      );

      await unmount(tester);
    },
  );

  testWidgets('clears the banner once exact alarms are granted', (
    tester,
  ) async {
    await add(title: 'Electricity bill', due: today, amount: 186000);
    final scheduler = _ExactOffScheduler();
    await pumpScreen(tester, scheduler: scheduler);
    expect(find.text('Allow exact alarms'), findsOneWidget);

    scheduler.grant = true;
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.text('Allow exact alarms'), findsNothing);
    await unmount(tester);
  });

  testWidgets('More menu opens the bill calendar', (tester) async {
    await add(title: 'Rent', due: today, amount: 1500000);
    await pumpScreen(tester);

    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.tap(find.text('Bill calendar').last);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(find.byType(BillCalendarScreen), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
    await unmount(tester);
  });

  test('reminder kind and repeat labels localise', () {
    final hi = AppStrings('hi');
    final or = AppStrings('or');

    expect(ReminderKind.loanEmi.label(hi), hi.billKindEmi);
    expect(ReminderKind.cardDue.label(or), or.reminderKindCreditCardBill);
    expect(ReminderKind.custom.label(hi), hi.netWorthCustom);
    expect(RepeatKind.once.shortLabel(hi), hi.repeatOneTime);
    expect(RepeatKind.monthly.shortLabel(or), or.monthly);
    expect(RepeatKind.untilPaid.label(hi), hi.repeatUntilPaid);
    expect(RepeatKind.monthly.label(or), or.repeatEveryMonth);
  });

  testWidgets('reminders list and editor render Hindi labels', (tester) async {
    addTearDown(() => AppStrings.currentLanguageCode = 'en');
    final hi = AppStrings('hi');
    await add(
      title: 'Water bill',
      due: today,
      amount: 45000,
      kind: ReminderKind.rent,
      repeat: RepeatKind.monthly,
    );
    await pumpLocalizedScreen(tester, 'hi');

    expect(find.text(hi.remindersTitle), findsOneWidget);
    expect(find.text(hi.today), findsOneWidget);
    expect(find.text(hi.monthly), findsOneWidget);
    expect(find.byTooltip(hi.reminderNew), findsOneWidget);
    expect(find.byTooltip(hi.reminderMarkPaidDone), findsOneWidget);

    await tester.tap(find.byTooltip(hi.reminderNew));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text(hi.reminderNew), findsOneWidget);
    expect(find.text(hi.reminderNameLabel), findsOneWidget);
    expect(find.text(hi.reminderOnDay), findsOneWidget);
    expect(find.text(hi.repeatOneTime), findsOneWidget);
    expect(find.text(hi.reminderActive), findsOneWidget);
    expect(find.text(hi.reminderAddButton), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('reminders calendar renders Odia labels', (tester) async {
    addTearDown(() => AppStrings.currentLanguageCode = 'en');
    final or = AppStrings('or');
    await add(title: 'Rent', due: today, amount: 1500000);
    await pumpLocalizedScreen(tester, 'or');

    expect(find.text(or.remindersTitle), findsOneWidget);
    expect(find.text(or.today), findsOneWidget);
    expect(find.byTooltip(or.reminderShowCalendar), findsOneWidget);

    await tester.tap(find.byTooltip(or.reminderShowCalendar));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.byTooltip(or.reminderShowList), findsOneWidget);
    expect(find.text(or.text('weekdayMon')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(or.addMoney),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(or.addMoney), findsOneWidget);

    await unmount(tester);
  });
}

/// Android that denies exact alarms, like Android 14 with the permission off.
class _ExactOffScheduler extends NoopReminderScheduler {
  bool grant = false;
  int exactRequests = 0;

  @override
  Future<bool> canScheduleExact() async => grant;

  @override
  Future<bool> requestExactAlarms() async {
    exactRequests++;
    return grant;
  }
}
