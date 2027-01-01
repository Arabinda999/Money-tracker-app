import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Real en/hi/or parity gate for the hand-written `AppStrings` tables.
///
/// Companion to `scripts/check_parity.dart` (same rules, runnable from
/// `flutter test` so a broken translation fails both CI paths). It parses the
/// three maps in `lib/core/i18n/app_strings.dart` and enforces:
///   * identical key sets across en, hi and or;
///   * no empty translations;
///   * identical `{placeholder}` sets per key;
///   * valid ICU plural structure, matching English's plural use.
void main() {
  late Map<String, Map<String, String>> tables;

  setUpAll(() {
    final src = File('lib/core/i18n/app_strings.dart').readAsStringSync();
    final reader = _Reader(src);
    tables = {
      for (final entry in const {
        'en': '_english',
        'hi': '_hindi',
        'or': '_odia',
      }.entries)
        entry.key: reader.readMap(entry.value),
    };
  });

  test('en, hi and or define exactly the same keys', () {
    final en = tables['en']!;
    for (final lang in const ['hi', 'or']) {
      final table = tables[lang]!;
      final missing = en.keys.where((k) => !table.containsKey(k)).toList();
      final extra = table.keys.where((k) => !en.containsKey(k)).toList();
      expect(missing, isEmpty, reason: '[$lang] missing keys vs en');
      expect(extra, isEmpty, reason: '[$lang] extra keys not in en');
    }
  });

  test('no translation is empty or whitespace', () {
    for (final entry in tables.entries) {
      final empty = entry.value.entries
          .where((e) => e.value.trim().isEmpty)
          .map((e) => e.key)
          .toList();
      expect(empty, isEmpty, reason: '[${entry.key}] empty values');
    }
  });

  test('placeholders match across languages', () {
    final en = tables['en']!;
    for (final key in en.keys) {
      final enPh = _placeholders(en[key]!);
      for (final lang in const ['hi', 'or']) {
        final value = tables[lang]![key]!;
        final ph = _placeholders(value);
        expect(
          ph,
          equals(enPh),
          reason: '[$lang] "$key" placeholders differ: $ph vs $enPh',
        );
      }
    }
  });

  test('ICU plurals are well-formed and consistent across languages', () {
    for (final entry in tables.entries) {
      for (final e in entry.value.entries) {
        final value = e.value;
        if (!_isPlural(value)) continue;
        expect(
          value.contains('one{') && value.contains('other{'),
          isTrue,
          reason: '[${entry.key}] "${e.key}" plural lacks one{}/other{}',
        );
      }
    }
    final en = tables['en']!;
    for (final key in en.keys) {
      final enPlural = _isPlural(en[key]!);
      for (final lang in const ['hi', 'or']) {
        expect(
          _isPlural(tables[lang]![key]!),
          equals(enPlural),
          reason: '[$lang] "$key" must use an ICU plural iff en does',
        );
      }
    }
  });

  test('sample runtime lookups resolve in every language', () {
    final en = tables['en']!;
    for (final lang in const ['en', 'hi', 'or']) {
      expect(tables[lang]!.containsKey('daysLeft'), isTrue);
      expect(tables[lang]!['daysLeft'], isNot(contains('daysLeft')));
    }
    expect(en['manageEntitiesTitle'], isNotEmpty);
  });
}

Set<String> _placeholders(String value) => RegExp(
  r'\{([A-Za-z_][A-Za-z0-9_]*)\}',
).allMatches(value).map((m) => m.group(1)!).toSet();

bool _isPlural(String value) =>
    RegExp(r'\{\s*[A-Za-z_][A-Za-z0-9_]*\s*,\s*plural\s*,').hasMatch(value);

/// Minimal Dart map-literal reader for `const _x = <String, String>{...}`.
/// Handles single/double-quoted strings, escapes, comments and adjacent
/// string-literal concatenation.
class _Reader {
  _Reader(this.src);
  final String src;
  int i = 0;

  void _skip({bool commas = true}) {
    while (i < src.length) {
      final c = src[i];
      if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
        i++;
        continue;
      }
      if (commas && c == ',') {
        i++;
        continue;
      }
      if (src.startsWith('//', i)) {
        final nl = src.indexOf('\n', i);
        i = nl < 0 ? src.length : nl + 1;
        continue;
      }
      if (src.startsWith('/*', i)) {
        final end = src.indexOf('*/', i + 2);
        i = end < 0 ? src.length : end + 2;
        continue;
      }
      break;
    }
  }

  String _string() {
    if (i >= src.length || (src[i] != "'" && src[i] != '"')) {
      throw FormatException('Expected string at $i', src, i);
    }
    final quote = src[i++];
    final out = StringBuffer();
    while (i < src.length) {
      final c = src[i];
      if (c == r'\') {
        if (i + 1 >= src.length) break;
        final n = src[i + 1];
        switch (n) {
          case 'n':
            out.write('\n');
          case 't':
            out.write('\t');
          case 'r':
            out.write('\r');
          default:
            out.write(n);
        }
        i += 2;
        continue;
      }
      if (c == quote) {
        i++;
        return out.toString();
      }
      out.write(c);
      i++;
    }
    throw FormatException('Unterminated string', src, i);
  }

  Map<String, String> readMap(String name) {
    final marker = 'const $name = <String, String>{';
    final start = src.indexOf(marker);
    if (start < 0) throw StateError('Missing $marker');
    i = start + marker.length;
    final map = <String, String>{};
    while (true) {
      _skip();
      if (src[i] == '}') {
        i++;
        return map;
      }
      final key = _string();
      _skip();
      if (src[i] != ':') throw FormatException('Expected : after $key', src, i);
      i++;
      _skip();
      final buf = StringBuffer();
      while (true) {
        buf.write(_string());
        final save = i;
        _skip(commas: false);
        if (i < src.length && (src[i] == "'" || src[i] == '"')) continue;
        i = save;
        break;
      }
      map[key] = buf.toString();
      _skip();
      if (i < src.length && src[i] == ',') i++;
    }
  }
}
