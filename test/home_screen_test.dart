import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/repositories/repositories.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/home_summary.dart';
import 'package:dhan_diary/domain/models/month_recap.dart';
import 'package:dhan_diary/features/budgets/budgets_screen.dart';
import 'package:dhan_diary/features/home/home_providers.dart';
import 'package:dhan_diary/features/home/home_screen.dart';
import 'package:dhan_diary/features/quick_entry/quick_entry_sheet.dart';
import 'package:dhan_diary/features/reminders/bill_calendar_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';
import 'package:dhan_diary/features/sms_capture/sms_capture_providers.dart';
import 'package:dhan_diary/features/sms_capture/sms_reader.dart';
import 'package:dhan_diary/features/tips/tip_card.dart';
import 'package:dhan_diary/features/tips/tips_catalog.dart';
import 'package:dhan_diary/features/tips/tips_controller.dart';
import 'package:dhan_diary/features/tips/tips_models.dart';

import 'db_helper.dart';

/// Simulates the Play build: the flavor declares no SMS permissions.
class _NoInboxReader extends SmsReader {
  const _NoInboxReader();

  @override
  Future<bool> hasInboxCapability() async => false;
}

/// Simulates the sideload build on a test host that is not Android.
class _InboxReader extends SmsReader {
  const _InboxReader();

  @override
  Future<bool> hasInboxCapability() async => true;
}

/// Sprint 3 Item 2: Home "Safe to spend" hero + Tools row.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
    await seedBasic(db);
  });

  tearDown(() => db.close());

  Future<void> seedMonth() async {
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.income,
      amountMinor: 5000000, // ₹50,000
      accountId: await idOfAccount(db, 'HDFC'),
      categoryId: await idOfCategory(db, 'Salary'),
      note: 'Salary',
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 1000000, // ₹10,000
      accountId: await idOfAccount(db, 'Cash'),
      categoryId: await idOfCategory(db, 'Food'),
      note: 'Groceries',
      at: now,
    );
  }

  Future<void> setOverallBudget(int minor) => BudgetRepository(
    db,
  ).upsert(categoryId: null, amountMinor: minor, rollover: false);

  Future<void> pumpHome(
    WidgetTester tester, {
    double textScale = 1.0,
    bool inboxCapable = true,
    Size size = const Size(420, 1400),
    double paddingTop = 0,
    HomeSummary? summaryOverride,
    MonthRecap? recapOverride,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = FakeViewPadding(top: paddingTop);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          smsReaderProvider.overrideWithValue(
            inboxCapable ? const _InboxReader() : const _NoInboxReader(),
          ),
          // Load the bundled catalog from disk so tests don't depend on the
          // platform asset channel timing.
          tipsCatalogProvider.overrideWith(
            (ref) async => TipCatalog.parse(
              File('assets/tips/tips_v1.json').readAsStringSync(),
            ),
          ),
          if (summaryOverride != null)
            homeSummaryProvider.overrideWith(
              (ref) => Stream.value(summaryOverride),
            ),
          // Default to "no recap" so older tests are isolated from the real
          // date-dependent comparison; recap tests pass a fixed recap.
          monthRecapProvider.overrideWith(
            (ref) => Stream.value(recapOverride),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('hero shows safe-to-spend and the four tools', (tester) async {
    await seedMonth();
    await setOverallBudget(3000000); // ₹30,000

    await pumpHome(tester);

    // Hero headline + per-day suffix.
    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.text('/day'), findsOneWidget);
    expect(find.textContaining('days left'), findsOneWidget);

    // Mini stats: budget set ⇒ the "Budget left" stat appears too.
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);
    expect(find.text('Budget left'), findsOneWidget);

    // Tools row.
    expect(find.text('Add expense'), findsOneWidget);
    expect(find.text('Add income'), findsOneWidget);
    expect(find.text('Scan SMS'), findsOneWidget);
    expect(find.text('Budgets'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('Play build labels the SMS tool as import, not scan', (
    tester,
  ) async {
    await pumpHome(tester, inboxCapable: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('Import SMS'), findsOneWidget);
    expect(find.text('Scan SMS'), findsNothing);

    await unmount(tester);
  });

  testWidgets('without a budget the hero hides the days-left chip and '
      'Budget-left stat', (tester) async {
    await seedMonth();

    await pumpHome(tester);

    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.textContaining('days left'), findsNothing);
    expect(find.text('Budget left'), findsNothing);

    // Income-only fallback still shows the three core stats.
    expect(find.text('Income'), findsOneWidget);
    expect(find.text('Spent'), findsOneWidget);
    expect(find.text('Savings'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('empty month still renders the hero and the tools row', (
    tester,
  ) async {
    await pumpHome(tester);

    expect(find.text('Safe to spend'), findsOneWidget);
    expect(find.text('/day'), findsOneWidget);
    expect(find.text('Budgets'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('compact header: greeting and long name on one line each at '
      '200% text, no overflow', (tester) async {
    const longName = 'Arabinda Kumar Mohapatra Panigrahi';
    await ProfileRepository(db).create(
      name: longName,
      monthlyIncomeMinor: 5000000,
      incomeDay: 1,
      currency: 'INR',
    );

    await pumpHome(tester, textScale: 2.0);

    // Greeting and name are separate single-line rows (not "$greeting, $name").
    expect(find.textContaining('$longName,'), findsNothing);
    expect(find.text(longName), findsOneWidget);
    // Exactly one of the greetings is shown, ending with a comma.
    final greeting = [
      'Good morning,',
      'Good afternoon,',
      'Good evening,',
      'Good night,',
    ].where((g) => find.text(g).evaluate().isNotEmpty).toList();
    expect(greeting, hasLength(1));

    // No RenderFlex overflow or layout exceptions.
    expect(tester.takeException(), isNull);

    await unmount(tester);
  });

  testWidgets(
    'top bar respects the status bar inset and stays pinned on scroll',
    (tester) async {
      await seedMonth();
      await pumpHome(tester, size: const Size(360, 800), paddingTop: 28);
      await tester.pumpAndSettle(const Duration(milliseconds: 250));

      final greetings = [
        'Good morning,',
        'Good afternoon,',
        'Good evening,',
        'Good night,',
      ];
      final greeting = greetings.firstWhere(
        (g) => find.text(g).evaluate().isNotEmpty,
      );
      final before = tester.getTopLeft(find.text(greeting));
      expect(before.dy, greaterThanOrEqualTo(28));

      // The header sits in a real pinned, translucent top bar.
      final appBar = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
      expect(appBar.pinned, isTrue);
      expect(appBar.backgroundColor!.a, lessThan(1.0));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle(const Duration(milliseconds: 200));

      // Still under the status bar (not under the clock), still visible.
      expect(find.text(greeting), findsOneWidget);
      final after = tester.getTopLeft(find.text(greeting));
      expect(after.dy, greaterThanOrEqualTo(28));
      expect(after.dy, lessThan(before.dy + 1));
      expect(tester.takeException(), isNull);

      await unmount(tester);
    },
  );

  testWidgets('money tip shows on Home and pull-to-refresh rotates it '
      'without a consecutive repeat', (tester) async {
    await seedMonth();
    await pumpHome(tester);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    final container = ProviderScope.containerOf(
      tester.element(find.byType(TipCardHost)),
    );
    final first = container.read(tipsControllerProvider).tip;
    expect(first, isNotNull);
    expect(find.text(first!.textFor('en')), findsOneWidget);

    await tester.fling(
      find.byType(Scrollable).first,
      const Offset(0, 400),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));

    final second = container.read(tipsControllerProvider).tip!;
    expect(second.id, isNot(first.id));
    expect(find.text(second.textFor('en')), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('Tapping "Add expense" opens Quick Entry, "Budgets" opens '
      'Budgets', (tester) async {
    await pumpHome(tester);

    await tester.tap(find.text('Add expense'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.byType(QuickEntrySheet), findsOneWidget);

    // Close the sheet before checking the second tool.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.tap(find.text('Budgets'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.byType(BudgetsScreen), findsOneWidget);

    await unmount(tester);
  });

  // ---- Spending forecast on the hero (roadmap B1) -------------------------
  //
  // The provider is overridden with a fixed-date summary so these tests are
  // independent of the real device date (day 1-4 or month-end would hide it).
  HomeSummary forecastSummary({
    required DateTime now,
    required int expenseMinor,
    int incomeMinor = 0,
  }) {
    final window = MonthWindow.fromCustomStart(1, now);
    return HomeSummary.compute(
      incomeMinor: incomeMinor,
      expenseMinor: expenseMinor,
      overallBudgetMinor: null,
      window: window,
      now: now,
    );
  }

  testWidgets('hero shows a labelled month-end estimate once 5+ days have '
      'data, and the breakdown explains it', (tester) async {
    // 10 Nov 2026 (30-day month), spent ₹10,000 → pace ₹1,000/day →
    // month-end estimate ₹30,000.
    final summary = forecastSummary(
      now: DateTime(2026, 11, 10, 19),
      expenseMinor: 1000000,
    );
    expect(summary.forecast!.projectedMinor, 3000000);
    await pumpHome(tester, summaryOverride: summary);

    // Never presented as fact: "≈" plus a basis line naming the days used.
    expect(
      find.text('At this pace, month-end spend ≈ ₹30,000'),
      findsOneWidget,
    );
    expect(find.text('Estimate from 10 days so far'), findsOneWidget);

    // TalkBack reads the estimate as one labelled sentence.
    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        RegExp(
          r'Spending forecast \(estimate\): at this pace, month-end '
          r'spend is about ₹30,000, based on 10 days so far\.',
        ),
      ),
      findsOneWidget,
    );
    semantics.dispose();

    // Tapping the hero opens the breakdown with the formula and basis.
    await tester.tap(find.text('Safe to spend'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Spending forecast (estimate)'), findsOneWidget);
    expect(
      find.textContaining('Spending so far ÷ days elapsed'),
      findsOneWidget,
    );
    expect(find.text('Based on 10 of 30 days'), findsOneWidget);
    expect(find.text('₹30,000'), findsWidgets);

    await unmount(tester);
  });

  testWidgets('hero hides the estimate before 5 days of data or with no '
      'spending', (tester) async {
    final early = forecastSummary(
      now: DateTime(2026, 11, 4, 19),
      expenseMinor: 1000000,
    );
    expect(early.forecast, isNull);
    await pumpHome(tester, summaryOverride: early);
    expect(find.textContaining('At this pace'), findsNothing);
    expect(find.textContaining('Estimate from'), findsNothing);
    await unmount(tester);

    final empty = forecastSummary(
      now: DateTime(2026, 11, 10, 19),
      expenseMinor: 0,
      incomeMinor: 5000000,
    );
    expect(empty.forecast, isNull);
    await pumpHome(tester, summaryOverride: empty);
    expect(find.textContaining('At this pace'), findsNothing);
    expect(find.textContaining('Estimate from'), findsNothing);
    await unmount(tester);
  });

  testWidgets('privacy mode masks the forecast amount', (tester) async {
    final summary = forecastSummary(
      now: DateTime(2026, 11, 10, 19),
      expenseMinor: 1000000,
    );
    await pumpHome(tester, summaryOverride: summary);
    expect(
      find.text('At this pace, month-end spend ≈ ₹30,000'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Privacy mode'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('At this pace, month-end spend ≈ ₹••••'), findsOneWidget);
    expect(find.text('At this pace, month-end spend ≈ ₹30,000'), findsNothing);
    await unmount(tester);
  });

  testWidgets('forecast line fits 360dp at 200% text without overflow', (
    tester,
  ) async {
    final summary = forecastSummary(
      now: DateTime(2026, 11, 10, 19),
      expenseMinor: 1000000,
    );
    await pumpHome(
      tester,
      textScale: 2.0,
      size: const Size(360, 800),
      summaryOverride: summary,
    );
    expect(
      find.text('At this pace, month-end spend ≈ ₹30,000'),
      findsOneWidget,
    );
    expect(find.text('Estimate from 10 days so far'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  // ---- "What changed this month" recap card (roadmap B2) ------------------
  //
  // Fixed recap objects keep these tests independent of the real device date;
  // the window math itself is covered in test/month_recap_test.dart.
  const sampleRecap = MonthRecap(
    daysCompared: 10,
    shifts: [
      CategoryShift(
        categoryName: 'Food',
        categoryEmoji: '🍽️',
        currentMinor: 600000,
        previousMinor: 400000,
      ),
      CategoryShift(
        categoryName: 'Transport',
        categoryEmoji: '🚌',
        currentMinor: 100000,
        previousMinor: 300000,
      ),
      CategoryShift(
        categoryName: null,
        categoryEmoji: null,
        currentMinor: 0,
        previousMinor: 80000,
      ),
    ],
  );

  testWidgets('recap card lists factual shifts with TalkBack labels', (
    tester,
  ) async {
    await pumpHome(tester, recapOverride: sampleRecap);

    expect(find.text('What changed this month'), findsOneWidget);
    expect(
      find.text('First 10 days vs same days last month'),
      findsOneWidget,
    );
    expect(find.text('Food'), findsOneWidget);
    expect(find.text('₹2,000 more'), findsOneWidget);
    expect(find.text('Transport'), findsOneWidget);
    expect(find.text('₹2,000 less'), findsOneWidget);
    expect(find.text('Uncategorised'), findsOneWidget);
    expect(find.text('₹800 less'), findsOneWidget);

    // TalkBack reads each row as one factual sentence.
    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        'Food: ₹2,000 more than the same days last month',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Transport: ₹2,000 less than the same days last month',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Uncategorised: ₹800 less than the same days last month',
      ),
      findsOneWidget,
    );
    semantics.dispose();

    await unmount(tester);
  });

  testWidgets('recap card is hidden when there is nothing to compare', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(find.text('What changed this month'), findsNothing);
    expect(find.textContaining('vs same days last month'), findsNothing);
    await unmount(tester);
  });

  testWidgets('privacy mode masks recap amounts in text and TalkBack', (
    tester,
  ) async {
    await pumpHome(tester, recapOverride: sampleRecap);
    expect(find.text('₹2,000 more'), findsOneWidget);

    await tester.tap(find.byTooltip('Privacy mode'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.text('₹2,000 more'), findsNothing);
    expect(find.text('₹2,000 less'), findsNothing);
    expect(find.text('₹800 less'), findsNothing);
    expect(find.text('₹•••• more'), findsOneWidget);
    expect(find.text('₹•••• less'), findsNWidgets(2));

    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        'Food: ₹•••• more than the same days last month',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'₹2,000.*same days last month')),
      findsNothing,
    );
    semantics.dispose();
    await unmount(tester);
  });

  testWidgets('recap card fits 360dp at 200% text without overflow', (
    tester,
  ) async {
    await pumpHome(
      tester,
      textScale: 2.0,
      size: const Size(360, 2400),
      recapOverride: sampleRecap,
    );
    expect(find.text('What changed this month'), findsOneWidget);
    expect(find.text('₹2,000 more'), findsOneWidget);
    expect(find.text('₹800 less'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await unmount(tester);
  });

  testWidgets('upcoming strip calendar action opens the bill calendar', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(find.byType(BillCalendarScreen), findsNothing);

    await tester.tap(find.byTooltip('Bill calendar'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    expect(find.byType(BillCalendarScreen), findsOneWidget);
    expect(find.text('Bill calendar'), findsOneWidget);
    expect(
      find.text('No EMIs, card bills or reminders due this month.'),
      findsOneWidget,
    );
    await unmount(tester);
  });
}
