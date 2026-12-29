import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/formatting/app_date.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/repositories/upi_mandate_repository.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/settings/settings_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';
import 'package:dhan_diary/features/upi_mandates/upi_mandate_editor_sheet.dart';
import 'package:dhan_diary/features/upi_mandates/upi_mandate_providers.dart';
import 'package:dhan_diary/features/upi_mandates/upi_mandate_tracker_screen.dart';

import 'db_helper.dart';

/// Roadmap B6: UPI autopay / mandate tracker.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SharedPreferences prefs;
  late UpiMandateRepository repo;
  final now = DateTime.now();
  final today = AppDate.civil(now);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = createTestDb();
    await seedBasic(db);
    repo = UpiMandateRepository(db);
  });

  tearDown(() => db.close());

  Finder fieldByLabel(String label) => find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );

  Future<int> addMandate({
    required String merchant,
    int amountMinor = 79900,
    MandateFrequency frequency = MandateFrequency.monthly,
    DateTime? anchorDate,
    String? note,
    bool isActive = true,
    bool isFromStatement = false,
  }) => repo.create(
    merchant: merchant,
    amountMinor: amountMinor,
    frequency: frequency,
    anchorDate: anchorDate ?? today,
    note: note,
    isActive: isActive,
    isFromStatement: isFromStatement,
  );

  Future<int> addImportedTx({
    required String merchant,
    String? note,
    int amountMinor = 79900,
    String? dateKey,
  }) {
    final stamp = now.millisecondsSinceEpoch;
    return db
        .into(db.transactions)
        .insert(
          TransactionsCompanion.insert(
            kind: TxKind.expense,
            amountMinor: amountMinor,
            accountId: 1,
            dateKey: dateKey ?? AppDate.dateKey(today),
            occurredAt: stamp,
            note: Value(note),
            merchant: Value(merchant),
            currency: 'INR',
            source: const Value(DataSource.import),
            createdAt: stamp,
            updatedAt: stamp,
          ),
        );
  }

  Future<ProviderContainer> pumpTracker(
    WidgetTester tester, {
    bool privacy = false,
    double textScale = 1.0,
    Size size = const Size(420, 1800),
    Stream<List<UpiMandate>>? streamOverride,
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
          if (streamOverride != null)
            upiMandatesProvider.overrideWith((ref) => streamOverride),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const UpiMandateTrackerScreen(),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(UpiMandateTrackerScreen)),
    );
    if (privacy) {
      await container.read(themeControllerProvider.notifier).setPrivacy(true);
    }
    if (settle) {
      await tester.pumpAndSettle(const Duration(milliseconds: 250));
    } else {
      await tester.pump();
    }
    return container;
  }

  Future<void> unmount(WidgetTester tester) async {
    // Flush snackbar auto-dismiss timers, then dispose the scope so Drift's
    // stream-cancel timers fire inside the fake-async zone.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('empty state, add validation and create persist a mandate', (
    tester,
  ) async {
    await pumpTracker(tester);

    expect(find.text('UPI autopay'), findsOneWidget);
    expect(find.textContaining('Track UPI autopay mandates'), findsOneWidget);
    expect(find.text('Add mandate'), findsOneWidget);
    expect(find.text('No mandates tracked yet'), findsOneWidget);
    expect(
      find.textContaining('Everything stays on this phone'),
      findsOneWidget,
    );

    await tester.tap(find.text('Add mandate'));
    await tester.pumpAndSettle();
    expect(find.byType(UpiMandateEditorSheet), findsOneWidget);
    expect(find.text('New mandate'), findsOneWidget);

    final saveInSheet = find.descendant(
      of: find.byType(UpiMandateEditorSheet),
      matching: find.text('Add mandate'),
    );

    // Blank merchant is rejected and nothing is written.
    await tester.tap(saveInSheet);
    await tester.pumpAndSettle();
    expect(
      find.text('Give the mandate a merchant or biller name'),
      findsOneWidget,
    );
    expect(await repo.allOnce(), isEmpty);

    await tester.enterText(
      fieldByLabel('Merchant or biller'),
      'Airtel Postpaid',
    );
    await tester.enterText(fieldByLabel('Amount (optional)'), '900');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Quarterly'));
    await tester.pump();
    await tester.tap(saveInSheet);
    await tester.pumpAndSettle();

    expect(find.byType(UpiMandateEditorSheet), findsNothing);
    expect(find.text('Mandate added'), findsOneWidget);

    final rows = await repo.allOnce();
    expect(rows, hasLength(1));
    final row = rows.single;
    expect(row.merchant, 'Airtel Postpaid');
    expect(row.amountMinor, 90000);
    expect(row.frequency, MandateFrequency.quarterly);
    expect(row.anchorDateKey, AppDate.dateKey(today));
    expect(row.note, isNull);
    expect(row.isActive, isTrue);
    expect(row.isFromStatement, isFalse);

    // Tracker refreshes from the Drift stream.
    expect(find.text('Airtel Postpaid'), findsOneWidget);
    expect(find.text('₹900 · Quarterly'), findsOneWidget);
    expect(find.text('Next debit ${AppDate.fmtDate(today)}'), findsOneWidget);
    expect(find.text('₹300'), findsOneWidget);
    expect(find.text('No mandates tracked yet'), findsNothing);

    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        'Active mandates: 1, Monthly equivalent: ₹300, '
        'Next debit: Airtel Postpaid · ${AppDate.fmtDate(today)}',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Airtel Postpaid, ₹900, Quarterly, '
        'Next debit ${AppDate.fmtDate(today)}',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Edit Airtel Postpaid'), findsOneWidget);
    expect(find.bySemanticsLabel('Pause Airtel Postpaid'), findsOneWidget);
    semantics.dispose();

    await unmount(tester);
  });

  testWidgets('suggestions review, track, dismiss and stay dismissed', (
    tester,
  ) async {
    await addImportedTx(
      merchant: 'Airtel',
      note: 'AUTOPAY Airtel Postpaid',
      amountMinor: 79900,
    );
    await addImportedTx(
      merchant: 'Zomato',
      note: 'NACH Zomato order',
      amountMinor: 29900,
      dateKey: AppDate.dateKey(today.subtract(const Duration(days: 1))),
    );
    // No explicit autopay marker -> never suggested.
    await addImportedTx(
      merchant: 'Swiggy',
      note: 'weekly lunch',
      amountMinor: 15000,
    );

    await pumpTracker(tester);

    expect(find.text('From your statements (2)'), findsOneWidget);
    expect(find.textContaining('Explicit autopay words'), findsOneWidget);
    expect(find.text('Airtel'), findsOneWidget);
    expect(find.text('Zomato'), findsOneWidget);
    expect(find.text('Swiggy'), findsNothing);
    expect(find.text('No mandates tracked yet'), findsNothing);

    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(
        'Airtel, ₹799, From statement, ${AppDate.fmtDate(today)}',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Track Airtel'), findsOneWidget);
    expect(find.bySemanticsLabel('Dismiss Airtel'), findsOneWidget);
    expect(find.bySemanticsLabel('Track Zomato'), findsOneWidget);
    expect(find.bySemanticsLabel('Dismiss Zomato'), findsOneWidget);

    // Track Airtel: the editor opens prefilled and marks it from statement.
    await tester.tap(find.bySemanticsLabel('Track Airtel'));
    await tester.pumpAndSettle();
    expect(find.byType(UpiMandateEditorSheet), findsOneWidget);
    expect(find.text('New mandate'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(fieldByLabel('Merchant or biller'))
          .controller!
          .text,
      'Airtel',
    );
    expect(
      tester
          .widget<TextField>(fieldByLabel('Amount (optional)'))
          .controller!
          .text,
      '799',
    );

    await tester.tap(
      find.descendant(
        of: find.byType(UpiMandateEditorSheet),
        matching: find.text('Add mandate'),
      ),
    );
    await tester.pumpAndSettle();

    final tracked = await repo.allOnce();
    expect(tracked, hasLength(1));
    expect(tracked.single.merchant, 'Airtel');
    expect(tracked.single.amountMinor, 79900);
    expect(tracked.single.frequency, MandateFrequency.monthly);
    expect(tracked.single.anchorDateKey, AppDate.dateKey(today));
    expect(tracked.single.isFromStatement, isTrue);

    // Suggestion disappears once tracked; the card carries the badge.
    expect(find.text('Mandate added'), findsOneWidget);
    expect(find.text('From your statements (1)'), findsOneWidget);
    expect(find.bySemanticsLabel('Track Airtel'), findsNothing);
    expect(find.text('From statement'), findsOneWidget);
    expect(find.text('₹799 · Monthly'), findsOneWidget);
    expect(find.text('₹799'), findsOneWidget);

    // Dismiss Zomato for good: hidden now and after a fresh mount.
    await tester.tap(find.bySemanticsLabel('Dismiss Zomato'));
    await tester.pumpAndSettle();
    expect(find.text('Suggestion dismissed'), findsOneWidget);
    expect(find.text('From your statements (1)'), findsNothing);
    expect(find.text('Zomato'), findsNothing);
    expect(
      prefs.getString('dismissed_mandate_suggestions_v1'),
      contains('zomato'),
    );
    semantics.dispose();

    await unmount(tester);
    await pumpTracker(tester);
    expect(find.textContaining('From your statements'), findsNothing);
    expect(find.text('Airtel'), findsOneWidget);
    expect(find.text('₹799 · Monthly'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('privacy mode masks mandate and suggestion amounts in TalkBack', (
    tester,
  ) async {
    await addMandate(merchant: 'Airtel', amountMinor: 79900);
    await addImportedTx(
      merchant: 'Zomato',
      note: 'AUTOPAY Zomato',
      amountMinor: 29900,
    );

    await pumpTracker(tester, privacy: true);

    expect(find.textContaining('₹799'), findsNothing);
    expect(find.textContaining('₹299'), findsNothing);
    expect(find.textContaining('₹••••'), findsNWidgets(3));

    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp(r'₹799|₹299')), findsNothing);
    expect(
      find.bySemanticsLabel(
        'Active mandates: 1, Monthly equivalent: ₹••••, '
        'Next debit: Airtel · ${AppDate.fmtDate(today)}',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Airtel, ₹••••, Monthly, Next debit ${AppDate.fmtDate(today)}',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Zomato, ₹••••, From statement, ${AppDate.fmtDate(today)}',
      ),
      findsOneWidget,
    );
    semantics.dispose();

    await unmount(tester);
  });

  testWidgets('pause, resume, edit and delete with confirmation', (
    tester,
  ) async {
    final airtelId = await addMandate(merchant: 'Airtel', amountMinor: 79900);
    await addMandate(
      merchant: 'Netflix',
      amountMinor: 19900,
      frequency: MandateFrequency.yearly,
      isActive: false,
    );

    await pumpTracker(tester);

    final semantics = tester.ensureSemantics();
    expect(find.text('Active mandates'), findsNWidgets(2));
    expect(find.text('Paused'), findsNWidgets(2));
    expect(
      find.bySemanticsLabel('Netflix, ₹199, Yearly, Paused'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Resume Netflix'), findsOneWidget);
    expect(find.bySemanticsLabel('Pause Airtel'), findsOneWidget);

    // Pause Airtel -> moves to paused, summary updates.
    await tester.tap(find.bySemanticsLabel('Pause Airtel'));
    await tester.pumpAndSettle();
    expect(find.text('Mandate paused'), findsOneWidget);
    expect((await repo.byId(airtelId))!.isActive, isFalse);
    expect(
      find.bySemanticsLabel('Airtel, ₹799, Monthly, Paused'),
      findsOneWidget,
    );
    expect(find.text('Nothing scheduled'), findsOneWidget);
    expect(find.text('Active mandates'), findsOneWidget); // summary only
    expect(find.bySemanticsLabel('Resume Airtel'), findsOneWidget);

    // Resume Airtel -> back in the active list.
    await tester.tap(find.bySemanticsLabel('Resume Airtel'));
    await tester.pumpAndSettle();
    expect(find.text('Mandate resumed'), findsOneWidget);
    expect((await repo.byId(airtelId))!.isActive, isTrue);
    expect(
      find.bySemanticsLabel(
        'Airtel, ₹799, Monthly, Next debit ${AppDate.fmtDate(today)}',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Pause Airtel'), findsOneWidget);

    // Edit Airtel.
    await tester.tap(find.bySemanticsLabel('Edit Airtel'));
    await tester.pumpAndSettle();
    expect(find.byType(UpiMandateEditorSheet), findsOneWidget);
    expect(find.text('Edit mandate'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(fieldByLabel('Merchant or biller'))
          .controller!
          .text,
      'Airtel',
    );
    await tester.enterText(fieldByLabel('Merchant or biller'), 'Airtel Fiber');
    await tester.enterText(fieldByLabel('Amount (optional)'), '999');
    await tester.enterText(fieldByLabel('Note (optional)'), 'Fiber plan');
    await tester.tap(
      find.descendant(
        of: find.byType(UpiMandateEditorSheet),
        matching: find.text('Save'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mandate updated'), findsOneWidget);
    final updated = (await repo.byId(airtelId))!;
    expect(updated.merchant, 'Airtel Fiber');
    expect(updated.amountMinor, 99900);
    expect(updated.note, 'Fiber plan');
    expect(find.text('Airtel Fiber'), findsOneWidget);
    expect(find.text('₹999 · Monthly'), findsOneWidget);
    expect(find.text('Fiber plan'), findsOneWidget);

    // Delete Netflix: cancel keeps it, confirm removes it.
    await tester.tap(find.bySemanticsLabel('Edit Netflix'));
    await tester.pumpAndSettle();
    final deleteInSheet = find.descendant(
      of: find.byType(UpiMandateEditorSheet),
      matching: find.text('Delete'),
    );
    await tester.tap(deleteInSheet);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('Delete mandate?'), findsOneWidget);
    expect(
      find.textContaining('Imported statements are not changed'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(await repo.allOnce(), hasLength(2));

    await tester.tap(deleteInSheet);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Delete'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mandate deleted'), findsOneWidget);
    expect(find.byType(UpiMandateEditorSheet), findsNothing);
    expect(await repo.allOnce(), hasLength(1));
    expect((await repo.allOnce()).single.merchant, 'Airtel Fiber');
    expect(find.text('Netflix'), findsNothing);
    expect(find.text('Airtel Fiber'), findsOneWidget);
    semantics.dispose();

    await unmount(tester);
  });

  testWidgets('shows loading and localized retry on stream error', (
    tester,
  ) async {
    final controller = StreamController<List<UpiMandate>>();
    await pumpTracker(tester, streamOverride: controller.stream, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    controller.add([]);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('No mandates tracked yet'), findsOneWidget);
    await controller.close();
    await unmount(tester);

    await pumpTracker(
      tester,
      streamOverride: Stream<List<UpiMandate>>.error(StateError('boom')),
    );
    expect(find.text('Could not load mandates.'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Retry'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Retry'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('Could not load mandates.'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('fits 360dp at 200% text without overflow', (tester) async {
    await addMandate(
      merchant: 'Airtel Postpaid Broadband Fiber',
      amountMinor: 123456789,
      frequency: MandateFrequency.halfYearly,
      isFromStatement: true,
      note: 'Family plan shared across four phones, renews every six months',
    );
    await addMandate(
      merchant: 'Paused Electricity Board Standing Instruction',
      amountMinor: 450000,
      frequency: MandateFrequency.quarterly,
      isActive: false,
    );
    await addImportedTx(
      merchant: 'Very Long Statement Merchant Name Pvt Ltd',
      note: 'AUTOPAY Very Long Statement Merchant Name Pvt Ltd',
      amountMinor: 999999,
    );

    await pumpTracker(tester, textScale: 2.0, size: const Size(360, 3000));

    expect(find.text('Airtel Postpaid Broadband Fiber'), findsOneWidget);
    expect(
      find.text('Very Long Statement Merchant Name Pvt Ltd'),
      findsOneWidget,
    );
    expect(find.text('₹12,34,567 · Half-yearly'), findsOneWidget);
    expect(find.textContaining('₹9,999'), findsWidgets);
    expect(tester.takeException(), isNull);

    // The editor sheet also survives 200% text at 360dp.
    await tester.tap(find.text('Add mandate'));
    await tester.pumpAndSettle();
    expect(find.byType(UpiMandateEditorSheet), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(UpiMandateEditorSheet), findsNothing);

    await unmount(tester);
  });

  testWidgets('Settings Automation tile opens the tracker', (tester) async {
    tester.view.physicalSize = const Size(420, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          theme: AppTheme.light(const Color(0xFF5B63F3)),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: child ?? const SizedBox.shrink(),
          ),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));

    await tester.scrollUntilVisible(
      find.text('UPI autopay'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // scrollUntilVisible animates the final ensureVisible step. Pump it by
    // time (Settings has an unrelated build-info spinner, so pumpAndSettle
    // would time out here).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('UPI autopay'), findsOneWidget);
    expect(
      find.text('Track autopay mandates from statements or manual add'),
      findsOneWidget,
    );

    await tester.tap(find.text('UPI autopay'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.byType(UpiMandateTrackerScreen), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(UpiMandateTrackerScreen),
        matching: find.text('UPI autopay'),
      ),
      findsOneWidget,
    );

    await tester.pageBack();
    // Settings also builds the About card's build-info spinner; pump the pop
    // transition by time instead of settling on that unrelated animation.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(UpiMandateTrackerScreen), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  });
}
