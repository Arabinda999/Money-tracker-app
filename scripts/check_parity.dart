// Localization parity gate for the hand-written AppStrings tables.
//
// Run with: dart run scripts/check_parity.dart
//
// It parses the three top-level maps in lib/core/i18n/app_strings.dart
// (_english, _hindi, _odia) and fails (exit code 1) when:
//   * a key exists in one language but not another;
//   * a value is empty or only whitespace;
//   * the set of `{placeholder}` names differs between languages;
//   * an ICU plural template (`, plural,`) lacks `one` or `other` branches,
//     or English uses a plural for a key whose translation does not;
//   * a key referenced by a `_t('...')` getter does not exist in English.
//
// Keep this dependency-free: it runs in CI with plain `dart run`.
import 'dart:io';

const _path = 'lib/core/i18n/app_strings.dart';

class _Reader {
  _Reader(this.src);
  final String src;
  int i = 0;

  void skipTrivia({bool commas = true}) {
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

  /// Reads one single- or double-quoted Dart string literal at [i].
  String readString() {
    if (i >= src.length || (src[i] != "'" && src[i] != '"')) {
      throw FormatException('Expected string literal at offset $i', src, i);
    }
    final quote = src[i];
    i++; // opening quote
    final out = StringBuffer();
    while (i < src.length) {
      final c = src[i];
      if (c == '\\') {
        if (i + 1 >= src.length) break;
        final n = src[i + 1];
        switch (n) {
          case 'n':
            out.write('\n');
          case 't':
            out.write('\t');
          case 'r':
            out.write('\r');
          case "'":
            out.write("'");
          case '"':
            out.write('"');
          case r'\':
            out.write(r'\');
          case r'$':
            out.write(r'$');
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
    throw FormatException('Unterminated string literal', src, i);
  }

  Map<String, String> readMap(String name) {
    final marker = 'const $name = <String, String>{';
    final start = src.indexOf(marker);
    if (start < 0) {
      throw StateError('Could not find `$marker` in $_path');
    }
    i = start + marker.length;
    final map = <String, String>{};
    while (true) {
      skipTrivia();
      if (i >= src.length) {
        throw StateError('Unterminated map $name');
      }
      if (src[i] == '}') {
        i++;
        return map;
      }
      final key = readString();
      skipTrivia();
      if (i >= src.length || src[i] != ':') {
        throw FormatException('Expected `:` after key "$key"', src, i);
      }
      i++;
      skipTrivia();
      final buf = StringBuffer();
      // Dart concatenates adjacent string literals: 'a' 'b' == 'ab'.
      while (true) {
        buf.write(readString());
        // Look ahead past whitespace for another adjacent literal.
        final save = i;
        skipTrivia(commas: false);
        if (i < src.length && (src[i] == "'" || src[i] == '"')) continue;
        i = save;
        break;
      }
      map[key] = buf.toString();
      skipTrivia();
      if (i < src.length && src[i] == ',') i++;
    }
  }
}

final RegExp _placeholder = RegExp(r'\{([A-Za-z_][A-Za-z0-9_]*)\}');
final RegExp _pluralHeader = RegExp(
  r'\{\s*[A-Za-z_][A-Za-z0-9_]*\s*,\s*plural\s*,',
);

Set<String> _placeholders(String value) =>
    _placeholder.allMatches(value).map((m) => m.group(1)!).toSet();

bool _isPlural(String value) => _pluralHeader.hasMatch(value);

bool _pluralWellFormed(String value) {
  if (!_isPlural(value)) return true;
  return value.contains('one{') && value.contains('other{');
}

void main() {
  final src = File(_path).readAsStringSync();
  final reader = _Reader(src);
  final tables = <String, Map<String, String>>{
    'en': reader.readMap('_english'),
    'hi': reader.readMap('_hindi'),
    'or': reader.readMap('_odia'),
  };

  final errors = <String>[];
  final en = tables['en']!;
  for (final lang in const ['hi', 'or']) {
    final table = tables[lang]!;
    for (final key in en.keys) {
      if (!table.containsKey(key)) {
        errors.add('[$lang] missing key "$key" (present in en)');
      }
    }
    for (final key in table.keys) {
      if (!en.containsKey(key)) {
        errors.add('[$lang] unknown key "$key" (not in en)');
      }
    }
  }

  for (final lang in tables.keys) {
    final table = tables[lang]!;
    for (final entry in table.entries) {
      final key = entry.key;
      final value = entry.value;
      if (value.trim().isEmpty) {
        errors.add('[$lang] "$key" has an empty value');
        continue;
      }
      if (_isPlural(value) && !_pluralWellFormed(value)) {
        errors.add('[$lang] "$key" is an ICU plural without one{}/other{}');
      }
    }
  }

  for (final key in en.keys) {
    final enValue = en[key]!;
    final enPh = _placeholders(enValue);
    for (final lang in const ['hi', 'or']) {
      final localized = tables[lang]![key];
      if (localized == null) continue;
      final ph = _placeholders(localized);
      if (ph.length != enPh.length || !ph.containsAll(enPh)) {
        errors.add(
          '[$lang] "$key" placeholders ${ph.toList()..sort()} != '
          'en ${enPh.toList()..sort()}',
        );
      }
      if (_isPlural(enValue) != _isPlural(localized)) {
        errors.add(
          '[$lang] "$key" must use the same ICU plural form as en '
          '(en plural: ${_isPlural(enValue)}, $lang plural: ${_isPlural(localized)})',
        );
      }
    }
  }

  // Every `_t('key')` / `.text('key')` reference must resolve in English.
  final refPattern = RegExp(
    r"(?:_t|\.text|\.templateFormat)\(\s*'([A-Za-z0-9_]+)'",
  );
  final referenced = <String>{};
  for (final m in refPattern.allMatches(src)) {
    referenced.add(m.group(1)!);
  }
  for (final key in referenced) {
    if (!en.containsKey(key) && !_isDynamicGetterKey(key)) {
      errors.add('referenced key "$key" is not defined in _english');
    }
  }

  stdout.writeln(
    'AppStrings keys: en=${tables['en']!.length}, '
    'hi=${tables['hi']!.length}, or=${tables['or']!.length}',
  );
  if (errors.isEmpty) {
    stdout.writeln('Parity check passed.');
    return;
  }
  stderr.writeln('Parity check FAILED (${errors.length} issues):');
  for (final e in errors) {
    stderr.writeln('  - $e');
  }
  exitCode = 1;
}

/// `text(key)` is called from widgets with runtime strings; only literal keys
/// are checked by the regex above, so nothing to exempt today. Kept as a hook
/// in case a generated/dynamic key family is added later.
bool _isDynamicGetterKey(String key) => false;
