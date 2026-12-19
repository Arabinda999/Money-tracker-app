import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:dhan_diary/features/tips/tips_models.dart';
import 'package:dhan_diary/features/tips/tips_rotation.dart';

Tip _tip(
  String id, {
  String category = 'cat_a',
  String? condition,
  String? verifyBy,
}) =>
    Tip(
      id: id,
      category: category,
      tags: const ['t'],
      textEn: 'Tip $id.',
      textHi: 'सीख $id।',
      textOr: 'ଶିକ୍ଷା $id।',
      condition: condition,
      verifyBy: verifyBy,
    );

TipCatalog _catalog(List<Tip> tips, {List<String>? categories}) =>
    TipCatalog.fromJson({
      'version': 1,
      'categories': {
        for (final c in categories ?? const ['cat_a', 'cat_b'])
          c: {
            'icon': 'lightbulb',
            'label_en': 'Category $c',
            'label_hi': 'श्रेणी $c',
            'label_or': 'ବର୍ଗ $c',
          },
      },
      'tips': [
        for (final t in tips)
          {
            'id': t.id,
            'category': t.category,
            'tags': t.tags,
            'text_en': t.textEn,
            'text_hi': t.textHi,
            'text_or': t.textOr,
            if (t.condition != null) 'condition': t.condition,
            if (t.verifyBy != null) 'verify_by': t.verifyBy,
          },
      ],
    });

void main() {
  group('shuffle bag', () {
    test('draws every regular tip once before any repeat', () {
      final tips = [for (var i = 0; i < 80; i++) _tip('r$i')];
      final catalog = _catalog(tips);
      var state = const TipRotationState();
      final seen = <String>[];
      final rng = Random(7);
      for (var i = 0; i < 80; i++) {
        final pick = TipRotationEngine.next(
          catalog: catalog,
          state: state,
          enabledCategories: {'cat_a'},
          activeConditions: const {},
          nowMs: 1000 + i,
          random: rng,
        )!;
        expect(pick.contextual, isFalse);
        seen.add(pick.tip.id);
        state = pick.nextState;
      }
      expect(seen.toSet().length, 80, reason: 'no repeat in a full cycle');
      expect(seen.length, 80);
    });

    test('never repeats a tip in 60 consecutive picks and never consecutively',
        () {
      final tips = [for (var i = 0; i < 90; i++) _tip('r$i')];
      final catalog = _catalog(tips);
      var state = const TipRotationState();
      final history = <String>[];
      final rng = Random(42);
      for (var i = 0; i < 400; i++) {
        final pick = TipRotationEngine.next(
          catalog: catalog,
          state: state,
          enabledCategories: {'cat_a'},
          activeConditions: const {},
          nowMs: i,
          random: rng,
        )!;
        final id = pick.tip.id;
        expect(history.isEmpty || history.last != id, isTrue,
            reason: 'consecutive repeat at $i');
        expect(history.sublist(max(0, history.length - 60)), isNot(contains(id)),
            reason: 'repeat within 60 picks at $i');
        history.add(id);
        state = pick.nextState;
      }
    });

    test('small filtered pool cycles the whole pool before reusing a tip', () {
      final tips = [
        ...List.generate(5, (i) => _tip('a$i')),
        ...List.generate(5, (i) => _tip('b$i', category: 'cat_b')),
      ];
      final catalog = _catalog(tips);
      var state = const TipRotationState();
      final rng = Random(3);
      String draw() {
        final p = TipRotationEngine.next(
          catalog: catalog,
          state: state,
          enabledCategories: {'cat_a'},
          activeConditions: const {},
          nowMs: 1,
          random: rng,
        )!;
        state = p.nextState;
        return p.tip.id;
      }

      final first = [for (var i = 0; i < 5; i++) draw()];
      expect(first.toSet(), {'a0', 'a1', 'a2', 'a3', 'a4'});
      final rest = [for (var i = 0; i < 9; i++) draw()];
      for (var i = 0; i < rest.length; i++) {
        final prev = i == 0 ? first.last : rest[i - 1];
        expect(rest[i], isNot(prev), reason: 'no consecutive repeat');
        expect(rest[i], startsWith('a'));
      }
    });

    test('prefs round-trip continues the bag across restarts', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final catalog = _catalog([for (var i = 0; i < 10; i++) _tip('r$i')]);
      final rng = Random(11);
      var state = const TipRotationState(firstSeenAtMs: 123);
      final firstRun = <String>[];
      for (var i = 0; i < 4; i++) {
        final pick = TipRotationEngine.next(
          catalog: catalog,
          state: state,
          enabledCategories: {'cat_a'},
          activeConditions: const {},
          nowMs: 100 + i,
          random: rng,
        )!;
        firstRun.add(pick.tip.id);
        state = pick.nextState;
        await TipRotationPrefs(prefs).write(state);
      }
      // Simulate restart: a brand new reader + engine state from prefs.
      final restored = TipRotationPrefs(prefs).read();
      expect(restored.bag, state.bag);
      expect(restored.history, state.history);
      expect(restored.currentId, firstRun.last);
      expect(restored.firstSeenAtMs, 123);
      expect(restored.lastShownAtMs, 103);
      final next = TipRotationEngine.next(
        catalog: catalog,
        state: restored,
        enabledCategories: {'cat_a'},
        activeConditions: const {},
        nowMs: 104,
        random: rng,
      )!;
      expect(next.tip.id, isNot(firstRun.last));
      expect(firstRun, isNot(contains(next.tip.id)),
          reason: 'restart must not re-show a tip from this cycle');
    });

    test('never draws verify_by tips or disabled categories, returns null '
        'when nothing is eligible', () {
      final catalog = _catalog([
        _tip('ok'),
        _tip('flagged', verifyBy: '2027-03-31'),
        _tip('other', category: 'cat_b'),
      ]);
      final pick = TipRotationEngine.next(
        catalog: catalog,
        state: const TipRotationState(),
        enabledCategories: {'cat_a'},
        activeConditions: const {},
        nowMs: 1,
        random: Random(1),
      )!;
      expect(pick.tip.id, 'ok');

      // Only fresh eligible regular tip is the current one: no pick, so the
      // same tip is never shown consecutively.
      final second = TipRotationEngine.next(
        catalog: catalog,
        state: pick.nextState,
        enabledCategories: {'cat_a'},
        activeConditions: const {},
        nowMs: 2,
        random: Random(1),
      );
      expect(second, isNull);

      final none = TipRotationEngine.next(
        catalog: _catalog([_tip('flagged', verifyBy: '2027-03-31')]),
        state: const TipRotationState(),
        enabledCategories: {'cat_a'},
        activeConditions: const {},
        nowMs: 1,
        random: Random(1),
      );
      expect(none, isNull);
    });
  });

  group('contextual layer', () {
    TipCatalog ctxCatalog() => _catalog([
          _tip('r1'),
          _tip('r2'),
          _tip('r3'),
          _tip('r4'),
          _tip('c_emi', condition: 'emi_due'),
          _tip('c_emi2', condition: 'emi_due'),
          for (var i = 0; i < 24; i++) _tip('c_emix$i', condition: 'emi_due'),
          _tip('c_budget', condition: 'budget_over_80'),
          _tip('c_salary', condition: 'salary_day'),
          _tip('c_first', condition: 'first_week'),
          _tip('c_fest', condition: 'festival_season'),
          _tip('c_none', condition: 'no_entries_today'),
          _tip('c_streak', condition: 'streak_milestone'),
          _tip('flagged_ctx', condition: 'emi_due', verifyBy: '2027-03-31'),
        ]);

    test('picks at most one contextual tip in every 3 picks', () {
      final catalog = ctxCatalog();
      var state = const TipRotationState();
      final rng = Random(5);
      final flags = <bool>[];
      for (var i = 0; i < 120; i++) {
        final pick = TipRotationEngine.next(
          catalog: catalog,
          state: state,
          enabledCategories: {'cat_a'},
          activeConditions: const {'emi_due', 'salary_day'},
          nowMs: i,
          random: rng,
        )!;
        flags.add(pick.contextual);
        if (pick.contextual) {
          expect(pick.condition, isNotNull);
          expect(pick.tip.id, isNot('flagged_ctx'));
          expect(pick.tip.condition, isNotNull);
        } else {
          expect(pick.tip.condition, isNull);
        }
        state = pick.nextState;
      }
      expect(flags.where((f) => f).length, greaterThan(10),
          reason: 'contextual tips should appear regularly');
      for (var i = 0; i + 3 <= flags.length; i++) {
        final inWindow = flags.sublist(i, i + 3).where((f) => f).length;
        expect(inWindow, lessThanOrEqualTo(1),
            reason: 'window at $i had $inWindow contextual picks');
      }
    });

    test('precedence: emi_due wins when several rules are active', () {
      final pick = TipRotationEngine.next(
        catalog: ctxCatalog(),
        state: const TipRotationState(),
        enabledCategories: {'cat_a'},
        activeConditions: const {
          'emi_due',
          'budget_over_80',
          'salary_day',
          'streak_milestone',
        },
        nowMs: 1,
        random: Random(1),
      )!;
      expect(pick.contextual, isTrue);
      expect(pick.condition, 'emi_due');
      expect(pick.tip.id, startsWith('c_emi'));
    });

    test('no contextual pick when the condition is inactive or category off',
        () {
      var state = const TipRotationState();
      final rng = Random(9);
      for (var i = 0; i < 30; i++) {
        final pick = TipRotationEngine.next(
          catalog: ctxCatalog(),
          state: state,
          enabledCategories: {'cat_a'},
          activeConditions: const {},
          nowMs: i,
          random: rng,
        )!;
        expect(pick.contextual, isFalse);
        expect(pick.tip.condition, isNull);
        state = pick.nextState;
      }
      final pick = TipRotationEngine.next(
        catalog: ctxCatalog(),
        state: const TipRotationState(),
        enabledCategories: {'cat_b'},
        activeConditions: const {'emi_due'},
        nowMs: 1,
        random: rng,
      );
      expect(pick == null || !pick.contextual, isTrue);
    });

    test('a contextual pick does not consume the regular shuffle bag', () {
      final catalog = ctxCatalog();
      final regularIds = [
        for (final t in catalog.defaultPool)
          if (!t.isContextual) t.id,
      ];
      final first = TipRotationEngine.next(
        catalog: catalog,
        state: const TipRotationState(),
        enabledCategories: {'cat_a'},
        activeConditions: const {'emi_due'},
        nowMs: 1,
        random: Random(2),
      )!;
      expect(first.contextual, isTrue);
      // Fresh bag is refilled lazily on the following regular pick: all
      // regular ids must still be available.
      final second = TipRotationEngine.next(
        catalog: catalog,
        state: first.nextState,
        enabledCategories: {'cat_a'},
        activeConditions: const {},
        nowMs: 2,
        random: Random(2),
      )!;
      expect(second.contextual, isFalse);
      final seen = <String>[second.tip.id];
      var state = second.nextState;
      for (var i = 0; i < regularIds.length - 1; i++) {
        final p = TipRotationEngine.next(
          catalog: catalog,
          state: state,
          enabledCategories: {'cat_a'},
          activeConditions: const {},
          nowMs: 3 + i,
          random: Random(3 + i),
        )!;
        seen.add(p.tip.id);
        state = p.nextState;
      }
      expect(seen.toSet(), regularIds.toSet(),
          reason: 'regular cycle contains every non-contextual tip');
    });

    test('history and flags are capped when read from corrupted prefs',
        () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      SharedPreferences.setMockInitialValues({
        TipPrefsKeys.history: [for (var i = 0; i < 100; i++) 'h$i'],
        TipPrefsKeys.contextFlags: ['1', '1', '1', '0'],
      });
      final prefs = await SharedPreferences.getInstance();
      final state = TipRotationPrefs(prefs).read();
      expect(state.history.length, kTipHistoryLimit);
      expect(state.history.first, 'h40');
      expect(state.contextFlags, [true, false]);
      expect(state.contextAllowed, isFalse);
    });
  });
}
