import 'dart:convert';

/// Supported languages for money tips. Unlike the rest of the app these are
/// independent from UI localization policy: every tip ships en + hi + or.
const List<String> kTipLangs = ['en', 'hi', 'or'];

/// Language setting values stored in prefs. `auto` follows the app language.
const String kTipLangAuto = 'auto';

/// Condition keys supported by the tip catalog. Keep in sync with
/// `docs/TIPS_GUIDE.md` and the quality gate in `test/tips_catalog_test.dart`.
const Set<String> kTipConditionKeys = {
  'emi_due',
  'budget_over_80',
  'no_entries_today',
  'first_week',
  'salary_day',
  'festival_season',
  'streak_milestone',
};

/// Action types that a tip can deep-link to.
const Set<String> kTipActionTypes = {
  'budget',
  'loans',
  'assets',
  'reports',
  'transactions',
  'reminder',
  'quick_add',
};

String resolveTipLang(String setting, String appLanguage) {
  if (kTipLangs.contains(setting)) return setting;
  if (kTipLangs.contains(appLanguage)) return appLanguage;
  return 'en';
}

class TipAction {
  final String type;
  final String labelEn;
  final String labelHi;
  final String labelOr;

  const TipAction({
    required this.type,
    required this.labelEn,
    required this.labelHi,
    required this.labelOr,
  });

  String labelFor(String lang) => switch (lang) {
        'hi' => labelHi,
        'or' => labelOr,
        _ => labelEn,
      };

  static TipAction? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    if (type is! String || !kTipActionTypes.contains(type)) return null;
    return TipAction(
      type: type,
      labelEn: (raw['label_en'] as String?) ?? '',
      labelHi: (raw['label_hi'] as String?) ?? '',
      labelOr: (raw['label_or'] as String?) ?? '',
    );
  }
}

class TipCategory {
  final String id;
  final String iconName;
  final String labelEn;
  final String labelHi;
  final String labelOr;

  const TipCategory({
    required this.id,
    required this.iconName,
    required this.labelEn,
    required this.labelHi,
    required this.labelOr,
  });

  String labelFor(String lang) => switch (lang) {
        'hi' => labelHi,
        'or' => labelOr,
        _ => labelEn,
      };
}

class Tip {
  final String id;
  final String category;
  final List<String> tags;
  final String textEn;
  final String textHi;
  final String textOr;
  final TipAction? action;
  final String? condition;

  /// ISO date until which a numeric/legal fact must be re-verified. Tips with
  /// this flag are excluded from the default rotation pool.
  final String? verifyBy;

  const Tip({
    required this.id,
    required this.category,
    required this.tags,
    required this.textEn,
    required this.textHi,
    required this.textOr,
    this.action,
    this.condition,
    this.verifyBy,
  });

  bool get isDefaultPool => verifyBy == null;
  bool get isContextual => condition != null;

  String textFor(String lang) => switch (lang) {
        'hi' => textHi,
        'or' => textOr,
        _ => textEn,
      };
}

class TipCatalog {
  final int version;
  final List<TipCategory> categories;
  final List<Tip> tips;
  final Map<String, TipCategory> categoryById;
  final Map<String, Tip> tipById;

  TipCatalog._({
    required this.version,
    required this.categories,
    required this.tips,
    required this.categoryById,
    required this.tipById,
  });

  factory TipCatalog.fromJson(Map<String, dynamic> json) {
    final rawCats = json['categories'];
    final cats = <TipCategory>[];
    if (rawCats is Map) {
      for (final entry in rawCats.entries) {
        final v = entry.value;
        if (v is! Map) continue;
        cats.add(
          TipCategory(
            id: entry.key.toString(),
            iconName: (v['icon'] as String?) ?? 'lightbulb',
            labelEn: (v['label_en'] as String?) ?? entry.key.toString(),
            labelHi: (v['label_hi'] as String?) ?? '',
            labelOr: (v['label_or'] as String?) ?? '',
          ),
        );
      }
    }
    final rawTips = json['tips'];
    final tips = <Tip>[];
    if (rawTips is List) {
      for (final raw in rawTips) {
        if (raw is! Map) continue;
        final tags = <String>[
          for (final t in (raw['tags'] as List? ?? const []))
            if (t is String) t,
        ];
        tips.add(
          Tip(
            id: (raw['id'] as String?) ?? '',
            category: (raw['category'] as String?) ?? '',
            tags: tags,
            textEn: (raw['text_en'] as String?) ?? '',
            textHi: (raw['text_hi'] as String?) ?? '',
            textOr: (raw['text_or'] as String?) ?? '',
            action: TipAction.fromJson(raw['action']),
            condition: raw['condition'] as String?,
            verifyBy: raw['verify_by'] as String?,
          ),
        );
      }
    }
    return TipCatalog._(
      version: (json['version'] as num?)?.toInt() ?? 1,
      categories: List.unmodifiable(cats),
      tips: List.unmodifiable(tips),
      categoryById: {for (final c in cats) c.id: c},
      tipById: {for (final t in tips) t.id: t},
    );
  }

  static TipCatalog parse(String jsonString) =>
      TipCatalog.fromJson(jsonDecode(jsonString) as Map<String, dynamic>);

  TipCategory? category(String id) => categoryById[id];
  Tip? tip(String id) => tipById[id];

  List<String> get categoryIds => [for (final c in categories) c.id];

  /// Tips eligible for regular rotation: default pool (no verify_by).
  List<Tip> get defaultPool => [for (final t in tips) if (t.isDefaultPool) t];
}
