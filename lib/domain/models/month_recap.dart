import '../../core/formatting/app_date.dart';

/// One category's spend in a single comparison window (input to [MonthRecap]).
///
/// Kept free of database types so the recap math stays pure and testable.
class CategoryAmount {
  final int? categoryId;
  final String? name;
  final String? emoji;
  final int colorValue;
  final int totalMinor;

  const CategoryAmount({
    this.categoryId,
    this.name,
    this.emoji,
    this.colorValue = 0,
    required this.totalMinor,
  });
}

/// A category that moved meaningfully between the two comparison windows.
class CategoryShift {
  final String? categoryName;
  final String? categoryEmoji;
  final int categoryColorValue;
  final int currentMinor;
  final int previousMinor;

  const CategoryShift({
    required this.categoryName,
    required this.categoryEmoji,
    this.categoryColorValue = 0,
    required this.currentMinor,
    required this.previousMinor,
  });

  /// Positive = spent more this month; negative = spent less.
  int get deltaMinor => currentMinor - previousMinor;

  int get absDeltaMinor => deltaMinor.abs();
}

/// Database date-key ranges for a like-for-like recap comparison.
class MonthRecapRange {
  final String currentStartKey;
  final String currentEndKey;
  final String previousStartKey;
  final String previousEndKey;
  final int daysCompared;

  const MonthRecapRange({
    required this.currentStartKey,
    required this.currentEndKey,
    required this.previousStartKey,
    required this.previousEndKey,
    required this.daysCompared,
  });

  /// The first [daysCompared] days of the financial month containing [now],
  /// paired with the same number of days from the start of the previous
  /// financial month. The comparison length is capped by the shorter
  /// previous window (e.g. 31-day March vs 28-day February). Null when fewer
  /// than [MonthRecap.minDays] can be compared.
  static MonthRecapRange? forDate({
    required int incomeDay,
    required DateTime now,
  }) {
    final window = MonthWindow.fromCustomStart(incomeDay, now);
    final prevStart = AppDate.addMonths(window.start, -1);
    final previousWindow = MonthWindow(prevStart, window.start);
    final daysCompared = [
      window.daysElapsed(now),
      previousWindow.lengthDays,
    ].reduce((a, b) => a < b ? a : b);
    if (daysCompared < MonthRecap.minDays) return null;
    return MonthRecapRange(
      currentStartKey: window.startKey,
      currentEndKey: AppDate.dateKey(
        window.start.add(Duration(days: daysCompared)),
      ),
      previousStartKey: previousWindow.startKey,
      previousEndKey: AppDate.dateKey(
        prevStart.add(Duration(days: daysCompared)),
      ),
      daysCompared: daysCompared,
    );
  }
}

/// "What changed this month" recap (roadmap B2).
///
/// Pure math: compares category totals for the first [daysCompared] days of
/// this financial month with the same days of the previous financial month.
/// The caller must feed like-for-like windows (same number of days on both
/// sides). The card is hidden (returns null) when:
///
/// - there are fewer than [minDays] days to compare,
/// - either window has no spending at all (no baseline, or nothing to recap),
/// - no category moved by at least [minDeltaMinor] (and, when the previous
///   amount was non-zero, by at least [minPercentOfPrevious]% of it).
///
/// At most [maxRows] shifts are returned, largest absolute change first.
class MonthRecap {
  static const int minDays = 5;

  /// ₹500: smaller absolute changes are noise, not a shift worth a card.
  static const int minDeltaMinor = 50000;

  /// A change must also be at least 20% of last month's amount for that
  /// category. Categories that were zero last month qualify on the absolute
  /// floor alone.
  static const int minPercentOfPrevious = 20;

  static const int maxRows = 3;

  final List<CategoryShift> shifts;
  final int daysCompared;

  const MonthRecap({required this.shifts, required this.daysCompared});

  static MonthRecap? maybe({
    required List<CategoryAmount> current,
    required List<CategoryAmount> previous,
    required int daysCompared,
  }) {
    if (daysCompared < minDays) return null;

    Map<int?, CategoryAmount> fold(List<CategoryAmount> rows) {
      final out = <int?, CategoryAmount>{};
      for (final row in rows) {
        final key = row.categoryId;
        final existing = out[key];
        out[key] = existing == null
            ? row
            : CategoryAmount(
                categoryId: key,
                name: existing.name ?? row.name,
                emoji: existing.emoji ?? row.emoji,
                colorValue: existing.colorValue != 0
                    ? existing.colorValue
                    : row.colorValue,
                totalMinor: existing.totalMinor + row.totalMinor,
              );
      }
      return out;
    }

    final cur = fold(current);
    final prev = fold(previous);
    final curTotal = cur.values.fold<int>(0, (a, b) => a + b.totalMinor);
    final prevTotal = prev.values.fold<int>(0, (a, b) => a + b.totalMinor);
    if (curTotal <= 0 || prevTotal <= 0) return null;

    final shifts = <CategoryShift>[];
    for (final key in {...cur.keys, ...prev.keys}) {
      final c = cur[key];
      final p = prev[key];
      final curMinor = c?.totalMinor ?? 0;
      final prevMinor = p?.totalMinor ?? 0;
      final absDelta = (curMinor - prevMinor).abs();
      if (absDelta < minDeltaMinor) continue;
      if (prevMinor > 0 && absDelta * 100 < prevMinor * minPercentOfPrevious) {
        continue;
      }
      shifts.add(
        CategoryShift(
          categoryName: c?.name ?? p?.name,
          categoryEmoji: c?.emoji ?? p?.emoji,
          categoryColorValue: (c?.colorValue ?? 0) != 0
              ? c!.colorValue
              : (p?.colorValue ?? 0),
          currentMinor: curMinor,
          previousMinor: prevMinor,
        ),
      );
    }
    if (shifts.isEmpty) return null;

    shifts.sort((a, b) {
      final byDelta = b.absDeltaMinor.compareTo(a.absDeltaMinor);
      if (byDelta != 0) return byDelta;
      return (a.categoryName ?? '').compareTo(b.categoryName ?? '');
    });
    return MonthRecap(
      shifts: List.unmodifiable(shifts.take(maxRows)),
      daysCompared: daysCompared,
    );
  }
}
