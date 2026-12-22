import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/domain/models/bill_calendar.dart';
import 'package:dhan_diary/features/reminders/bill_calendar_providers.dart';
import 'package:dhan_diary/features/reminders/bill_calendar_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Roadmap B3: read-only bill calendar month view.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
  });

  tearDown(() => db.close());

  Future<void> pumpCalendar(
    WidgetTester tester,
    BillCalendar calendar, {
    bool privacy = false,
    double textScale = 1.0,
    Size size = const Size(420, 1600),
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
          billCalendarProvider.overrideWith((ref) => Stream.value(calendar)),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const BillCalendarScreen(),
        ),
      ),
    );
    if (privacy) {
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BillCalendarScreen)),
      );
      await container.read(themeControllerProvider.notifier).setPrivacy(true);
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  BillCalendar todayCalendar() {
    final key = AppDate.dateKey(today);
    return BillCalendar.from([
      BillEntry(
        dateKey: key,
        kind: BillKind.emi,
        title: 'Car Loan',
        amountMinor: 2500000,
      ),
      BillEntry(
        dateKey: key,
        kind: BillKind.card,
        title: 'HDFC Millennia',
        amountMinor: 800000,
      ),
      BillEntry(
        dateKey: key,
        kind: BillKind.reminder,
        title: 'Rent',
        amountMinor: 1500000,
      ),
    ]);
  }

  testWidgets('month grid marks days and lists the selected day with '
      'TalkBack labels', (tester) async {
    await pumpCalendar(tester, todayCalendar());

    expect(find.text('Bill calendar'), findsOneWidget);
    expect(find.textContaining('EMIs, unpaid card bills'), findsOneWidget);
    expect(find.text(AppDate.fmtMonthYear(today)), findsOneWidget);
    expect(find.text('Today · ${AppDate.fmtDate(today)}'), findsOneWidget);

    // Rows in EMI → card → reminder order with kind and amount.
    expect(find.text('Car Loan'), findsOneWidget);
    expect(find.text('HDFC Millennia'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('Loan EMI'), findsOneWidget);
    expect(find.text('Card bill'), findsOneWidget);
    expect(find.text('Reminder'), findsOneWidget);
    expect(find.text('₹25,000'), findsOneWidget);
    expect(find.text('₹8,000'), findsOneWidget);
    expect(find.text('₹15,000'), findsOneWidget);

    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel('${AppDate.fmtDate(today)}: 3 due'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Car Loan, Loan EMI, ₹25,000'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('HDFC Millennia, Card bill, ₹8,000'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Rent, Reminder, ₹15,000'), findsOneWidget);
    semantics.dispose();

    await unmount(tester);
  });

  testWidgets('tapping a day shows its bills and month arrows navigate', (
    tester,
  ) async {
    final otherDay = today.day == 1
        ? DateTime(today.year, today.month, 2)
        : DateTime(today.year, today.month, 1);
    final cal = BillCalendar.from([
      BillEntry(
        dateKey: AppDate.dateKey(otherDay),
        kind: BillKind.emi,
        title: 'Home Loan',
        amountMinor: 1200000,
      ),
    ]);
    await pumpCalendar(tester, cal);

    // Today has nothing; the month is not empty.
    expect(find.text('Nothing due on this day.'), findsOneWidget);

    final semantics = tester.ensureSemantics();
    final otherLabel = '${AppDate.fmtDate(otherDay)}: 1 due';
    expect(find.bySemanticsLabel(otherLabel), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(otherLabel));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    semantics.dispose();

    expect(find.text('Due ${AppDate.fmtDate(otherDay)}'), findsOneWidget);
    expect(find.text('Home Loan'), findsOneWidget);
    expect(find.text('₹12,000'), findsOneWidget);
    expect(find.text('Nothing due on this day.'), findsNothing);

    // Next month is empty and selects its first day.
    final nextMonth = DateTime(today.year, today.month + 1, 1);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text(AppDate.fmtMonthYear(nextMonth)), findsOneWidget);
    expect(find.text('Due ${AppDate.fmtDate(nextMonth)}'), findsOneWidget);
    expect(
      find.text('No EMIs, card bills or reminders due this month.'),
      findsOneWidget,
    );

    // Back to the current month selects today again.
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Today · ${AppDate.fmtDate(today)}'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('past unpaid entries are marked overdue', (tester) async {
    final prevMonth = DateTime(today.year, today.month - 1, 15);
    final cal = BillCalendar.from([
      BillEntry(
        dateKey: AppDate.dateKey(prevMonth),
        kind: BillKind.emi,
        title: 'Home Loan',
        amountMinor: 1200000,
      ),
    ]);
    await pumpCalendar(tester, cal);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text(AppDate.fmtMonthYear(prevMonth)), findsOneWidget);

    final semantics = tester.ensureSemantics();
    final dayLabel = '${AppDate.fmtDate(prevMonth)}: 1 due';
    expect(find.bySemanticsLabel(dayLabel), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(dayLabel));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(
      find.bySemanticsLabel('Home Loan, Loan EMI, Overdue, ₹12,000'),
      findsOneWidget,
    );
    semantics.dispose();

    expect(find.text('Due ${AppDate.fmtDate(prevMonth)}'), findsOneWidget);
    expect(find.text('Loan EMI · Overdue'), findsOneWidget);
    expect(find.text('₹12,000'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('privacy mode masks bill amounts in rows and TalkBack', (
    tester,
  ) async {
    await pumpCalendar(tester, todayCalendar(), privacy: true);

    expect(find.text('₹25,000'), findsNothing);
    expect(find.text('₹8,000'), findsNothing);
    expect(find.text('₹15,000'), findsNothing);
    expect(find.text('₹••••'), findsNWidgets(3));

    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Car Loan, Loan EMI, ₹••••'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'₹25,000')), findsNothing);
    semantics.dispose();

    await unmount(tester);
  });

  testWidgets('bill calendar fits 360dp at 200% text without overflow', (
    tester,
  ) async {
    await pumpCalendar(
      tester,
      todayCalendar(),
      textScale: 2.0,
      size: const Size(360, 2200),
    );
    expect(find.text('Car Loan'), findsOneWidget);
    expect(find.text('HDFC Millennia'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
    expect(find.text('₹25,000'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await unmount(tester);
  });
}
