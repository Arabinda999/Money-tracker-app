import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/features/tips/tips_models.dart';

const _expectedCategories = <String>[
  'saving_habits',
  'budgeting',
  'daily_spending',
  'debt_emis',
  'credit_cards',
  'emergency_fund',
  'investing_basics',
  'gold_fd',
  'upi_safety',
  'festival_seasonal',
  'family_money',
  'goals',
  'small_wins',
  'app_howto',
  'insurance_basics',
  'tax_basics',
  'odisha_india',
  'money_facts',
  'salary_income',
  'shopping_smart',
];

/// Quality gates for the bundled tip catalog (Item 1). Runs on the actual
/// asset JSON so a bad edit fails CI before release.
void main() {
  late Map<String, dynamic> raw;
  late TipCatalog catalog;

  setUpAll(() {
    final file = File('assets/tips/tips_v1.json');
    expect(file.existsSync(), isTrue,
        reason: 'assets/tips/tips_v1.json must be bundled');
    raw = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    catalog = TipCatalog.fromJson(raw);
    expect(catalog.version, 1);
  });

  test('ships 240+ default tips across 20 categories (12+ each)', () {
    expect(catalog.categories.map((c) => c.id).toList(),
        _expectedCategories);
    expect(catalog.defaultPool.length, greaterThanOrEqualTo(240));
    expect(catalog.tips.length, greaterThanOrEqualTo(252));
    for (final id in _expectedCategories) {
      final cat = catalog.category(id)!;
      expect(cat.iconName, isNotEmpty, reason: '$id icon');
      expect(cat.labelEn, isNotEmpty, reason: '$id label_en');
      expect(cat.labelHi, isNotEmpty, reason: '$id label_hi');
      expect(cat.labelOr, isNotEmpty, reason: '$id label_or');
      expect(cat.labelHi, isNot(cat.labelEn), reason: '$id hi label');
      expect(cat.labelOr, isNot(cat.labelEn), reason: '$id or label');
      final defaults = catalog.defaultPool.where((t) => t.category == id);
      expect(defaults.length, greaterThanOrEqualTo(12),
          reason: '$id needs 12+ default-pool tips');
    }
  });

  test('tip ids are unique and every category/condition is well formed', () {
    final ids = <String>{};
    for (final t in catalog.tips) {
      expect(t.id, isNotEmpty);
      expect(ids.add(t.id), isTrue, reason: 'duplicate id ${t.id}');
      expect(catalog.category(t.category), isNotNull,
          reason: '${t.id} unknown category ${t.category}');
      expect(t.tags, isNotEmpty, reason: '${t.id} tags');
      expect(t.tags.every((tag) => tag.trim().isNotEmpty), isTrue);
      if (t.condition != null) {
        expect(kTipConditionKeys, contains(t.condition),
            reason: '${t.id} unknown condition ${t.condition}');
        expect(t.isDefaultPool, isTrue,
            reason: '${t.id} contextual tip must stay in the default pool');
      }
    }
    final conditions = {
      for (final t in catalog.tips)
        if (t.condition != null) t.condition!,
    };
    expect(conditions, kTipConditionKeys,
        reason: 'every context rule needs at least one tip');
  });

  test('en/hi/or text is complete, distinct, one sentence and bounded', () {
    final banned = RegExp(
      r'guaranteed (return|profit|income)|risk[- ]free|get rich|double your money'
      r'|100% (safe|secure|guaranteed)|assured return|fixed high return',
      caseSensitive: false,
    );
    for (final t in catalog.tips) {
      for (final (label, text) in [
        ('en', t.textEn),
        ('hi', t.textHi),
        ('or', t.textOr),
      ]) {
        expect(text.trim(), text, reason: '${t.id} $label trimmed');
        expect(text, isNotEmpty, reason: '${t.id} $label empty');
        expect(text.length, lessThanOrEqualTo(label == 'en' ? 110 : 140),
            reason: '${t.id} $label too long (${text.length})');
        expect(RegExp(r'\s{2,}').hasMatch(text), isFalse,
            reason: '${t.id} $label double space');
        expect(RegExp(r'[.!?।]$').hasMatch(text.trim()), isTrue,
            reason: '${t.id} $label must end a sentence: $text');
        expect(banned.hasMatch(text), isFalse,
            reason: '${t.id} $label uses a banned phrase: $text');
      }
      expect(t.textHi, isNot(t.textEn), reason: '${t.id} hi untranslated');
      expect(t.textOr, isNot(t.textEn), reason: '${t.id} or untranslated');
      expect(t.textHi, isNot(t.textOr), reason: '${t.id} hi==or');
    }
  });

  test('actions are deep-linkable and labelled in all three languages', () {
    for (final t in catalog.tips) {
      final a = t.action;
      if (a == null) continue;
      expect(kTipActionTypes, contains(a.type), reason: '${t.id} action');
      expect(a.labelEn, isNotEmpty, reason: '${t.id} action en');
      expect(a.labelHi, isNotEmpty, reason: '${t.id} action hi');
      expect(a.labelOr, isNotEmpty, reason: '${t.id} action or');
      expect(a.labelEn.length, lessThanOrEqualTo(32));
      expect(a.labelHi, isNot(a.labelEn), reason: '${t.id} action hi');
      expect(a.labelOr, isNot(a.labelEn), reason: '${t.id} action or');
    }
    // Deep-link labels used in the catalog are covered by every action type
    // that actually appears.
    final used = {
      for (final t in catalog.tips)
        if (t.action != null) t.action!.type,
    };
    expect(used, containsAll(['budget', 'loans', 'reminder', 'quick_add']));
    expect(used.difference(kTipActionTypes), isEmpty);
  });

  test('numeric and legal facts carry verify_by and stay out of rotation',
      () {
    final digits = RegExp(r'[0-9०-९୦-୯]');
    final percent = RegExp(r'%|percent|₹');
    final legal = RegExp(
      r'\b(rbi|irdai|dicgc|sebi|section\s*80|80c|80d|1\.5\s*lakh|5\s*lakh)\b',
      caseSensitive: false,
    );
    var flagged = 0;
    for (final t in catalog.tips) {
      if (t.verifyBy == null) {
        for (final text in [t.textEn, t.textHi, t.textOr]) {
          expect(digits.hasMatch(text), isFalse,
              reason: '${t.id} numeric fact needs verify_by: $text');
          expect(percent.hasMatch(text), isFalse,
              reason: '${t.id} numeric/percent fact needs verify_by: $text');
          expect(legal.hasMatch(text), isFalse,
              reason: '${t.id} legal fact needs verify_by: $text');
        }
      } else {
        flagged += 1;
        expect(DateTime.tryParse(t.verifyBy!),
            isNotNull, reason: '${t.id} verify_by is not an ISO date');
        expect(t.verifyBy!.compareTo('2026-12-19'), greaterThan(0),
            reason: '${t.id} verify_by is already stale');
      }
    }
    expect(flagged, greaterThanOrEqualTo(8),
        reason: 'keep numeric/legal facts flagged for review');
  });

  test('no near-duplicate tips inside the default pool', () {
    const stop = {
      'a', 'an', 'the', 'to', 'of', 'in', 'on', 'for', 'your', 'you', 'it',
      'is', 'are', 'and', 'or', 'at', 'as', 'be', 'by', 'with', 'from', 'that',
      'this', 'not', 'do', 'does', 'so', 'if', 'when', 'can', 'will', 'each',
      'every', 'into', 'than', 'then', 'them', 'they', 'their', 'there', 'has',
      'have', 'was', 'were', 'but', 'just', 'one', 'more', 'most', 'only',
      'also', 'very',
    };
    Set<String> tokens(String s) => s
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty && !stop.contains(w))
        .toSet();
    final pool = catalog.defaultPool;
    final sets = [for (final t in pool) tokens(t.textEn)];
    for (var i = 0; i < pool.length; i++) {
      for (var j = i + 1; j < pool.length; j++) {
        final a = sets[i];
        final b = sets[j];
        final inter = a.where(b.contains).length;
        final union = a.length + b.length - inter;
        final jaccard = union == 0 ? 0.0 : inter / union;
        expect(jaccard, lessThan(0.55),
            reason:
                'near-duplicate: ${pool[i].id} (${pool[i].textEn}) vs '
                '${pool[j].id} (${pool[j].textEn}) = ${jaccard.toStringAsFixed(2)}');
      }
    }
  });

  test('translation review is documented honestly', () {
    final doc = File('docs/TIPS_TRANSLATION_REVIEW.md');
    expect(doc.existsSync(), isTrue);
    final body = doc.readAsStringSync();
    expect(body.toLowerCase(), contains('machine'));
    expect(body, contains('hi'));
    expect(body, contains('or'));
    final guide = File('docs/TIPS_GUIDE.md');
    expect(guide.existsSync(), isTrue);
    final guideBody = guide.readAsStringSync();
    expect(guideBody, contains('tips_v1.json'));
    expect(guideBody, contains('verify_by'));
    expect(guideBody.toLowerCase(), contains('shuffle bag'));
  });
}
