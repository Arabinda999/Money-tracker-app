import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the single Indian-grouping money formatter.
///
/// Companion to `scripts/check_raw_money.dart`. Fails when `lib/` formats
/// rupees by hand instead of going through `Money.inr` / `Money.compact` /
/// `AmountText`:
///   * `'₹${...}'` / `₹$x` interpolation (also catches double symbols like
///     `'₹${Money.inr(...)}'`);
///   * `'₹' + ...` concatenation;
///   * `Money.group(...)` outside the single formatter file;
///   * `toStringAsFixed(...)` on a line that also mentions `₹` or `Money`.
///
/// A line may opt out explicitly with `// raw-money-ok: <reason>` for cases
/// such as symbol-less CSV columns, search tokens and privacy masks.
void main() {
  test('lib/ never hand-formats rupee amounts', () {
    final violations = <String>[];
    const self = 'lib/core/formatting/money.dart';
    final entity = Directory('lib');
    expect(entity.existsSync(), isTrue);

    final interpolation = RegExp(r'₹\$(?:\{|\w)');
    final concat = RegExp(r'''(?:'₹'\s*\+|\+\s*'₹')''');
    final groupCall = RegExp(r'Money\.group\(');
    final fixed = RegExp(r'toStringAsFixed\(');

    for (final f in entity.listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/');
      if (path.endsWith('.g.dart') || path.endsWith('.freezed.dart')) {
        continue;
      }
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        final trimmed = line.trim();
        if (trimmed.startsWith('//')) continue;
        if (line.contains('raw-money-ok:')) continue;

        if (path != self && interpolation.hasMatch(line)) {
          violations.add('$path:${i + 1}: rupee interpolation: $trimmed');
        }
        if (path != self && concat.hasMatch(line)) {
          violations.add('$path:${i + 1}: rupee concatenation: $trimmed');
        }
        if (path != self && groupCall.hasMatch(line)) {
          violations.add(
            '$path:${i + 1}: Money.group outside money.dart: $trimmed',
          );
        }
        if (path != self &&
            fixed.hasMatch(line) &&
            (line.contains('₹') || line.contains('Money'))) {
          violations.add(
            '$path:${i + 1}: toStringAsFixed near money: $trimmed',
          );
        }
      }
    }

    expect(
      violations,
      isEmpty,
      reason:
          'Use Money.inr / Money.compact / AmountText instead of raw ₹:\n'
          '${violations.join('\n')}',
    );
  });
}
