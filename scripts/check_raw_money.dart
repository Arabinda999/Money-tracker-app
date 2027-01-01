// Raw-money-formatting lint for lib/.
//
// Run with: dart run scripts/check_raw_money.dart
//
// All user-facing money must go through lib/core/formatting/money.dart
// (Money.inr / Money.compact / AmountText) so Indian lakh/crore grouping and
// the rupee sign are applied consistently. This script fails when it finds:
//
//   1. A rupee sign immediately followed by interpolation: `'₹${...}'`, `₹$x`
//      (including the `'₹${Money.inr(...)}'` double-symbol mistake).
//   2. String concatenation with a rupee sign: `'₹' + ...` / `... + '₹'`.
//   3. `Money.group(...)` outside the single formatter file and the document
//      text helper that exposes a symbol-less variant.
//   4. `toStringAsFixed(...)` on a line that also mentions `₹` or `Money`
//      outside the formatter (raw division-and-round money strings).
//
// Add `// raw-money-ok: <reason>` on a line to opt out explicitly (used for
// privacy masking like `'₹••••'` which is not a money amount).
//
// Input prefixes such as `prefixText: '₹ '` are not flagged: they are a bare
// symbol, not a formatted amount.
import 'dart:io';

const _self = 'lib/core/formatting/money.dart';
const _docText = 'lib/features/doc_import/doc_text.dart';

final _rules =
    <({String name, RegExp pattern, bool Function(String, String)? allow})>[
      (
        name: 'rupee interpolation (use Money.inr / AmountText)',
        pattern: RegExp(r'₹\$(?:\{|\w)'),
        allow: null,
      ),
      (
        name: 'rupee string concatenation (use Money.inr / AmountText)',
        pattern: RegExp(r'''(?:'₹'\s*\+|\+\s*'₹')'''),
        allow: null,
      ),
      (
        name: 'Money.group() outside the formatter (use Money.inr)',
        pattern: RegExp(r'Money\.group\('),
        allow: (path, _) => path == _docText,
      ),
      (
        name: 'toStringAsFixed() near ₹/Money (use Money.inr)',
        pattern: RegExp(r'toStringAsFixed\('),
        allow: (path, line) =>
            path == _self || !(line.contains('₹') || line.contains('Money')),
      ),
    ];

void main() {
  final lib = Directory('lib');
  if (!lib.existsSync()) {
    stderr.writeln('Run this from the repository root (lib/ not found).');
    exitCode = 1;
    return;
  }

  final violations = <String>[];
  var scanned = 0;

  for (final entity in lib.listSync(recursive: true)) {
    if (entity is! File || !entity.path.endsWith('.dart')) continue;
    scanned++;
    final path = entity.path.replaceAll(r'\', '/');
    final generated =
        path.endsWith('.g.dart') || path.endsWith('.freezed.dart');
    if (generated) continue;

    final lines = entity.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();
      if (trimmed.startsWith('//')) continue;
      if (line.contains('raw-money-ok:')) continue;
      for (final rule in _rules) {
        if (path == _self && rule.name.startsWith('rupee')) continue;
        if (!rule.pattern.hasMatch(line)) continue;
        if (rule.allow?.call(path, line) ?? false) continue;
        violations.add('$path:${i + 1}: ${rule.name}\n    ${trimmed}');
      }
    }
  }

  stdout.writeln('Raw-money lint: scanned $scanned Dart files.');
  if (violations.isEmpty) {
    stdout.writeln('No raw money formatting found.');
    return;
  }
  stderr.writeln('Raw-money lint FAILED (${violations.length} issues):');
  for (final v in violations) {
    stderr.writeln('  - $v');
  }
  exitCode = 1;
}
