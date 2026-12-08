import '../db/app_database.dart';
import 'transaction_repository.dart';
import '../../domain/models/enums.dart';

/// A detected recurring pattern from transaction history.
class RecurringPattern {
  final String merchant;
  final int? categoryId;
  final int amountMinor;
  final TxKind kind;
  final Frequency frequency;
  final int interval; // e.g., 1 for monthly, 2 for bi-weekly
  final DateTime firstDate;
  final DateTime lastDate;
  final int occurrenceCount;
  final double confidence; // 0.0 - 1.0
  final List<DateTime> predictedDates; // Next few predicted occurrences
  final List<Transaction> sourceTransactions;

  const RecurringPattern({
    required this.merchant,
    required this.categoryId,
    required this.amountMinor,
    required this.kind,
    required this.frequency,
    required this.interval,
    required this.firstDate,
    required this.lastDate,
    required this.occurrenceCount,
    required this.confidence,
    required this.predictedDates,
    required this.sourceTransactions,
  });

  /// Human-readable description of the pattern.
  String get description {
    final freqStr = switch (frequency) {
      Frequency.daily => interval == 1 ? 'Daily' : 'Every $interval days',
      Frequency.weekly => interval == 1 ? 'Weekly' : 'Every $interval weeks',
      Frequency.monthly => interval == 1 ? 'Monthly' : 'Every $interval months',
      Frequency.yearly => interval == 1 ? 'Yearly' : 'Every $interval years',
    };
    final kindStr = kind == TxKind.expense ? 'Expense' : 'Income';
    return '$kindStr • $freqStr • ${occurrenceCount}x';
  }

  /// Next predicted date after now.
  DateTime? get nextPredictedDate {
    final now = DateTime.now();
    for (final d in predictedDates) {
      if (d.isAfter(now)) return d;
    }
    return predictedDates.isNotEmpty ? predictedDates.last : null;
  }
}

/// Service that detects recurring transaction patterns and suggests reminders.
class RecurringDetectionService {
  final TransactionRepository _txRepo;

  RecurringDetectionService(this._txRepo);

  /// Analyzes transactions for recurring patterns.
  ///
  /// [lookbackDays] - how far back to analyze (default 365 days)
  /// [minOccurrences] - minimum occurrences to consider a pattern (default 3)
  /// [maxAmountVariance] - max % variance in amount (default 0.05 = 5%)
  Future<List<RecurringPattern>> detectPatterns({
    int lookbackDays = 365,
    int minOccurrences = 3,
    double maxAmountVariance = 0.05,
  }) async {
    // `inRange` uses an exclusive upper bound, so add a day to include today's
    // transactions (otherwise a pattern whose newest hit is today is missed).
    final endKey = AppDateKeys.of(
      DateTime.now().add(const Duration(days: 1)),
    );
    final startKey = AppDateKeys.of(
      DateTime.now().subtract(Duration(days: lookbackDays)),
    );

    final allTx = await _txRepo.inRange(startKey, endKey);

    // Group by merchant + category + kind + approximate amount
    final groups = _groupTransactions(allTx, maxAmountVariance);

    final patterns = <RecurringPattern>[];

    for (final group in groups.values) {
      if (group.length < minOccurrences) continue;

      final pattern = _analyzeGroup(group, maxAmountVariance);
      if (pattern != null && pattern.confidence >= 0.6) {
        patterns.add(pattern);
      }
    }

    // Sort by confidence (highest first), then by recency
    patterns.sort((a, b) {
      final c = b.confidence.compareTo(a.confidence);
      if (c != 0) return c;
      return b.lastDate.compareTo(a.lastDate);
    });

    return patterns;
  }

  /// Groups transactions by merchant, category, kind, and approximate amount.
  Map<String, List<Transaction>> _groupTransactions(
    List<TxWithRefs> txs,
    double maxAmountVariance,
  ) {
    final groups = <String, List<Transaction>>{};

    for (final txRef in txs) {
      final tx = txRef.tx;
      if (tx.deletedAt != null) continue;
      // Future-dated rows are plans, not evidence of a recurring bill.
      if (tx.occurredAt > DateTime.now().millisecondsSinceEpoch) continue;

      // Create a grouping key: merchant|categoryId|kind|amountBucket
      final merchant = tx.merchant?.trim().toLowerCase() ?? '';
      final categoryId = tx.categoryId ?? -1;
      final kind = tx.kind.index;
      final amountBucket = _amountBucket(tx.amountMinor, maxAmountVariance);

      final key = '$merchant|$categoryId|$kind|$amountBucket';
      groups.putIfAbsent(key, () => []).add(tx);
    }

    return groups;
  }

  /// Buckets amount to handle small variations (e.g., 999 vs 1000).
  int _amountBucket(int amountMinor, double maxVariance) {
    if (amountMinor == 0) return 0;
    final bucketSize = (amountMinor * maxVariance).round().clamp(1, 1000);
    return (amountMinor / bucketSize).floor() * bucketSize;
  }

  /// Analyzes a group of similar transactions to detect frequency pattern.
  RecurringPattern? _analyzeGroup(
    List<Transaction> txs,
    double maxAmountVariance,
  ) {
    if (txs.length < 3) return null;

    // Sort by date
    txs.sort((a, b) => a.dateKey.compareTo(b.dateKey));

    final dates = txs.map((t) => AppDateKeys.parse(t.dateKey)).toList();

    // Calculate intervals between consecutive transactions
    final intervals = <int>[];
    for (var i = 1; i < dates.length; i++) {
      intervals.add(dates[i].difference(dates[i - 1]).inDays);
    }

    // Find the most common interval pattern
    final frequency = _detectFrequency(intervals);
    if (frequency == null) return null;

    // Verify the pattern holds across the sequence
    final confidence = _calculateConfidence(dates, frequency, maxAmountVariance, txs);
    if (confidence < 0.6) return null;

    // Predict next occurrences
    final predictedDates = _predictNextDates(dates.last, frequency, 6);

    // Calculate average amount
    final avgAmount = (txs.map((t) => t.amountMinor).reduce((a, b) => a + b) / txs.length).round();

    return RecurringPattern(
      merchant: txs.first.merchant?.trim() ?? 'Unknown',
      categoryId: txs.first.categoryId,
      amountMinor: avgAmount,
      kind: txs.first.kind,
      frequency: frequency.$1,
      interval: frequency.$2,
      firstDate: dates.first,
      lastDate: dates.last,
      occurrenceCount: txs.length,
      confidence: confidence,
      predictedDates: predictedDates,
      sourceTransactions: txs,
    );
  }

  /// Detects frequency from day intervals. Returns (Frequency, interval) or null.
  (Frequency, int)? _detectFrequency(List<int> intervals) {
    if (intervals.isEmpty) return null;

    // Count occurrences of each interval
    final counts = <int, int>{};
    for (final d in intervals) {
      counts[d] = (counts[d] ?? 0) + 1;
    }

    // Find the most common interval
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final mostCommonInterval = sorted.first.key;
    final consistency = sorted.first.value / intervals.length;

    if (consistency < 0.5) return null; // Not consistent enough

    // Map to frequency enum
    if (mostCommonInterval >= 28 && mostCommonInterval <= 35) {
      return (Frequency.monthly, 1);
    }
    if (mostCommonInterval >= 56 && mostCommonInterval <= 70) {
      return (Frequency.monthly, 2);
    }
    if (mostCommonInterval >= 84 && mostCommonInterval <= 98) {
      return (Frequency.monthly, 3);
    }
    if (mostCommonInterval == 7) {
      return (Frequency.weekly, 1);
    }
    if (mostCommonInterval == 14) {
      return (Frequency.weekly, 2);
    }
    if (mostCommonInterval == 1) {
      return (Frequency.daily, 1);
    }
    if (mostCommonInterval >= 365 && mostCommonInterval <= 370) {
      return (Frequency.yearly, 1);
    }
    if (mostCommonInterval >= 180 && mostCommonInterval <= 185) {
      return (Frequency.monthly, 6); // Semi-annual
    }

    // For other intervals, approximate to monthly
    final months = (mostCommonInterval / 30.44).round();
    if (months >= 1 && months <= 12) {
      return (Frequency.monthly, months);
    }

    return null;
  }

  /// Calculates confidence score for a detected pattern.
  double _calculateConfidence(
    List<DateTime> dates,
    (Frequency, int) frequency,
    double maxAmountVariance,
    List<Transaction> txs,
  ) {
    double score = 1.0;

    // 1. Interval consistency (40% weight)
    final expectedDays = _frequencyToDays(frequency);
    var intervalMatches = 0;
    for (var i = 1; i < dates.length; i++) {
      final actual = dates[i].difference(dates[i - 1]).inDays;
      final tolerance = (expectedDays * 0.15).round().clamp(2, 5);
      if ((actual - expectedDays).abs() <= tolerance) intervalMatches++;
    }
    final intervalConsistency = intervalMatches / (dates.length - 1);
    score *= 0.4 + 0.6 * intervalConsistency;

    // 2. Amount consistency (30% weight)
    final amounts = txs.map((t) => t.amountMinor).toList();
    final avgAmount = amounts.reduce((a, b) => a + b) / amounts.length;
    var amountMatches = 0;
    for (final amt in amounts) {
      final variance = (amt - avgAmount).abs() / avgAmount;
      if (variance <= maxAmountVariance) amountMatches++;
    }
    final amountConsistency = amountMatches / amounts.length;
    score *= 0.7 + 0.3 * amountConsistency;

    // 3. Minimum occurrences bonus (20% weight)
    final occurrenceBonus = (dates.length / 6).clamp(0.0, 1.0) * 0.2;
    score = score * 0.8 + occurrenceBonus;

    // 4. Recency bonus (10% weight) - more recent patterns are more relevant
    final daysSinceLast = DateTime.now().difference(dates.last).inDays;
    final recencyScore = (1.0 - (daysSinceLast / 365).clamp(0.0, 1.0)) * 0.1;
    score += recencyScore;

    return score.clamp(0.0, 1.0);
  }

  int _frequencyToDays((Frequency, int) freq) {
    switch (freq.$1) {
      case Frequency.daily:
        return freq.$2;
      case Frequency.weekly:
        return freq.$2 * 7;
      case Frequency.monthly:
        return freq.$2 * 30; // Approximate
      case Frequency.yearly:
        return freq.$2 * 365;
    }
  }

  /// Predicts next N occurrences from a base date.
  List<DateTime> _predictNextDates(DateTime base, (Frequency, int) freq, int count) {
    final dates = <DateTime>[];
    var current = base;

    for (var i = 0; i < count; i++) {
      current = _addFrequency(current, freq);
      dates.add(current);
    }

    return dates;
  }

  DateTime _addFrequency(DateTime date, (Frequency, int) freq) {
    switch (freq.$1) {
      case Frequency.daily:
        return date.add(Duration(days: freq.$2));
      case Frequency.weekly:
        return date.add(Duration(days: freq.$2 * 7));
      case Frequency.monthly:
        return _addMonths(date, freq.$2);
      case Frequency.yearly:
        return DateTime(date.year + freq.$2, date.month, date.day);
    }
  }

  DateTime _addMonths(DateTime date, int months) {
    var year = date.year;
    var month = date.month + months;
    while (month > 12) {
      month -= 12;
      year++;
    }
    // Handle day overflow (e.g., Jan 31 + 1 month = Feb 28/29)
    final day = date.day;
    final lastDayOfMonth = DateTime(year, month + 1, 0).day;
    final clampedDay = day > lastDayOfMonth ? lastDayOfMonth : day;
    return DateTime(year, month, clampedDay);
  }

  /// Converts a detected pattern to a Reminder creation parameters.
  Map<String, dynamic> patternToReminderParams(RecurringPattern pattern) {
    final nextDate = pattern.nextPredictedDate ?? DateTime.now();
    final reminderKind = _mapToReminderKind(pattern);

    return {
      'title': pattern.merchant.isEmpty ? 'Recurring ${pattern.kind.name}' : pattern.merchant,
      'kind': reminderKind,
      'dueDate': nextDate,
      'amountMinor': pattern.amountMinor,
      'dueTime': '09:00',
      'leads': [7, 3, 1, 0],
      'repeat': pattern.kind == TxKind.expense ? RepeatKind.monthly : RepeatKind.once,
      'linkType': null,
      'linkId': null,
    };
  }

  ReminderKind _mapToReminderKind(RecurringPattern pattern) {
    final merchant = pattern.merchant.toLowerCase();
    if (merchant.contains('rent') || merchant.contains('lease')) return ReminderKind.rent;
    if (merchant.contains('emi') || merchant.contains('loan')) return ReminderKind.loanEmi;
    if (merchant.contains('card') || merchant.contains('credit')) return ReminderKind.cardDue;
    if (merchant.contains('insurance') || merchant.contains('lic')) return ReminderKind.insurance;
    if (merchant.contains('sip') || merchant.contains('mutual')) return ReminderKind.sip;
    if (merchant.contains('subscript') ||
        merchant.contains('netflix') ||
        merchant.contains('spotify') ||
        merchant.contains('prime')) {
      return ReminderKind.subscription;
    }
    if (merchant.contains('bill') ||
        merchant.contains('electric') ||
        merchant.contains('water') ||
        merchant.contains('gas') ||
        merchant.contains('broadband') ||
        merchant.contains('wifi')) {
      return ReminderKind.bill;
    }
    return ReminderKind.custom;
  }
}
