import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/calc/goal_math.dart';

/// Daily contribution streak math for goals (Step 3 priority 1).
void main() {
  group('GoalStreaks.positiveDayKeys', () {
    test('nets multiple contributions on the same day', () {
      final keys = GoalStreaks.positiveDayKeys([
        (dateKey: '2026-12-01', amountMinor: 500),
        (dateKey: '2026-12-01', amountMinor: -200),
        (dateKey: '2026-12-02', amountMinor: 300),
      ]);
      expect(keys, {'2026-12-01', '2026-12-02'});
    });

    test('drops days whose net is zero or negative', () {
      final keys = GoalStreaks.positiveDayKeys([
        (dateKey: '2026-12-01', amountMinor: 100),
        (dateKey: '2026-12-01', amountMinor: -100), // net 0
        (dateKey: '2026-12-02', amountMinor: 50),
        (dateKey: '2026-12-02', amountMinor: -80), // net -30
      ]);
      expect(keys, isEmpty);
    });

    test('handles empty input', () {
      expect(GoalStreaks.positiveDayKeys(const []), isEmpty);
    });
  });

  group('GoalStreaks.current', () {
    final now = DateTime(2026, 12, 27);

    test('zero when no contributions', () {
      expect(GoalStreaks.current({}, now: now), 0);
    });

    test('counts a run ending today', () {
      final keys = {'2026-12-25', '2026-12-26', '2026-12-27'};
      expect(GoalStreaks.current(keys, now: now), 3);
    });

    test('grace: counts a run ending yesterday when today is empty', () {
      final keys = {'2026-12-25', '2026-12-26'};
      expect(GoalStreaks.current(keys, now: now), 2);
    });

    test('does not count today in a run that ended before yesterday', () {
      final keys = {'2026-12-24', '2026-12-25'};
      expect(GoalStreaks.current(keys, now: now), 0);
    });

    test('single contribution today is a streak of one', () {
      expect(GoalStreaks.current({'2026-12-27'}, now: now), 1);
    });

    test('single contribution yesterday (today empty) is a streak of one', () {
      expect(GoalStreaks.current({'2026-12-26'}, now: now), 1);
    });

    test('handles month boundaries', () {
      // 31 Dec 2026 -> 1 Jan 2027 are consecutive days.
      final keys = {'2026-12-31', '2027-01-01', '2027-01-02'};
      expect(GoalStreaks.current(keys, now: DateTime(2027, 1, 2)), 3);
    });
  });

  group('GoalStreaks.longest', () {
    test('zero when no contributions', () {
      expect(GoalStreaks.longest({}), 0);
    });

    test('finds the longest run across gaps', () {
      final keys = {
        '2026-12-01',
        '2026-12-02',
        '2026-12-03',
        '2026-12-10',
        '2026-12-11',
      };
      expect(GoalStreaks.longest(keys), 3);
    });

    test('single day is a streak of one', () {
      expect(GoalStreaks.longest({'2026-12-27'}), 1);
    });

    test('unsorted input still yields the correct longest run', () {
      final keys = {'2026-12-03', '2026-12-01', '2026-12-02'};
      expect(GoalStreaks.longest(keys), 3);
    });
  });
}
