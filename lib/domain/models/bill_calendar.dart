import '../../core/formatting/app_date.dart';

/// What kind of bill a calendar entry represents.
enum BillKind { emi, card, reminder }

/// One read-only entry on the bill calendar (an unpaid EMI, an unpaid card
/// statement balance, or an active reminder).
class BillEntry {
  /// Device-local date key, `yyyy-MM-dd`.
  final String dateKey;
  final BillKind kind;
  final String title;

  /// Amount in minor units; 0 when the reminder has no amount set.
  final int amountMinor;

  const BillEntry({
    required this.dateKey,
    required this.kind,
    required this.title,
    this.amountMinor = 0,
  });
}

/// Read-only month view of bills and reminders (roadmap B3).
///
/// Pure grouping/sorting of [BillEntry] rows by date key; no database access.
/// Entries on the same day are ordered EMI → card bill → reminder, then by
/// title, so a day list is stable across rebuilds.
class BillCalendar {
  final Map<String, List<BillEntry>> _byDate;

  const BillCalendar._(this._byDate);

  static const empty = BillCalendar._({});

  factory BillCalendar.from(Iterable<BillEntry> entries) {
    final byDate = <String, List<BillEntry>>{};
    for (final entry in entries) {
      byDate.putIfAbsent(entry.dateKey, () => []).add(entry);
    }
    final frozen = <String, List<BillEntry>>{};
    for (final row in byDate.entries) {
      final list = [...row.value]
        ..sort((a, b) {
          final byKind = a.kind.index.compareTo(b.kind.index);
          if (byKind != 0) return byKind;
          return a.title.compareTo(b.title);
        });
      frozen[row.key] = List.unmodifiable(list);
    }
    return BillCalendar._(frozen);
  }

  bool get isEmpty => _byDate.isEmpty;

  int get total =>
      _byDate.values.fold<int>(0, (sum, list) => sum + list.length);

  List<BillEntry> forDay(DateTime day) =>
      _byDate[AppDate.dateKey(day)] ?? const <BillEntry>[];

  /// Entries whose date key falls inside the calendar month of [month].
  List<BillEntry> forMonth(DateTime month) {
    final prefix = AppDate.dateKey(
      DateTime(month.year, month.month, 1),
    ).substring(0, 7);
    final out = <BillEntry>[];
    for (final row in _byDate.entries) {
      if (row.key.startsWith(prefix)) out.addAll(row.value);
    }
    return out;
  }

  /// Weeks (Monday-first) covering [month], with null padding cells.
  static List<List<DateTime?>> gridFor(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final cells = <DateTime?>[
      for (var i = 0; i < first.weekday - 1; i++) null,
      for (var d = 1; d <= daysInMonth; d++)
        DateTime(month.year, month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    return [
      for (var i = 0; i < cells.length; i += 7)
        List<DateTime?>.unmodifiable(cells.sublist(i, i + 7)),
    ];
  }
}
