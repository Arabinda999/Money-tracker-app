import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';

/// Regression for the ICU plural resolution added for en/hi/or.
///
/// Before the resolver, `{days, plural, one{...} other{...}}` leaked raw
/// template text (or the wrong branch) into the Home "safe to spend" card and
/// the Budgets status card.
void main() {
  test('English plurals pick singular for 1 and plural for 0/2+', () {
    final en = AppStrings('en');
    expect(en.daysLeft(1), '1 day left');
    expect(en.daysLeft(2), '2 days left');
    expect(en.daysLeft(0), '0 days left');
    expect(en.daysLeft(31), '31 days left');
  });

  test('Hindi and Odia plurals resolve with the right numeral', () {
    for (final code in const ['hi', 'or']) {
      final s = AppStrings(code);
      final one = s.daysLeft(1);
      final many = s.daysLeft(5);
      expect(one, contains('1'), reason: '$code singular numeral');
      expect(many, contains('5'), reason: '$code plural numeral');
      // No unresolved ICU syntax or placeholders may leak to the UI.
      for (final out in [one, many]) {
        expect(out, isNot(contains('plural')));
        expect(out, isNot(contains('{')));
        expect(out, isNot(contains('}')));
        expect(out, isNot(contains('days')));
      }
      expect(one, isNot(equals(many)));
    }
  });

  test('non-plural placeholders still fill in every language', () {
    for (final code in const ['en', 'hi', 'or']) {
      final s = AppStrings(code);
      final explain = s.breakdownExplain(12, 'January');
      expect(explain, contains('12'));
      expect(explain, contains('January'));
      expect(explain, isNot(contains('{daysLeft}')));
      expect(explain, isNot(contains('{monthLabel}')));
    }
  });
}
