import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/constants/tips.dart';
import 'package:arabinda_money/domain/services/greeting.dart';

void main() {
  group('time-aware greeting', () {
    test('morning 5–11', () {
      expect(timeGreeting(5), 'Good morning');
      expect(timeGreeting(8), 'Good morning');
      expect(timeGreeting(11), 'Good morning');
    });
    test('afternoon 12–16', () {
      expect(timeGreeting(12), 'Good afternoon');
      expect(timeGreeting(16), 'Good afternoon');
    });
    test('evening 17–20', () {
      expect(timeGreeting(17), 'Good evening');
      expect(timeGreeting(20), 'Good evening');
    });
    test('night 21–4', () {
      expect(timeGreeting(21), 'Good night');
      expect(timeGreeting(3), 'Good night');
    });
  });

  test('daily tip is deterministic within a day and cycles across days', () {
    final d1 = DateTime(2026, 11, 14);
    final d2 = DateTime(2026, 11, 14, 9, 15);
    expect(dailyTip(d1), dailyTip(d2));
    // With a large tip list, consecutive days give different tips.
    expect(financeTips.length, greaterThan(10));
    final nextDay = DateTime(2026, 11, 15);
    expect(dailyTip(nextDay), isNot(dailyTip(d1)));
  });
}
