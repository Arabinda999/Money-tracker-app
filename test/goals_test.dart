import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/features/goals/goals_screen.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Item 3: goals list, templates, 3-step wizard, contributions.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    db = createTestDb();
  });

  tearDown(() => db.close());

  Future<void> pump(WidgetTester tester) async {
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
      ],
      child: const MaterialApp(
        home: Scaffold(body: GoalsScreen(embedded: true)),
      ),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  testWidgets('empty state offers templates', (tester) async {
    await pump(tester);
    expect(find.text('Set your first goal'), findsOneWidget);
    expect(find.text('Emergency fund'), findsOneWidget);
    expect(find.text('Create a custom goal'), findsOneWidget);
    await unmount(tester);
  });

  testWidgets('template prefills and creates a goal', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Emergency fund'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('New goal'), findsOneWidget);
    // Template name and target are pre-filled.
    expect(find.text('Emergency fund'), findsWidgets);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.textContaining('Required / month'), findsWidgets);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('Review'), findsOneWidget);

    await tester.tap(find.text('Create goal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(find.text('1 active goals'), findsOneWidget);
    expect(find.text('Emergency fund'), findsOneWidget);
    expect(find.text('On track'), findsWidgets);

    final rows = await db.select(db.goals).get();
    expect(rows, hasLength(1));
    expect(rows.single.targetMinor, 30000000);
    await unmount(tester);
  });

  testWidgets('wizard Back/Next stay pinned while step content scrolls',
      (tester) async {
    // Short viewport: step one overflows, so the action bar must be pinned
    // instead of scrolling away with the form fields.
    tester.view.physicalSize = const Size(400, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pump(tester);

    await tester.tap(find.text('Emergency fund'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('New goal'), findsOneWidget);

    await tester.drag(find.byType(ListView).last, const Offset(0, -260));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));

    // The primary action is still on screen and tappable after scrolling.
    final next = find.text('Next');
    expect(next, findsOneWidget);
    expect(next.hitTestable(), findsOneWidget);
    expect(tester.getRect(next).bottom, lessThanOrEqualTo(520));

    await tester.tap(next);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.textContaining('Required / month'), findsWidgets);

    // Step two's Back button is also pinned.
    final back = find.text('Back');
    expect(back, findsOneWidget);
    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(find.text('New goal'), findsOneWidget);

    await unmount(tester);
  });

  testWidgets('round-up card finds spare change and prefills a goal',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await seedBasic(db);
    final now = DateTime.now();
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 12500, // ₹125 -> ₹130 at ₹10 step
      accountId: 1,
      categoryId: 1,
      at: now,
    );
    await addTx(
      db,
      kind: TxKind.expense,
      amountMinor: 3400, // ₹34 -> ₹40 at ₹10 step
      accountId: 1,
      categoryId: 1,
      at: now,
    );

    await pump(tester);

    expect(find.text('Round-up savings'), findsOneWidget);
    expect(find.text('₹10'), findsOneWidget);
    expect(find.text('₹20'), findsOneWidget);
    expect(find.text('₹50'), findsOneWidget);
    expect(find.text('₹11'), findsOneWidget);
    expect(find.text('from 2 expenses rounded up'), findsOneWidget);

    await tester.tap(find.text('₹20'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.text('₹21'), findsOneWidget);

    await tester.tap(find.text('Make it a goal'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('New goal'), findsOneWidget);

    final stepOne = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(stepOne[0].controller!.text, 'Round-up savings');
    expect(stepOne[1].controller!.text, '252'); // ₹21 × 12 months

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    final stepTwo = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(stepTwo[2].controller!.text, '21');

    await unmount(tester);
  });

  testWidgets('add money updates saved and celebrates a milestone',
      (tester) async {
    // ₹40,000 target, ₹10,000 saved = 25%.
    await db.into(db.goals).insert(
          GoalsCompanion.insert(
            name: 'New phone',
            targetMinor: 4000000,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    await pump(tester);

    await tester.tap(find.text('New phone'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    await tester.tap(find.text('Add money'));
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    await tester.enterText(find.byType(TextField).first, '10000');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle(const Duration(milliseconds: 400));

    expect(find.textContaining('25% of New phone reached'), findsOneWidget);
    final saved = await refSaved(db, 1);
    expect(saved, 1000000);

    await unmount(tester);
  });
}

Future<int> refSaved(AppDatabase db, int goalId) async {
  final rows = await db.select(db.goalContributions).get();
  return rows
      .where((r) => r.goalId == goalId)
      .fold<int>(0, (s, r) => s + r.amountMinor);
}
