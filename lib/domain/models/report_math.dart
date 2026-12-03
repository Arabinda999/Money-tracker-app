import '../../core/formatting/app_date.dart';
import '../../data/repositories/transaction_repository.dart';
import 'enums.dart';

/// A category slice in a report (snapshot of the category's display fields).
class ReportCategory {
  final int? id;
  final String name;
  final String emoji;
  final int colorValue;
  final int totalMinor;
  const ReportCategory({
    required this.id,
    required this.name,
    required this.emoji,
    required this.colorValue,
    required this.totalMinor,
  });
}

/// A merchant / note aggregate for the report's "top merchants" block.
class MerchantSpend {
  final String label;
  final int totalMinor;
  final int count;
  const MerchantSpend({
    required this.label,
    required this.totalMinor,
    required this.count,
  });
}

/// One month of expenses and income, enriched for the report screen.
class MonthReport {
  /// First day of the calendar month.
  final DateTime month;
  final int spentMinor;
  final int incomeMinor;

  /// Every non-deleted transaction in the month (all kinds).
  final int txCount;
  final int expenseCount;

  /// Days in the month that had at least one expense.
  final int activeDays;

  /// Days used for the daily average (elapsed days for the current month).
  final int dayCount;

  final List<ReportCategory> byCategory;
  final List<MerchantSpend> merchants;

  /// Sparse expense totals by dateKey.
  final Map<String, int> byDay;

  /// Sparse count of expense entries by dateKey (heat-map day detail).
  final Map<String, int> countByDay;

  final TxWithRefs? biggest;
  final String? busiestDayKey;
  final int busiestMinor;

  const MonthReport({
    required this.month,
    required this.spentMinor,
    required this.incomeMinor,
    required this.txCount,
    required this.expenseCount,
    required this.activeDays,
    required this.dayCount,
    required this.byCategory,
    required this.merchants,
    required this.byDay,
    required this.countByDay,
    required this.biggest,
    required this.busiestDayKey,
    required this.busiestMinor,
  });

  bool get hasData => txCount > 0;
  bool get hasSpend => spentMinor > 0;
  int get savedMinor => incomeMinor - spentMinor;
  double get savingsRate =>
      incomeMinor <= 0 ? 0 : (savedMinor / incomeMinor).clamp(-9.99, 9.99);
  int get avgPerDayMinor =>
      dayCount <= 0 ? 0 : (spentMinor / dayCount).round();
}

/// One column of the yearly chart.
class YearSlice {
  /// 1..12.
  final int month;
  final int spentMinor;
  final int incomeMinor;
  final int txCount;
  const YearSlice({
    required this.month,
    required this.spentMinor,
    required this.incomeMinor,
    required this.txCount,
  });

  bool get hasData => txCount > 0;
  int get savedMinor => incomeMinor - spentMinor;
}

/// A full calendar year, with 12 zero-filled slices.
class YearReport {
  final int year;
  final List<YearSlice> months;
  final int spentMinor;
  final int incomeMinor;
  final int txCount;
  final List<ReportCategory> byCategory;
  final List<MerchantSpend> merchants;

  /// Month with the highest (income − spend), among months with data.
  final int? bestMonth;

  /// Month with the highest spend, among months with data.
  final int? highestSpendMonth;

  const YearReport({
    required this.year,
    required this.months,
    required this.spentMinor,
    required this.incomeMinor,
    required this.txCount,
    required this.byCategory,
    required this.merchants,
    required this.bestMonth,
    required this.highestSpendMonth,
  });

  bool get hasData => txCount > 0;
  int get savedMinor => incomeMinor - spentMinor;
  double get savingsRate =>
      incomeMinor <= 0 ? 0 : (savedMinor / incomeMinor).clamp(-9.99, 9.99);
  int get activeMonths => months.where((m) => m.hasData).length;

  YearSlice? slice(int month) =>
      month >= 1 && month <= 12 ? months[month - 1] : null;
}

/// Everything from the first to the last recorded transaction.
class AllTimeReport {
  final int spentMinor;
  final int incomeMinor;
  final int txCount;
  final List<ReportCategory> byCategory;
  final List<MerchantSpend> merchants;

  /// Months with data, newest first.
  final List<SearchMonthGroup> months;
  final String? firstDateKey;
  final String? lastDateKey;

  const AllTimeReport({
    required this.spentMinor,
    required this.incomeMinor,
    required this.txCount,
    required this.byCategory,
    required this.merchants,
    required this.months,
    required this.firstDateKey,
    required this.lastDateKey,
  });

  bool get hasData => txCount > 0;
  int get savedMinor => incomeMinor - spentMinor;
  double get savingsRate =>
      incomeMinor <= 0 ? 0 : (savedMinor / incomeMinor).clamp(-9.99, 9.99);
}

/// Search results grouped under a month heading.
class SearchMonthGroup {
  final DateTime month;
  final List<TxWithRefs> rows;
  final int spentMinor;
  final int incomeMinor;
  const SearchMonthGroup({
    required this.month,
    required this.rows,
    required this.spentMinor,
    required this.incomeMinor,
  });

  int get count => rows.length;
}

DateTime monthStart(DateTime d) => DateTime(d.year, d.month, 1);

/// Whole-month distance (b − a), e.g. Nov → Jan = 2.
int monthsBetween(DateTime a, DateTime b) =>
    (b.year - a.year) * 12 + (b.month - a.month);

/// Builds the report for one calendar month.
MonthReport buildMonthReport(
  List<TxWithRefs> rows,
  DateTime month, {
  DateTime? now,
}) {
  final start = monthStart(month);
  final end = AppDate.addMonths(start, 1);
  final startKey = AppDate.dateKey(start);
  final endKey = AppDate.dateKey(end);

  final inMonth = <TxWithRefs>[];
  for (final r in rows) {
    final key = r.tx.dateKey;
    if (key.compareTo(startKey) >= 0 && key.compareTo(endKey) < 0) {
      inMonth.add(r);
    }
  }

  var income = 0;
  var spent = 0;
  var expenseCount = 0;
  final byDay = <String, int>{};
  final countByDay = <String, int>{};
  TxWithRefs? biggest;
  var biggestAmount = -1;

  for (final r in inMonth) {
    final tx = r.tx;
    if (tx.kind == TxKind.income) income += tx.amountMinor;
    if (tx.kind != TxKind.expense) continue;

    expenseCount++;
    spent += tx.amountMinor;
    byDay[tx.dateKey] = (byDay[tx.dateKey] ?? 0) + tx.amountMinor;
    countByDay[tx.dateKey] = (countByDay[tx.dateKey] ?? 0) + 1;

    if (tx.amountMinor > biggestAmount) {
      biggestAmount = tx.amountMinor;
      biggest = r;
    }
  }

  String? busiestKey;
  var busiest = 0;
  for (final entry in byDay.entries) {
    if (entry.value > busiest) {
      busiest = entry.value;
      busiestKey = entry.key;
    }
  }

  final agg = _aggregateExpenses(inMonth);
  final today = now ?? DateTime.now();
  final isCurrentMonth = today.year == start.year && today.month == start.month;
  final dayCount = isCurrentMonth
      ? today.day.clamp(1, AppDate.daysInMonth(start.year, start.month))
      : AppDate.daysInMonth(start.year, start.month);

  return MonthReport(
    month: start,
    spentMinor: spent,
    incomeMinor: income,
    txCount: inMonth.length,
    expenseCount: expenseCount,
    activeDays: byDay.length,
    dayCount: dayCount,
    byCategory: agg.categories,
    merchants: agg.merchants.take(5).toList(),
    byDay: byDay,
    countByDay: countByDay,
    biggest: biggest,
    busiestDayKey: busiestKey,
    busiestMinor: busiest,
  );
}

/// Builds a calendar-year report (Jan–Dec).
YearReport buildYearReport(List<TxWithRefs> rows, int year, {DateTime? now}) {
  final startKey = '$year-01-01';
  final endKey = '${year + 1}-01-01';
  final inYear = <TxWithRefs>[];
  for (final r in rows) {
    final key = r.tx.dateKey;
    if (key.compareTo(startKey) >= 0 && key.compareTo(endKey) < 0) {
      inYear.add(r);
    }
  }

  final spent = List<int>.filled(12, 0);
  final income = List<int>.filled(12, 0);
  final counts = List<int>.filled(12, 0);

  for (final r in inYear) {
    final tx = r.tx;
    final m = AppDate.parseKey(tx.dateKey).month;
    counts[m - 1]++;
    if (tx.kind == TxKind.income) income[m - 1] += tx.amountMinor;
    if (tx.kind == TxKind.expense) spent[m - 1] += tx.amountMinor;
  }

  final slices = [
    for (var m = 0; m < 12; m++)
      YearSlice(
        month: m + 1,
        spentMinor: spent[m],
        incomeMinor: income[m],
        txCount: counts[m],
      ),
  ];

  int? bestMonth;
  var bestSaved = 0;
  int? highestSpendMonth;
  var highestSpend = 0;
  for (final s in slices) {
    if (!s.hasData) continue;
    if (bestMonth == null || s.savedMinor > bestSaved) {
      bestMonth = s.month;
      bestSaved = s.savedMinor;
    }
    if (highestSpendMonth == null || s.spentMinor > highestSpend) {
      highestSpendMonth = s.month;
      highestSpend = s.spentMinor;
    }
  }

  final agg = _aggregateExpenses(inYear);

  return YearReport(
    year: year,
    months: slices,
    spentMinor: spent.fold(0, (a, b) => a + b),
    incomeMinor: income.fold(0, (a, b) => a + b),
    txCount: counts.fold(0, (a, b) => a + b),
    byCategory: agg.categories,
    merchants: agg.merchants.take(5).toList(),
    bestMonth: bestMonth,
    highestSpendMonth: highestSpendMonth,
  );
}

/// Builds the all-time report used by the PDF "Everything" export.
AllTimeReport buildAllTimeReport(List<TxWithRefs> rows) {
  var income = 0;
  var spent = 0;
  String? first;
  String? last;
  for (final r in rows) {
    final key = r.tx.dateKey;
    if (first == null || key.compareTo(first) < 0) first = key;
    if (last == null || key.compareTo(last) > 0) last = key;
    if (r.tx.kind == TxKind.income) income += r.tx.amountMinor;
    if (r.tx.kind == TxKind.expense) spent += r.tx.amountMinor;
  }
  final agg = _aggregateExpenses(rows);
  return AllTimeReport(
    spentMinor: spent,
    incomeMinor: income,
    txCount: rows.length,
    byCategory: agg.categories,
    merchants: agg.merchants.take(10).toList(),
    months: groupSearchResults(rows),
    firstDateKey: first,
    lastDateKey: last,
  );
}

/// Groups search matches by calendar month, newest first.
List<SearchMonthGroup> groupSearchResults(List<TxWithRefs> rows) {
  final buckets = <String, List<TxWithRefs>>{};
  for (final r in rows) {
    final key = r.tx.dateKey.substring(0, 7);
    buckets.putIfAbsent(key, () => []).add(r);
  }
  final keys = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final key in keys)
      SearchMonthGroup(
        month: DateTime(
            int.parse(key.substring(0, 4)), int.parse(key.substring(5, 7)), 1),
        rows: buckets[key]!,
        spentMinor: buckets[key]!
            .where((r) => r.tx.kind == TxKind.expense)
            .fold(0, (sum, r) => sum + r.tx.amountMinor),
        incomeMinor: buckets[key]!
            .where((r) => r.tx.kind == TxKind.income)
            .fold(0, (sum, r) => sum + r.tx.amountMinor),
      ),
  ];
}

/// Monday-first heat-map grid. `null` entries are padding cells.
List<String?> monthGridKeys(DateTime month) {
  final start = monthStart(month);
  final leading = start.weekday - 1;
  final days = AppDate.daysInMonth(start.year, start.month);
  final cells = <String?>[];
  for (var i = 0; i < leading; i++) {
    cells.add(null);
  }
  for (var d = 1; d <= days; d++) {
    cells.add(AppDate.dateKey(DateTime(start.year, start.month, d)));
  }
  while (cells.length % 7 != 0) {
    cells.add(null);
  }
  return cells;
}

/// 0 (no spend) .. [levels] (the month's peak day), for heat-map shading.
int heatLevel(int value, int max, {int levels = 4}) {
  if (value <= 0 || max <= 0 || levels <= 0) return 0;
  final level = (value / max * levels).ceil();
  return level.clamp(0, levels);
}

class _Aggregates {
  final List<ReportCategory> categories;
  final List<MerchantSpend> merchants;
  const _Aggregates(this.categories, this.merchants);
}

/// Category + merchant totals for expense rows, both sorted largest first.
_Aggregates _aggregateExpenses(Iterable<TxWithRefs> rows) => _aggregate(rows);

_Aggregates _aggregate(Iterable<TxWithRefs> rows) {
  final catTotals = <int?, _CatAgg>{};
  final merchantTotals = <String, _MerchantAgg>{};

  for (final r in rows) {
    final tx = r.tx;
    if (tx.kind != TxKind.expense) continue;

    final cid = tx.categoryId;
    final agg = catTotals.putIfAbsent(
      cid,
      () => _CatAgg(
        r.category?.name ?? 'Uncategorised',
        r.category?.emoji ?? '❔',
        r.category?.colorValue ?? 0xFF9E9E9E,
      ),
    );
    agg.total += tx.amountMinor;

    final label = _merchantLabel(r);
    if (label == null) continue;
    final m = merchantTotals.putIfAbsent(
        label.toLowerCase(), () => _MerchantAgg(label, 0));
    m.total += tx.amountMinor;
    m.count++;
  }

  final categories = [
    for (final e in catTotals.entries)
      ReportCategory(
        id: e.key,
        name: e.value.name,
        emoji: e.value.emoji,
        colorValue: e.value.color,
        totalMinor: e.value.total,
      ),
  ]..sort((a, b) => b.totalMinor.compareTo(a.totalMinor));

  final merchants = [
    for (final m in merchantTotals.values)
      MerchantSpend(label: m.label, totalMinor: m.total, count: m.count),
  ]..sort((a, b) => b.totalMinor.compareTo(a.totalMinor));

  return _Aggregates(categories, merchants);
}

String? _merchantLabel(TxWithRefs r) {
  final merchant = r.tx.merchant?.trim() ?? '';
  if (merchant.isNotEmpty) return merchant;
  final note = r.tx.note?.trim() ?? '';
  if (note.isNotEmpty) return note;
  return r.category?.name;
}

class _CatAgg {
  final String name;
  final String emoji;
  final int color;
  int total = 0;
  _CatAgg(this.name, this.emoji, this.color);
}

class _MerchantAgg {
  final String label;
  int total;
  int count = 0;
  _MerchantAgg(this.label, this.total);
}
