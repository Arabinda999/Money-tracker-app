import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/data/db/app_database.dart';
import 'package:dhan_diary/data/db/db.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/features/onboarding/onboarding_screen.dart';
import 'package:dhan_diary/features/settings/language_controller.dart';
import 'package:dhan_diary/features/settings/theme_controller.dart';

import 'db_helper.dart';

/// Mirrors the app's MaterialApp locale wiring so picking a language on step 1
/// re-renders the wizard in that language, exactly as in `lib/app.dart`.
class _OnboardingHarness extends ConsumerWidget {
  const _OnboardingHarness({this.textScale = 1.0, this.reduceMotion = false});
  final double textScale;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(languageControllerProvider);
    return MaterialApp(
      locale: Locale(language),
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const [
        AppStrings.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child ?? const SizedBox.shrink(),
      ),
      home: const OnboardingScreen(),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    db = createTestDb();
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> pumpOnboarding(
    WidgetTester tester, {
    double textScale = 1.0,
    bool reduceMotion = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          prefsProvider.overrideWithValue(prefs),
        ],
        child: _OnboardingHarness(
          textScale: textScale,
          reduceMotion: reduceMotion,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final finder = find.text(text);
    expect(finder, findsWidgets, reason: 'expected visible text "$text"');
    await tester.tap(finder.first);
    await tester.pumpAndSettle();
  }

  Future<void> flushAndUnmount(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
  }

  Future<List<Budget>> activeOveralls() => (db.select(
    db.budgets,
  )..where((b) => b.isActive.equals(true) & b.categoryId.isNull())).get();

  testWidgets('full guided flow saves language-safe profile, budget and demo', (
    tester,
  ) async {
    await pumpOnboarding(tester);

    // Step 1: name + language (default English).
    await tester.enterText(find.byType(TextField), 'Asha');
    await tapText(tester, 'Continue');

    // Step 2: income + income day chip.
    expect(find.text('Your money rhythm 📅'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '50,000');
    await tester.tap(find.widgetWithText(ChoiceChip, '5'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Continue');

    // Step 3: first budget + optional sample data.
    expect(find.text('One small plan 💰'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '30,000');
    await tester.tap(find.text('Add sample data'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Continue');

    // Step 4: look & feel -> finish.
    expect(find.text('Make it yours 🎨'), findsOneWidget);
    await tapText(tester, 'Start tracking');

    final profile = await (db.select(db.profiles)..limit(1)).getSingleOrNull();
    expect(profile, isNotNull);
    expect(profile!.name, 'Asha');
    expect(profile.monthlyIncomeMinor, 5000000);
    expect(profile.incomeDay, 5);
    expect(profile.currency, 'INR');
    expect(prefs.getBool('onboarded'), isTrue);

    // Default accounts/categories seeded.
    expect(await db.select(db.accounts).get(), isNotEmpty);
    expect(await db.select(db.categories).get(), isNotEmpty);

    // Exactly one active overall budget: the real one. Demo data must not add
    // a second (demo) overall budget on top of the user's first budget.
    final overalls = await activeOveralls();
    expect(overalls, hasLength(1));
    expect(overalls.single.amountMinor, 3000000);
    expect(overalls.single.isDemo, isFalse);

    // Sample data was opted in and is marked as demo.
    final demoPref = await (db.select(
      db.prefs,
    )..where((p) => p.key.equals('demo'))).getSingleOrNull();
    expect(demoPref?.value, '1');
    final demoTx = await (db.select(
      db.transactions,
    )..where((t) => t.isDemo.equals(true))).get();
    expect(demoTx, isNotEmpty);

    await flushAndUnmount(tester);
  });

  testWidgets('optional fields can be skipped; demo is off by default', (
    tester,
  ) async {
    await pumpOnboarding(tester);

    await tester.enterText(find.byType(TextField), 'Kabir');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Continue'); // no income
    await tapText(tester, 'Continue'); // no budget, demo untouched
    await tapText(tester, 'Start tracking');

    final profile = await (db.select(db.profiles)..limit(1)).getSingleOrNull();
    expect(profile!.name, 'Kabir');
    expect(profile.monthlyIncomeMinor, 0);
    expect(profile.incomeDay, 1);
    expect(prefs.getBool('onboarded'), isTrue);

    expect(await db.select(db.budgets).get(), isEmpty);
    expect(await db.select(db.transactions).get(), isEmpty);
    final demoPref = await (db.select(
      db.prefs,
    )..where((p) => p.key.equals('demo'))).getSingleOrNull();
    expect(demoPref?.value ?? '0', isNot('1'));

    await flushAndUnmount(tester);
  });

  testWidgets('name is required before leaving step 1', (tester) async {
    await pumpOnboarding(tester);

    await tapText(tester, 'Continue');
    expect(find.text('Please tell us your name'), findsOneWidget);
    expect(find.text('Namaste 👋'), findsOneWidget);
    expect(await db.select(db.profiles).get(), isEmpty);

    await flushAndUnmount(tester);
  });

  testWidgets('invalid budget shows an inline error and does not advance', (
    tester,
  ) async {
    await pumpOnboarding(tester);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Continue');
    expect(find.text('One small plan 💰'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'abc');
    await tapText(tester, 'Continue');
    expect(find.text('Enter a valid budget amount'), findsOneWidget);
    expect(find.text('One small plan 💰'), findsOneWidget);

    // Clearing the field clears the error and lets the user continue.
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.text('Enter a valid budget amount'), findsNothing);
    await tapText(tester, 'Continue');
    expect(find.text('Make it yours 🎨'), findsOneWidget);

    await tapText(tester, 'Start tracking');
    expect(await activeOveralls(), isEmpty);
    expect((await (db.select(db.profiles)..limit(1)).getSingle()).name, 'Asha');

    await flushAndUnmount(tester);
  });

  testWidgets('language picked on step 1 applies immediately and persists', (
    tester,
  ) async {
    await pumpOnboarding(tester);

    await tester.tap(find.widgetWithText(ChoiceChip, 'हिन्दी'));
    await tester.pumpAndSettle();

    expect(prefs.getString('language_code'), 'hi');
    expect(find.text(AppStrings('hi').onbYourName), findsWidgets);
    expect(find.text(AppStrings('hi').onbContinue), findsOneWidget);
    expect(find.text('Continue'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'ଓଡ଼ିଆ'));
    await tester.pumpAndSettle();
    expect(prefs.getString('language_code'), 'or');
    expect(find.text(AppStrings('or').onbYourName), findsWidgets);

    // Switch back to English and finish so the profile is stored normally.
    await tester.tap(find.widgetWithText(ChoiceChip, 'English'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Asha');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Start tracking');
    expect(prefs.getBool('onboarded'), isTrue);
    expect(prefs.getString('language_code'), 'en');

    await flushAndUnmount(tester);
  });

  testWidgets('invalid income shows an inline error and does not advance', (
    tester,
  ) async {
    await pumpOnboarding(tester);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tapText(tester, 'Continue');
    expect(find.text('Your money rhythm 📅'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '-500');
    await tapText(tester, 'Continue');
    expect(find.text('Enter a valid income amount'), findsOneWidget);
    expect(find.text('Your money rhythm 📅'), findsOneWidget);

    // Typing clears the inline error; a valid amount is accepted.
    await tester.enterText(find.byType(TextField), '20,000');
    await tester.pump();
    expect(find.text('Enter a valid income amount'), findsNothing);
    await tapText(tester, 'Continue');
    expect(find.text('One small plan 💰'), findsOneWidget);
    await tapText(tester, 'Continue');
    await tapText(tester, 'Start tracking');
    final profile = await (db.select(db.profiles)..limit(1)).getSingleOrNull();
    expect(profile!.monthlyIncomeMinor, 2000000);

    await flushAndUnmount(tester);
  });

  testWidgets('finishing is idempotent if a profile row already exists', (
    tester,
  ) async {
    // Simulates a retry after a partial failure: the profile was already
    // written, so finishing must update it instead of inserting a duplicate.
    await db
        .into(db.profiles)
        .insert(
          ProfilesCompanion.insert(
            name: 'Old name',
            monthlyIncomeMinor: const Value(0),
            incomeDay: const Value(1),
            currency: 'INR',
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    await pumpOnboarding(tester);
    await tester.enterText(find.byType(TextField), 'Asha');
    await tapText(tester, 'Continue');
    await tester.enterText(find.byType(TextField), '40,000');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Continue');
    await tapText(tester, 'Start tracking');

    final profiles = await db.select(db.profiles).get();
    expect(profiles, hasLength(1));
    expect(profiles.single.name, 'Asha');
    expect(profiles.single.monthlyIncomeMinor, 4000000);
    expect(prefs.getBool('onboarded'), isTrue);

    await flushAndUnmount(tester);
  });

  testWidgets(
    '360dp wide at 200% text: all four steps lay out without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pumpOnboarding(tester, textScale: 2.0, reduceMotion: true);
      expect(tester.takeException(), isNull);

      // Step indicator exposes a single semantic step label.
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              w.properties.label == AppStrings('en').onbStepOf(1, 4),
        ),
        findsOneWidget,
      );

      Future<void> scrollStepToListEnd() async {
        final list = find.byType(ListView).first;
        await tester.drag(list, const Offset(0, -900));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView).first, const Offset(0, -900));
        await tester.pumpAndSettle();
      }

      // Step 1: scroll to the name field (below the fold at 200% text), fill
      // it, then scroll the step to its end so every child lays out.
      await tester.dragUntilVisible(
        find.byType(TextField),
        find.byType(ListView).first,
        const Offset(0, -150),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Asha');
      await scrollStepToListEnd();
      await tapText(tester, 'Continue');

      // Step 2
      expect(find.text('Your money rhythm 📅'), findsOneWidget);
      await scrollStepToListEnd();
      await tapText(tester, 'Continue');

      // Step 3
      expect(find.text('One small plan 💰'), findsOneWidget);
      await scrollStepToListEnd();
      await tapText(tester, 'Continue');

      // Step 4 opens at the top (not inheriting another step's scroll).
      expect(find.text('Make it yours 🎨'), findsOneWidget);
      final semantics = tester.ensureSemantics();
      await tester.dragUntilVisible(
        find.byType(Wrap),
        find.byType(ListView).first,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Accent colour 1'), findsOneWidget);
      semantics.dispose();
      await scrollStepToListEnd();
      await tapText(tester, 'Start tracking');
      expect(prefs.getBool('onboarded'), isTrue);

      await flushAndUnmount(tester);
    },
  );

  test('all onboarding strings exist in en/hi/or without fallback keys', () {
    final en = AppStrings('en');
    final hi = AppStrings('hi');
    final or = AppStrings('or');

    String sample(AppStrings s) => [
      s.onbStepOf(2, 4),
      s.onbLanguage,
      s.onbNamaste,
      s.onbWelcome,
      s.onbYourName,
      s.onbNameHint,
      s.onbNameRequired,
      s.onbCurrency,
      s.onbCurrencyInr,
      s.onbContinue,
      s.onbBack,
      s.onbStartTracking,
      s.onbRhythmTitle,
      s.onbRhythmSubtitle,
      s.onbMonthlyIncomeOptional,
      s.onbIncomeHint,
      s.onbIncomeInvalid,
      s.onbMonthStartsOn,
      s.onbDay,
      s.onbDayValue(5),
      s.onbFirstDay,
      s.onbPlanTitle,
      s.onbPlanSubtitle,
      s.onbFirstBudgetLabel,
      s.onbBudgetHint,
      s.onbBudgetInvalid,
      s.onbDemoTitle,
      s.onbDemoSubtitle,
      s.onbStyleTitle,
      s.onbStyleSubtitle,
      s.onbTheme,
      s.onbThemeSystem,
      s.onbThemeLight,
      s.onbThemeDark,
      s.onbAmoledTitle,
      s.onbAmoledSubtitle,
      s.onbPrivacyTitle,
      s.onbPrivacySubtitle,
      s.onbAccentLabel(1),
      s.onbFinishFailed,
    ].join('|');

    for (final s in [en, hi, or]) {
      final text = sample(s);
      expect(text, isNot(contains('onb')));
      expect(text, isNot(contains('{')));
      expect(text, isNot(contains('}')));
    }
    expect(hi.onbYourName, isNot(en.onbYourName));
    expect(or.onbYourName, isNot(en.onbYourName));
    expect(hi.onbPlanTitle, isNot(en.onbPlanTitle));
    expect(or.onbPlanTitle, isNot(en.onbPlanTitle));
    expect(hi.onbStartTracking, isNot(en.onbStartTracking));
    expect(or.onbStartTracking, isNot(en.onbStartTracking));
  });
}
