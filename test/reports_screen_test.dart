import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/reports/report_charts.dart';
import 'package:dhan_diary/features/reports/report_search_screen.dart';
import 'package:dhan_diary/features/reports/reports_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Phase 8 Reports: monthly rendering, privacy masking, yearly zoom,
/// export sheet wiring and report search.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  void setPhoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(420, 960);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> seedMonth(AppDatabase db) async {
    final now = DateTime.now();
    // Keep the second expense in the current month even when the suite runs
    // on the 1st (where yesterday falls into the previous month).
    final noon = DateTime(now.year, now.month, now.day, 12);
    final earlier = now.day > 1
        ? noon.subtract(const Duration(days: 1))
        : noon.subtract(const Duration(hours: 2));
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 125000,
      accountId: 1,
      categoryId: await idOfCategory(db, 'Food'),
      note: 'Lunch',
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.income,
      amountMinor: 500000,
      accountId: 2,
      categoryId: await idOfCategory(db, 'Salary'),
      note: 'November salary',
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 34000,
      accountId: 1,
      categoryId: await idOfCategory(db, 'Transport'),
      note: 'Metro card',
      at: earlier,
    );
  }

  Future<void> pumpReports(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: ReportsScreen()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('monthly report renders summary, heat-map, categories, merchants',
      (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    final monthLabel = AppDate.fmtMonthYear(DateTime.now());
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text(monthLabel), findsOneWidget);
    expect(find.text('SPENT THIS MONTH'), findsOneWidget);
    expect(find.text('Spending calendar'), findsOneWidget);
    expect(find.text('Less'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(find.text('peak '), findsOneWidget);
    expect(find.text('Where it went'), findsOneWidget);
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Food'), findsWidgets);
    expect(find.textContaining('₹1,250'), findsWidgets);
    expect(find.textContaining('₹5,000'), findsWidgets);

    // Lower sections are lazily built — scroll the month list.
    await tester.drag(find.byType(ListView).first, const Offset(0, -800));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Top merchants & notes'), findsOneWidget);
    expect(find.text('Highlights'), findsOneWidget);
    expect(find.text('Biggest expense'), findsOneWidget);
    expect(find.text('Busiest day'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('tapping a heat-map day shows spend and entry count',
      (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    final cell = find.descendant(
      of: find.byType(SpendHeatMap),
      matching: find.text('${DateTime.now().day}'),
    );
    expect(cell, findsOneWidget);

    await tester.tap(cell);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    // On the 1st the "yesterday" seed lands on today, so today holds both
    // expense entries (Lunch + Metro card).
    final sameDay = DateTime.now().day == 1;
    expect(
      find.textContaining(sameDay ? '2 entries' : '1 entry'),
      findsOneWidget,
    );
    expect(find.textContaining('tap again to clear'), findsOneWidget);
    expect(
      find.textContaining(sameDay ? '₹1,590' : '₹1,250'),
      findsWidgets,
    );

    // Tapping the selected day clears the detail again.
    await tester.tap(cell);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.textContaining('tap again to clear'), findsNothing);
    expect(find.textContaining('Tap a day'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('privacy mode masks every report amount', (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    expect(find.textContaining('₹1,250'), findsWidgets);
    expect(find.textContaining('₹5,000'), findsWidgets);

    final ctx = tester.element(find.byType(ReportsScreen));
    ProviderScope.containerOf(ctx)
        .read(themeControllerProvider.notifier)
        .setPrivacy(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.textContaining('₹1,250'), findsNothing);
    expect(find.textContaining('₹5,000'), findsNothing);
    expect(find.textContaining('••••'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('switching to yearly shows 12-month chart and year highlights',
      (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('${DateTime.now().year}'), findsOneWidget);
    expect(find.text('Yearly report · Jan to Dec'), findsOneWidget);
    expect(find.text('Month by month'), findsOneWidget);
    expect(find.text('Tap a month'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Year highlights'), findsOneWidget);
    expect(find.text('Best savings month'), findsOneWidget);
    expect(find.text('Highest spend'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('tapping a yearly bar jumps the monthly pager to that month',
      (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    await tester.tap(find.text('Yearly'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    final chart = find.byType(YearBars);
    final rect = tester.getRect(chart);
    // Right-most slot = December of the visible year.
    await tester.tapAt(Offset(rect.left + rect.width * 11.5 / 12, rect.center.dy));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('${DateTime.now().year}'), findsNothing);
    expect(
      find.text(AppDate.fmtMonthYear(DateTime(DateTime.now().year, 12, 1))),
      findsOneWidget,
    );

    await unmount(tester);
  });

  testWidgets('arrows move to the next month and back', (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    final nextMonth = AppDate.addMonths(DateTime.now(), 1);
    await tester.tap(find.byTooltip('Next'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(find.text(AppDate.fmtMonthYear(nextMonth)), findsOneWidget);

    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(find.text(AppDate.fmtMonthYear(DateTime.now())), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('export sheet opens with PDF and CSV options', (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    await tester.tap(find.byTooltip('Export CSV / PDF'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Export report'), findsOneWidget);
    expect(find.text('A4 PDF, ready to share or save'), findsOneWidget);
    expect(find.text('Month'), findsOneWidget);
    expect(find.text('Year'), findsOneWidget);
    expect(find.text('Everything'), findsOneWidget);
    expect(find.textContaining('Exports always contain real amounts'),
        findsOneWidget);

    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(
      find.text('Excel-compatible CSV (UTF-8 BOM, not .xlsx)'),
      findsOneWidget,
    );

    await unmount(tester);
  });

  testWidgets('share monthly summary sends a clean text summary',
      (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    await pumpReports(tester);

    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(shareChannel, null));
    Map<dynamic, dynamic>? shareArgs;
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      shareArgs = call.arguments as Map<dynamic, dynamic>?;
      return 'dev.fluttercommunity.plus/share/success';
    });

    await tester.tap(find.byTooltip('Share monthly summary'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    expect(shareArgs, isNotNull, reason: 'share channel was invoked');
    final text = shareArgs!['text'] as String;
    expect(
      text,
      contains('Dhan Diary · ${AppDate.fmtMonthYear(DateTime.now())}'),
    );
    expect(text, contains('Spent: ₹1,590'));
    expect(text, contains('Income: ₹5,000'));
    expect(text, contains('Saved: ₹3,410 (68% of income)'));
    expect(text, contains('Top category: Food ₹1,250'));
    expect(text, contains('3 entries'));
    expect(shareArgs!['subject'], contains('money summary'));

    await unmount(tester);
  });

  testWidgets('report search filters by text and finds no-match state',
      (tester) async {
    setPhoneSize(tester);
    await seedMonth(db);
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(home: ReportSearchScreen()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Search every transaction'), findsOneWidget);
    expect(find.text('All years'), findsOneWidget);
    expect(find.text('${DateTime.now().year}'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Lunch');
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('1 match in 1 month'), findsOneWidget);
    expect(find.text('Lunch'), findsWidgets);
    expect(find.textContaining('Food'), findsWidgets);
    expect(find.textContaining('₹1,250'), findsWidgets);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.textContaining('No matches'), findsOneWidget);

    await unmount(tester);
  });
}
