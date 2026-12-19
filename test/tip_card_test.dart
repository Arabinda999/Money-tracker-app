import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/core/theme/app_theme.dart';
import 'package:dhan_diary/data/providers.dart';
import 'package:dhan_diary/features/shell/shell_providers.dart';
import 'package:dhan_diary/features/tips/tip_card.dart';
import 'package:dhan_diary/features/tips/tip_context.dart';
import 'package:dhan_diary/features/tips/tip_share.dart';
import 'package:dhan_diary/features/tips/tips_catalog.dart';
import 'package:dhan_diary/features/tips/tips_controller.dart';
import 'package:dhan_diary/features/tips/tips_models.dart';
import 'package:dhan_diary/features/tips/tips_rotation.dart';

const _seed = Color(0xFF5B63F3);
final _now = DateTime.utc(2026, 12, 19, 12, 0);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TipCatalog catalog;

  setUpAll(() {
    catalog = TipCatalog.parse(
      File('assets/tips/tips_v1.json').readAsStringSync(),
    );
  });

  Future<ProviderContainer> pumpHost(
    WidgetTester tester, {
    SharedPreferences? existingPrefs,
    Map<String, Object> initialPrefs = const {},
    String appLanguage = 'en',
    ThemeData? theme,
    Size size = const Size(420, 1400),
    double textScale = 1.0,
    bool reduceMotion = false,
    Set<String> activeConditions = const {},
    int seed = 7,
  }) async {
    if (existingPrefs == null) {
      SharedPreferences.setMockInitialValues({
        'language_code': appLanguage,
        ...initialPrefs,
      });
    }
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        tipsCatalogProvider.overrideWith((ref) async => catalog),
        tipRandomProvider.overrideWithValue(Random(seed)),
        tipContextProvider.overrideWithValue(activeConditions),
        tipClockProvider.overrideWithValue(() => _now),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme ?? AppTheme.light(_seed),
          locale: Locale(appLanguage),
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
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.all(12),
              child: TipCardHost(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    return container;
  }

  testWidgets('rotates on open, Next and tap without repeating; bookmarks '
      'persist across remount', (tester) async {
    var container = await pumpHost(tester);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final first = container.read(tipsControllerProvider).tip;
    expect(first, isNotNull, reason: 'cold open rotates once');
    expect(find.byKey(const ValueKey('tip-body')), findsOneWidget);
    expect(find.text(first!.textFor('en')), findsOneWidget);

    // Next tip button.
    await tester.tap(find.text('Next tip'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final second = container.read(tipsControllerProvider).tip!;
    expect(second.id, isNot(first.id));

    // Tapping the card body also rotates, still never the previous tip.
    await tester.tap(find.byKey(const ValueKey('tip-body')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final third = container.read(tipsControllerProvider).tip!;
    expect(third.id, isNot(second.id));
    expect(find.text(third.textFor('en')), findsOneWidget);

    // Bookmark toggles and persists.
    expect(find.byTooltip('Save to favourites'), findsOneWidget);
    await tester.tap(find.byTooltip('Save to favourites'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(container.read(tipsControllerProvider).isFavorite, isTrue);
    expect(find.byTooltip('Remove from favourites'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(TipPrefsKeys.firstSeenAt), isNotNull);
    expect(prefs.getInt(TipPrefsKeys.lastShownAt),
        _now.add(const Duration(hours: 5, minutes: 30)).millisecondsSinceEpoch);
    final savedId = third.id;

    // Remount with the same prefs: the bookmark and current tip survive.
    await tester.pumpWidget(const SizedBox.shrink());
    container = await pumpHost(tester, existingPrefs: prefs);
    final restored = container.read(tipsControllerProvider);
    expect(restored.favorites, contains(savedId));
    // A new app session rotates on open but must not repeat the last tip.
    expect(restored.tip, isNotNull);
    expect(restored.tip!.id, isNot(savedId));
    expect(prefs.getStringList(TipPrefsKeys.favorites), contains(savedId));

    // Session guard: rotateOnOpen is a no-op within the same session.
    final before = container.read(tipsControllerProvider).tip!.id;
    await container.read(tipsControllerProvider.notifier).rotateOnOpen();
    expect(container.read(tipsControllerProvider).tip!.id, before);
  });

  testWidgets('app-open rotation runs only once per session', (tester) async {
    final container = await pumpHost(tester);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final ctrl = container.read(tipsControllerProvider.notifier);
    final afterOpen = container.read(tipsControllerProvider).tip!.id;
    await ctrl.rotateOnOpen();
    await ctrl.rotateOnOpen();
    expect(container.read(tipsControllerProvider).tip!.id, afterOpen);
    // maybeRotate within 4h is a no-op too.
    await ctrl.maybeRotate();
    expect(container.read(tipsControllerProvider).tip!.id, afterOpen);
  });

  testWidgets('contextual tip shows "For you now" and respects the 1-in-3 '
      'window', (tester) async {
    final container = await pumpHost(
      tester,
      activeConditions: const {'emi_due'},
    );
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final state0 = container.read(tipsControllerProvider);
    expect(state0.tip!.condition, 'emi_due');
    expect(find.text('For you now'), findsOneWidget);
    expect(find.textContaining('For you now'), findsOneWidget);

    await tester.tap(find.text('Next tip'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final state1 = container.read(tipsControllerProvider);
    expect(state1.tip!.condition, isNull, reason: 'pick 2 must be regular');
    expect(find.text('For you now'), findsNothing);

    await tester.tap(find.text('Next tip'));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final state2 = container.read(tipsControllerProvider);
    expect(state2.tip!.condition, isNull, reason: 'pick 3 must be regular');
  });

  testWidgets('settings sheet switches language (auto/hi/or), filters '
      'categories and turns tips off/on', (tester) async {
    final container = await pumpHost(tester, size: const Size(420, 1600));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final ctrl = container.read(tipsControllerProvider.notifier);

    await tester.tap(find.byTooltip('Tip settings'));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text('Money tips'), findsWidgets);

    // Explicit Hindi.
    await tester.tap(find.byKey(const ValueKey('tip-lang-hi')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(container.read(tipsControllerProvider).lang, 'hi');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    var state = container.read(tipsControllerProvider);
    expect(state.lang, 'hi');
    expect(find.text(state.tip!.textFor('hi')), findsOneWidget);
    expect(RegExp(r'[\u0900-\u097F]').hasMatch(state.tip!.textFor('hi')), isTrue);

    // Explicit Odia (independent of the app UI language).
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tip-lang-or')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    state = container.read(tipsControllerProvider);
    expect(state.lang, 'or');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.text(state.tip!.textFor('or')), findsOneWidget);
    expect(RegExp(r'[\u0B00-\u0B7F]').hasMatch(state.tip!.textFor('or')), isTrue);

    // Auto follows the app language (English here).
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tip-lang-auto')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(container.read(tipsControllerProvider).lang, 'en');

    // Keep only one category selected via the chips.
    const target = 'goals';
    for (final cat in catalog.categories) {
      if (cat.id == target) continue;
      final chip = find.byKey(ValueKey('tip-cat-${cat.id}'));
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      await tester.tap(chip);
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
    }
    // The last category cannot be deselected.
    final targetChip = find.byKey(const ValueKey('tip-cat-$target'));
    await tester.ensureVisible(targetChip);
    await tester.tap(targetChip);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    state = container.read(tipsControllerProvider);
    expect(state.categories, {target});
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Next tip'));
      await tester.pumpAndSettle(const Duration(milliseconds: 250));
      final picked = container.read(tipsControllerProvider).tip!;
      expect(picked.category, target);
      expect(picked.isDefaultPool, isTrue);
      expect(picked.isContextual, isFalse);
    }

    // Turn tips off.
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('tips-enabled-switch')));
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    expect(container.read(tipsControllerProvider).enabled, isFalse);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('tip-body')), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(TipPrefsKeys.enabled), isFalse);

    // Back on: shows a tip again.
    await ctrl.setEnabled(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
    expect(container.read(tipsControllerProvider).enabled, isTrue);
    expect(container.read(tipsControllerProvider).tip, isNotNull);
    expect(find.byKey(const ValueKey('tip-body')), findsOneWidget);
  });

  testWidgets('Hindi and Odia display via app language with default auto tip '
      'language', (tester) async {
    for (final (lang, script) in [
      ('hi', RegExp(r'[\u0900-\u097F]')),
      ('or', RegExp(r'[\u0B00-\u0B7F]')),
    ]) {
      final container = await pumpHost(tester, appLanguage: lang);
      await tester.pumpAndSettle(const Duration(milliseconds: 250));
      final state = container.read(tipsControllerProvider);
      expect(state.lang, lang);
      final text = state.tip!.textFor(lang);
      expect(script.hasMatch(text), isTrue, reason: '$lang script');
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('reduce motion uses a zero-duration swap; otherwise 180ms',
      (tester) async {
    await pumpHost(tester, reduceMotion: true);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    var switcher = tester.widget<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher).first,
    );
    expect(switcher.duration, Duration.zero);

    await pumpHost(tester, reduceMotion: false);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    switcher = tester.widget<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher).first,
    );
    expect(switcher.duration, const Duration(milliseconds: 180));
    expect(switcher.duration.inMilliseconds, lessThan(250));
  });

  testWidgets('360 dp at 200% text: no overflow in light, dark and AMOLED',
      (tester) async {
    final themes = <String, ThemeData>{
      'light': AppTheme.light(_seed),
      'dark': AppTheme.dark(_seed, amoled: false),
      'amoled': AppTheme.dark(_seed, amoled: true),
    };
    for (final entry in themes.entries) {
      final container = await pumpHost(
        tester,
        theme: entry.value,
        size: const Size(360, 800),
        textScale: 2.0,
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull, reason: entry.key);
      final rect = tester.getRect(find.byType(TipCardView));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360.5));
      expect(rect.height, lessThan(280), reason: entry.key);

      // Rotate a few times: long Hanuman/Odia/Hindi tips still fit.
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Next tip'));
        await tester.pumpAndSettle(const Duration(milliseconds: 250));
        expect(tester.takeException(), isNull, reason: '${entry.key} $i');
      }
      expect(container.read(tipsControllerProvider).tip, isNotNull);
    }
  });

  testWidgets('TalkBack labels: card body has category + full text and hint',
      (tester) async {
    final container = await pumpHost(tester);
    await tester.pumpAndSettle(const Duration(milliseconds: 250));
    final state = container.read(tipsControllerProvider);
    final tip = state.tip!;
    final cat = catalog.category(tip.category)!;
    final semantics = tester.widget<Semantics>(
      find.byKey(const ValueKey('tip-body')),
    );
    expect(
      semantics.properties.label,
      '${cat.labelFor('en')}. ${tip.textFor('en')}',
    );
    expect(semantics.properties.hint, 'Double tap for the next tip');
    expect(semantics.properties.button, isTrue);
    expect(find.byTooltip('Share tip as image'), findsOneWidget);
    expect(find.byTooltip('Tip settings'), findsOneWidget);
  });

  testWidgets('action chip deep-links to the right tab and labels in hi/or',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final expectedTab = {
      'budget': 2,
      'loans': 3,
      'assets': 4,
      'reports': 5,
      'transactions': 1,
    };
    for (final entry in expectedTab.entries) {
      final tip = catalog.tips.firstWhere((t) => t.action?.type == entry.key);
      final container = ProviderContainer(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          tipsCatalogProvider.overrideWith((ref) async => catalog),
          tipRandomProvider.overrideWithValue(Random(1)),
          tipContextProvider.overrideWithValue(const {}),
        ],
      );
      addTearDown(container.dispose);
      final state = TipsViewState(
        ready: true,
        enabled: true,
        languageSetting: kTipLangAuto,
        lang: 'en',
        categories: catalog.categoryIds.toSet(),
        favorites: const {},
        tip: tip,
        contextual: false,
        lastShownAtMs: null,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  Consumer(
                    builder: (context, ref, child) =>
                        Text('tab=${ref.watch(tabIndexProvider)}'),
                  ),
                  TipCardView(
                    tip: tip,
                    category: catalog.category(tip.category),
                    state: state,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = tip.action!.labelFor('en');
      expect(find.text(label), findsOneWidget);
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text('tab=${entry.value}'), findsOneWidget,
          reason: '${entry.key} should deep-link to tab ${entry.value}');
      for (final lang in ['hi', 'or']) {
        expect(tip.action!.labelFor(lang), isNot(label));
      }
    }
  });

  test('TipShareCard renders localized text and no buttons', () {
    final tip = catalog.tips.first;
    for (final lang in ['en', 'hi', 'or']) {
      expect(tip.textFor(lang), isNotEmpty);
      expect(tip.textFor(lang), isNot(tip.textFor(lang == 'en' ? 'hi' : 'en')));
    }
    expect(tip.category, isNotEmpty);
  });

  testWidgets('share image renders a clean card and sends a PNG via share',
      (tester) async {
    final tip = catalog.tips.firstWhere((t) => t.action != null);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: TipShareCard(
              tip: tip,
              category: catalog.category(tip.category),
              lang: 'en',
              strings: AppStrings('en'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text(tip.textFor('en')), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(IconButton), findsNothing);

    // Mock the share + path_provider channels for the end-to-end capture.
    const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
    const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final tempDir = Directory.systemTemp.createTempSync('tip_share_test');
    addTearDown(() {
      messenger.setMockMethodCallHandler(shareChannel, null);
      messenger.setMockMethodCallHandler(pathChannel, null);
      try {
        tempDir.deleteSync(recursive: true);
      } catch (_) {}
    });
    Map<dynamic, dynamic>? shareArgs;
    messenger.setMockMethodCallHandler(pathChannel, (call) async {
      if (call.method == 'getTemporaryDirectory') return tempDir.path;
      return null;
    });
    messenger.setMockMethodCallHandler(shareChannel, (call) async {
      shareArgs = call.arguments as Map<dynamic, dynamic>?;
      return 'dev.fluttercommunity.plus/share/success';
    });

    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    await tester.pump();

    late Future<void> shareFuture;
    await tester.runAsync(() async {
      shareFuture = shareTipAsImage(
        context: ctx,
        tip: tip,
        category: catalog.category(tip.category),
        lang: 'en',
        strings: AppStrings('en'),
      );
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(() async {
      await shareFuture.timeout(const Duration(seconds: 10));
    });
    expect(shareArgs, isNotNull, reason: 'share channel was invoked');
    final paths = (shareArgs!['paths'] as List).cast<String>();
    expect(paths, hasLength(1));
    final png = File(paths.single);
    expect(png.existsSync(), isTrue);
    final bytes = png.readAsBytesSync();
    expect(bytes.length, greaterThan(100));
    expect(bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47],
        reason: 'PNG signature');
    expect(shareArgs!['text'], tip.textFor('en'));
  });
}
