import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/features/transactions/tx_period.dart';

/// The filter bar's date maths is the part users notice when it is wrong:
/// a month that silently drops the 1st, a week that starts on Sunday, or a
/// financial year that flips a day late. These tests pin every boundary.
void main() {
  String key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  group('calendar window boundaries', () {
    test('thisMonth at 23:59:59 on the last day includes that day', () {
      final now = DateTime(2026, 12, 31, 23, 59, 59, 999);
      final r = resolveTxPeriod(TxPeriod.thisMonth, now);
      expect(r.startKey, '2026-12-01');
      expect(r.endKey, '2027-01-01');
      expect(r.containsKey('2026-12-31'), isTrue);
      expect(r.containsKey('2027-01-01'), isFalse);
    });

    test('thisMonth just after midnight on the 1st excludes the old month', () {
      final now = DateTime(2027, 1, 1, 0, 0, 0, 1);
      final r = resolveTxPeriod(TxPeriod.thisMonth, now);
      expect(r.startKey, '2027-01-01');
      expect(r.endKey, '2027-02-01');
      expect(r.containsKey('2026-12-31'), isFalse);
      expect(r.containsKey('2027-01-01'), isTrue);
    });

    test('lastMonth in January lands on the previous December', () {
      final r = resolveTxPeriod(TxPeriod.lastMonth, DateTime(2027, 1, 15));
      expect(r.startKey, '2026-12-01');
      expect(r.endKey, '2027-01-01');
    });

    test('a 31-day month end is inclusive, the next day is not', () {
      final r = resolveTxPeriod(TxPeriod.thisMonth, DateTime(2026, 12, 7));
      expect(r.containsKey('2026-12-30'), isTrue);
      expect(r.containsKey('2026-12-31'), isTrue);
      expect(r.containsKey('2027-01-01'), isFalse);
    });
  });

  group('financial year (India, 1 Apr - 31 Mar)', () {
    test('31 Mar 2027 is still the FY that started in Apr 2026', () {
      final r = resolveTxPeriod(
        TxPeriod.currentFy,
        DateTime(2027, 3, 31, 23, 59),
      );
      expect(r.startKey, '2026-04-01');
      expect(r.endKey, '2027-04-01');
      expect(r.containsKey('2027-03-31'), isTrue);
      expect(r.containsKey('2027-04-01'), isFalse);
    });

    test('1 Apr 2027 flips to the new FY', () {
      final r = resolveTxPeriod(TxPeriod.currentFy, DateTime(2027, 4, 1, 0, 0));
      expect(r.startKey, '2027-04-01');
      expect(r.endKey, '2028-04-01');
    });

    test('lastFy is the 12 months before the current FY', () {
      final r = resolveTxPeriod(TxPeriod.lastFy, DateTime(2026, 12, 7));
      expect(r.startKey, '2025-04-01');
      expect(r.endKey, '2026-04-01');
    });
  });

  group('weeks start on Monday', () {
    test('Wednesday 9 Dec 2026 belongs to the week of Monday 7 Dec', () {
      final r = resolveTxPeriod(TxPeriod.thisWeek, DateTime(2026, 12, 9, 10));
      expect(r.startKey, '2026-12-07');
      expect(r.endKey, '2026-12-14');
    });

    test('Sunday 13 Dec 2026 is still in the same Monday week', () {
      final r = resolveTxPeriod(TxPeriod.thisWeek, DateTime(2026, 12, 13, 23));
      expect(r.startKey, '2026-12-07');
    });

    test('Monday 14 Dec 2026 starts a new week', () {
      final r = resolveTxPeriod(TxPeriod.thisWeek, DateTime(2026, 12, 14, 0));
      expect(r.startKey, '2026-12-14');
    });

    test('lastWeek is the 7 days before this Monday', () {
      final r = resolveTxPeriod(TxPeriod.lastWeek, DateTime(2026, 12, 9));
      expect(r.startKey, '2026-11-30');
      expect(r.endKey, '2026-12-07');
    });
  });

  group('rolling windows', () {
    test('last 7 days includes today and excludes the 8th day back', () {
      final now = DateTime(2026, 12, 7, 8);
      final r = resolveTxPeriod(TxPeriod.last7Days, now);
      expect(r.startKey, '2026-12-01');
      expect(r.endKey, '2026-12-08');
      expect(r.containsKey('2026-12-01'), isTrue);
      expect(r.containsKey('2026-11-30'), isFalse);
    });

    test('last 30 days crosses a month end', () {
      final r = resolveTxPeriod(TxPeriod.last30Days, DateTime(2026, 12, 7));
      expect(r.startKey, '2026-11-08');
      expect(r.endKey, '2026-12-08');
    });
  });

  group('leap year', () {
    test('February 2028 ends on 1 March', () {
      final r = resolveTxPeriod(TxPeriod.thisMonth, DateTime(2028, 2, 29, 12));
      expect(r.startKey, '2028-02-01');
      expect(r.endKey, '2028-03-01');
      expect(r.containsKey('2028-02-29'), isTrue);
    });

    test('a rolling window spans 29 February without dropping it', () {
      final r = resolveTxPeriod(TxPeriod.last7Days, DateTime(2028, 3, 1));
      expect(r.containsKey('2028-02-29'), isTrue);
    });
  });

  group('custom range', () {
    test('end date is inclusive', () {
      final r = resolveTxPeriod(
        TxPeriod.custom,
        DateTime(2026, 12, 7),
        customStart: DateTime(2026, 12, 1),
        customEnd: DateTime(2026, 12, 31),
      );
      expect(r.startKey, '2026-12-01');
      expect(r.endKey, '2027-01-01');
      expect(r.containsKey('2026-12-31'), isTrue);
    });

    test('a reversed range is normalised', () {
      final r = resolveTxPeriod(
        TxPeriod.custom,
        DateTime(2026, 12, 7),
        customStart: DateTime(2026, 12, 31),
        customEnd: DateTime(2026, 12, 1),
      );
      expect(r.startKey, '2026-12-01');
      expect(r.endKey, '2027-01-01');
    });

    test('custom without dates falls back to this month', () {
      final r = resolveTxPeriod(TxPeriod.custom, DateTime(2026, 12, 7));
      expect(r.startKey, '2026-12-01');
    });
  });

  test('range text is human, compact and unambiguous', () {
    expect(
      resolveTxPeriod(TxPeriod.thisMonth, DateTime(2026, 12, 7)).rangeText,
      '1 – 31 Dec 2026',
    );
    expect(
      resolveTxPeriod(TxPeriod.today, DateTime(2026, 12, 7)).rangeText,
      '7 Dec 2026',
    );
    expect(
      resolveTxPeriod(
        TxPeriod.custom,
        DateTime(2026, 12, 7),
        customStart: DateTime(2025, 12, 25),
        customEnd: DateTime(2026, 1, 24),
      ).rangeText,
      '25 Dec 2025 – 24 Jan 2026',
    );
    expect(
      resolveTxPeriod(TxPeriod.all, DateTime(2026, 12, 7)).rangeText,
      'All time',
    );
  });

  test('containsKey uses half-open ISO keys', () {
    final r = TxDateRange(
      start: DateTime(2026, 12, 1),
      endExclusive: DateTime(2027, 1, 1),
    );
    expect(r.containsKey('2026-12-01'), isTrue);
    expect(r.containsKey('2027-01-01'), isFalse);
    expect(r.containsKey('2026-12-07'), isTrue);
    expect(r.containsKey('2026-11-30'), isFalse);
    expect(key(DateTime(2026, 12, 7)), '2026-12-07');
  });
}
