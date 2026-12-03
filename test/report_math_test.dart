import 'package:flutter_test/flutter_test.dart';

import 'package:arabinda_money/core/formatting/app_date.dart';
import 'package:arabinda_money/data/db/app_database.dart';
import 'package:arabinda_money/data/repositories/transaction_repository.dart';
import 'package:arabinda_money/domain/models/enums.dart';
import 'package:arabinda_money/domain/models/report_math.dart';

/// Pure aggregation tests: months, years, all-time, search grouping, grids.
void main() {
  const food = Category(
    id: 1,
    name: 'Food',
    kind: CategoryKind.expense,
    emoji: '🍔',
    colorValue: 0xFFE05780,
    sortOrder: 0,
    isDefault: true,
    isArchived: false,
    keywords: 'swiggy,zomato',
  );
  const transport = Category(
    id: 2,
    name: 'Transport',
    kind: CategoryKind.expense,
    emoji: '🚕',
    colorValue: 0xFF0E9BD8,
    sortOrder: 0,
    isDefault: true,
    isArchived: false,
    keywords: '',
  );
  const salary = Category(
    id: 3,
    name: 'Salary',
    kind: CategoryKind.income,
    emoji: '💰',
    colorValue: 0xFF2E9E6B,
    sortOrder: 0,
    isDefault: true,
    isArchived: false,
    keywords: '',
  );

  TxWithRefs row({
    required int id,
    required String dateKey,
    required int amountMinor,
    TxKind kind = TxKind.expense,
    Category? category = food,
    String? merchant,
    String? note,
  }) {
    final at = AppDate.parseKey(dateKey).millisecondsSinceEpoch;
    return TxWithRefs(
      Transaction(
        id: id,
        kind: kind,
        amountMinor: amountMinor,
        categoryId: category?.id,
        accountId: 1,
        dateKey: dateKey,
        occurredAt: at,
        merchant: merchant,
        note: note,
        currency: 'INR',
        fxRate: 1,
        isDemo: false,
        source: DataSource.manual,
        createdAt: at,
        updatedAt: at,
      ),
      category,
      null,
    );
  }

  group('monthsBetween', () {
    test('counts whole calendar months in both directions', () {
      expect(monthsBetween(DateTime(2026, 11, 1), DateTime(2027, 1, 1)), 2);
      expect(monthsBetween(DateTime(2027, 1, 1), DateTime(2026, 11, 1)), -2);
      expect(monthsBetween(DateTime(2026, 11, 1), DateTime(2026, 11, 30)), 0);
    });
  });

  group('buildMonthReport', () {
    final rows = [
      row(id: 1, dateKey: '2026-11-03', amountMinor: 12500),
      row(
        id: 2,
        dateKey: '2026-11-03',
        amountMinor: 3400,
        category: transport,
        note: 'Metro card',
      ),
      row(
        id: 3,
        dateKey: '2026-11-14',
        amountMinor: 99000,
        merchant: 'Amazon',
      ),
      row(
        id: 4,
        dateKey: '2026-11-15',
        amountMinor: 500000,
        kind: TxKind.income,
        category: salary,
      ),
      row(
        id: 5,
        dateKey: '2026-11-16',
        amountMinor: 700000,
        kind: TxKind.transfer,
        category: null,
      ),
      // Different month — must be ignored.
      row(id: 6, dateKey: '2026-10-31', amountMinor: 11100),
      // Different year — must be ignored.
      row(id: 7, dateKey: '2025-11-05', amountMinor: 22200),
    ];

    test('totals expenses and income, ignoring transfers and other months', () {
      final r = buildMonthReport(
        rows,
        DateTime(2026, 11, 1),
        now: DateTime(2026, 11, 19),
      );

      expect(r.spentMinor, 12500 + 3400 + 99000);
      expect(r.incomeMinor, 500000);
      expect(r.savedMinor, 500000 - 114900);
      expect(r.txCount, 5); // includes the transfer
      expect(r.expenseCount, 3);
      expect(r.activeDays, 2);
      expect(r.dayCount, 19); // current month uses elapsed days
      expect(r.avgPerDayMinor, (114900 / 19).round());
      expect(r.hasData, isTrue);
    });

    test('groups days, categories, merchants and highlights', () {
      final r = buildMonthReport(
        rows,
        DateTime(2026, 11, 1),
        now: DateTime(2026, 11, 19),
      );

      expect(r.byDay['2026-11-03'], 15900);
      expect(r.byDay['2026-11-14'], 99000);
      expect(r.byDay.containsKey('2026-11-15'), isFalse);

      expect(r.countByDay['2026-11-03'], 2);
      expect(r.countByDay['2026-11-14'], 1);
      expect(r.countByDay.containsKey('2026-11-15'), isFalse);

      expect(r.byCategory.first.name, 'Food');
      expect(r.byCategory.first.totalMinor, 111500);
      expect(
        r.byCategory.firstWhere((c) => c.name == 'Transport').totalMinor,
        3400,
      );

      // Merchant label falls back to merchant → note → category name.
      expect(r.merchants.map((m) => m.label), contains('Amazon'));
      expect(r.merchants.map((m) => m.label), contains('Metro card'));
      final foodMerchant = r.merchants.firstWhere((m) => m.label == 'Food');
      expect(foodMerchant.count, 1);

      expect(r.biggest?.tx.id, 3);
      expect(r.busiestDayKey, '2026-11-14');
      expect(r.busiestMinor, 99000);
    });

    test('past months use the full day count for the daily average', () {
      final r = buildMonthReport(
        [row(id: 1, dateKey: '2026-09-10', amountMinor: 300000)],
        DateTime(2026, 9, 15),
        now: DateTime(2026, 11, 19),
      );
      expect(r.dayCount, 30);
      expect(r.avgPerDayMinor, 10000);
    });

    test('empty months are serialisable with no data', () {
      final r = buildMonthReport([], DateTime(2026, 7, 1));
      expect(r.hasData, isFalse);
      expect(r.spentMinor, 0);
      expect(r.avgPerDayMinor, 0);
      expect(r.byCategory, isEmpty);
      expect(r.biggest, isNull);
    });
  });

  group('buildYearReport', () {
    final rows = [
      row(id: 1, dateKey: '2026-01-10', amountMinor: 400000),
      row(id: 2, dateKey: '2026-01-20', amountMinor: 150000),
      row(
        id: 3,
        dateKey: '2026-01-01',
        amountMinor: 900000,
        kind: TxKind.income,
        category: salary,
      ),
      row(
        id: 4,
        dateKey: '2026-06-05',
        amountMinor: 200000,
        category: transport,
      ),
      row(
        id: 5,
        dateKey: '2026-06-06',
        amountMinor: 300000,
        kind: TxKind.income,
        category: salary,
      ),
      row(id: 6, dateKey: '2025-12-31', amountMinor: 999900),
    ];

    test('builds 12 zero-filled slices and yearly totals', () {
      final r = buildYearReport(rows, 2026, now: DateTime(2026, 11, 19));
      expect(r.year, 2026);
      expect(r.months, hasLength(12));
      expect(r.months[0].spentMinor, 550000);
      expect(r.months[0].incomeMinor, 900000);
      expect(r.months[1].txCount, 0);
      expect(r.months[5].spentMinor, 200000);
      expect(r.months[5].incomeMinor, 300000);
      expect(r.spentMinor, 750000);
      expect(r.incomeMinor, 1200000);
      expect(r.txCount, 5);
      expect(r.activeMonths, 2);
      expect(r.hasData, isTrue);
    });

    test('finds best savings month and highest spend month', () {
      final r = buildYearReport(rows, 2026, now: DateTime(2026, 11, 19));
      // Jan saves 350000; Jun saves 100000.
      expect(r.bestMonth, 1);
      expect(r.highestSpendMonth, 1);
      expect(r.slice(1)?.savedMinor, 350000);
      expect(r.slice(6)?.savedMinor, 100000);
      expect(r.slice(13), isNull);
    });

    test('empty years report no data', () {
      final r = buildYearReport(const [], 2024);
      expect(r.hasData, isFalse);
      expect(r.activeMonths, 0);
      expect(r.bestMonth, isNull);
      expect(r.byCategory, isEmpty);
    });
  });

  group('buildAllTimeReport', () {
    test('spans every row and groups months newest first', () {
      final rows = [
        row(id: 1, dateKey: '2025-01-05', amountMinor: 100000),
        row(
          id: 2,
          dateKey: '2026-03-08',
          amountMinor: 250000,
          kind: TxKind.income,
          category: salary,
        ),
        row(id: 3, dateKey: '2026-03-09', amountMinor: 50000),
      ];
      final r = buildAllTimeReport(rows);
      expect(r.txCount, 3);
      expect(r.spentMinor, 150000);
      expect(r.incomeMinor, 250000);
      expect(r.savedMinor, 100000);
      expect(r.firstDateKey, '2025-01-05');
      expect(r.lastDateKey, '2026-03-09');
      expect(r.months.map((m) => m.month.year), [2026, 2025]);
      expect(r.months.first.month.month, 3);
      expect(r.months.first.count, 2);
    });
  });

  group('groupSearchResults', () {
    test('buckets rows by month with expense/income subtotals', () {
      final rows = [
        row(id: 1, dateKey: '2026-11-19', amountMinor: 10000),
        row(id: 2, dateKey: '2026-11-01', amountMinor: 2500),
        row(
          id: 3,
          dateKey: '2026-11-02',
          amountMinor: 75000,
          kind: TxKind.income,
          category: salary,
        ),
        row(id: 4, dateKey: '2026-10-31', amountMinor: 4200),
        row(
          id: 5,
          dateKey: '2025-12-01',
          amountMinor: 999,
          kind: TxKind.transfer,
          category: null,
        ),
      ];
      final groups = groupSearchResults(rows);
      expect(groups, hasLength(3));
      expect(groups[0].month, DateTime(2026, 11, 1));
      expect(groups[0].count, 3);
      expect(groups[0].spentMinor, 12500);
      expect(groups[0].incomeMinor, 75000);
      expect(groups[1].month, DateTime(2026, 10, 1));
      expect(groups[2].month, DateTime(2025, 12, 1));
      expect(groups[2].spentMinor, 0);
      expect(groups[2].incomeMinor, 0);
    });
  });

  group('monthGridKeys / heatLevel', () {
    test('November 2026 starts on Sunday: six leading pads, 42 cells', () {
      final cells = monthGridKeys(DateTime(2026, 11, 1));
      expect(cells.length % 7, 0);
      expect(cells.length, 42);
      expect(cells.take(6), everyElement(isNull));
      expect(cells[6], '2026-11-01');
      expect(cells[6 + 29], '2026-11-30');
      expect(cells.last, isNull);
    });

    test('February 2026 fits in five Monday-first rows', () {
      final cells = monthGridKeys(DateTime(2026, 2, 1));
      expect(cells.length, 35);
      expect(cells.first, isNull); // 1 Feb 2026 is a Sunday
      expect(cells[6], '2026-02-01');
    });

    test('heat levels saturate at the month peak and ignore zeros', () {
      expect(heatLevel(0, 1000), 0);
      expect(heatLevel(10, 0), 0);
      expect(heatLevel(1, 1000), 1);
      expect(heatLevel(250, 1000), 1);
      expect(heatLevel(500, 1000), 2);
      expect(heatLevel(1000, 1000), 4);
      expect(heatLevel(5000, 1000), 4);
    });
  });
}
