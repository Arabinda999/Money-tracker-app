import 'dart:math' as math;

import '../../core/formatting/app_date.dart';
import 'enums.dart';

/// Pure UPI autopay / mandate scheduling helpers (roadmap B6).
///
/// A mandate has an anchor date, a frequency and (optionally) an amount. Its
/// next debit is always derived from the anchor day-of-month so a month-end
/// anchor never drifts: 31 Jan -> 28/29 Feb -> 31 Mar.
class UpiMandateMath {
  UpiMandateMath._();

  static int monthsPerCycle(MandateFrequency frequency) => switch (frequency) {
    MandateFrequency.monthly => 1,
    MandateFrequency.quarterly => 3,
    MandateFrequency.halfYearly => 6,
    MandateFrequency.yearly => 12,
  };

  /// Date [cycles] cycles after [anchor], keeping the anchor day-of-month and
  /// clamping it to the target month's length. Negative cycles work too.
  static DateTime cycleDate(
    DateTime anchor,
    MandateFrequency frequency,
    int cycles,
  ) {
    final base = AppDate.civil(anchor);
    final total = base.month - 1 + monthsPerCycle(frequency) * cycles;
    final mod = ((total % 12) + 12) % 12;
    final year = base.year + (total - mod) ~/ 12;
    final month = mod + 1;
    final day = math.min(base.day, AppDate.daysInMonth(year, month));
    return DateTime(year, month, day);
  }

  /// First scheduled debit on or after the civil day of [from].
  ///
  /// If [anchor] itself is today or later it is the next debit. Otherwise the
  /// cycle is advanced to the first occurrence on/after [from]; a cycle whose
  /// clamped date lands before [from] (e.g. 31st anchor in February) steps
  /// forward once more.
  static DateTime nextDebitOnOrAfter({
    required DateTime anchor,
    required MandateFrequency frequency,
    required DateTime from,
  }) {
    final start = AppDate.civil(anchor);
    final cut = AppDate.civil(from);
    if (!start.isBefore(cut)) return start;

    // Jump close to the cut month first, then step one cycle at a time so the
    // clamp at month ends is exact rather than arithmetic.
    final monthsApart =
        (cut.year - start.year) * 12 + (cut.month - start.month);
    var cycles = math.max(0, monthsApart ~/ monthsPerCycle(frequency) - 1);
    var candidate = cycleDate(start, frequency, cycles);
    while (candidate.isBefore(cut)) {
      cycles++;
      candidate = cycleDate(start, frequency, cycles);
    }
    return candidate;
  }

  /// Monthly-equivalent amount for the summary (nearest paise). Yearly and
  /// half-yearly mandates are averaged across their months.
  static int monthlyEquivalentMinor(
    int amountMinor,
    MandateFrequency frequency,
  ) {
    if (amountMinor <= 0) return 0;
    return (amountMinor / monthsPerCycle(frequency)).round();
  }

  /// Whole days from civil day [from] to civil day [to] (negative = past).
  static int daysBetween(DateTime from, DateTime to) =>
      AppDate.civil(to).difference(AppDate.civil(from)).inDays;

  /// Lowercase, trimmed, single-spaced key for matching merchant names.
  static String normalizeMerchant(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

/// Explicit autopay words in statement narration or merchant text.
///
/// This is deliberately a keyword check, not recurring-pattern detection: no
/// intervals, clustering or amount history are analysed, so nothing here
/// duplicates `RecurringDetectionService` or the subscription auditor.
final RegExp _mandateMarker = RegExp(
  r'\b(?:autopay|auto[ -]?pay|e-?mandate|mandate|nach|ecs|standing instruction)\b',
  caseSensitive: false,
);

/// True when [text] contains one of the explicit mandate markers.
bool hasMandateMarker(String? text) =>
    text != null && _mandateMarker.hasMatch(text);

/// Minimal imported-statement row needed to suggest a mandate.
class MandateNarration {
  final int transactionId;
  final String? merchant;
  final String? note;
  final int amountMinor;
  final String dateKey;

  const MandateNarration({
    required this.transactionId,
    required this.amountMinor,
    required this.dateKey,
    this.merchant,
    this.note,
  });
}

/// A reviewable suggestion derived from an imported statement row. It is never
/// auto-tracked: the user either tracks it (opening the editor) or dismisses
/// it (remembered on this device).
class UpiMandateSuggestion {
  final String merchant;
  final int amountMinor;
  final String lastSeenDateKey;
  final int transactionId;

  const UpiMandateSuggestion({
    required this.merchant,
    required this.amountMinor,
    required this.lastSeenDateKey,
    required this.transactionId,
  });

  String get key => UpiMandateMath.normalizeMerchant(merchant);
}

/// Extracts reviewable mandate suggestions from imported expense narrations.
class UpiMandateSuggestionEngine {
  UpiMandateSuggestionEngine._();

  /// One suggestion per normalized merchant, using the latest matching row for
  /// the amount, date and transaction id. Merchants already tracked (active
  /// or paused) or dismissed are left out. Inputs are expected to be expense
  /// transactions imported from statements; filtering on kind/source is the
  /// caller's job.
  static List<UpiMandateSuggestion> extract(
    Iterable<MandateNarration> rows, {
    Set<String> trackedMerchants = const {},
    Set<String> dismissedMerchants = const {},
  }) {
    final tracked = trackedMerchants
        .map(UpiMandateMath.normalizeMerchant)
        .toSet();
    final dismissed = dismissedMerchants
        .map(UpiMandateMath.normalizeMerchant)
        .toSet();
    final latest = <String, UpiMandateSuggestion>{};

    for (final row in rows) {
      if (row.amountMinor <= 0) continue;
      if (!hasMandateMarker(row.note) && !hasMandateMarker(row.merchant)) {
        continue;
      }
      final merchant = (row.merchant?.trim().isNotEmpty ?? false)
          ? row.merchant!.trim()
          : (row.note?.trim() ?? '');
      if (merchant.isEmpty) continue;
      final key = UpiMandateMath.normalizeMerchant(merchant);
      if (key.isEmpty || tracked.contains(key) || dismissed.contains(key)) {
        continue;
      }
      final current = latest[key];
      final isNewer =
          current == null ||
          row.dateKey.compareTo(current.lastSeenDateKey) > 0 ||
          (row.dateKey == current.lastSeenDateKey &&
              row.transactionId > current.transactionId);
      if (isNewer) {
        latest[key] = UpiMandateSuggestion(
          merchant: merchant,
          amountMinor: row.amountMinor,
          lastSeenDateKey: row.dateKey,
          transactionId: row.transactionId,
        );
      }
    }

    final out = latest.values.toList()
      ..sort((a, b) {
        final byDate = b.lastSeenDateKey.compareTo(a.lastSeenDateKey);
        if (byDate != 0) return byDate;
        final byName = a.merchant.toLowerCase().compareTo(
          b.merchant.toLowerCase(),
        );
        if (byName != 0) return byName;
        return a.transactionId.compareTo(b.transactionId);
      });
    return List.unmodifiable(out);
  }
}

/// A tracked mandate resolved for display against a reference day.
class UpiMandateSchedule {
  final int id;
  final String merchant;
  final int amountMinor;
  final MandateFrequency frequency;
  final String anchorDateKey;
  final String? note;
  final bool isActive;
  final bool isFromStatement;

  /// First scheduled debit on or after the reference day.
  final DateTime nextDebit;

  const UpiMandateSchedule({
    required this.id,
    required this.merchant,
    required this.amountMinor,
    required this.frequency,
    required this.anchorDateKey,
    required this.nextDebit,
    this.note,
    this.isActive = true,
    this.isFromStatement = false,
  });

  factory UpiMandateSchedule.fromRow({
    required int id,
    required String merchant,
    required int amountMinor,
    required MandateFrequency frequency,
    required String anchorDateKey,
    required String? note,
    required bool isActive,
    required bool isFromStatement,
    required DateTime today,
  }) {
    return UpiMandateSchedule(
      id: id,
      merchant: merchant,
      amountMinor: amountMinor,
      frequency: frequency,
      anchorDateKey: anchorDateKey,
      note: note,
      isActive: isActive,
      isFromStatement: isFromStatement,
      nextDebit: UpiMandateMath.nextDebitOnOrAfter(
        anchor: AppDate.parseKey(anchorDateKey),
        frequency: frequency,
        from: today,
      ),
    );
  }
}

/// Grouped read-only tracker view: active mandates sorted by next debit,
/// paused mandates sorted by merchant, and the active monthly equivalent.
class UpiMandateOverview {
  final List<UpiMandateSchedule> active;
  final List<UpiMandateSchedule> paused;
  final int monthlyEquivalentMinor;

  const UpiMandateOverview._({
    required this.active,
    required this.paused,
    required this.monthlyEquivalentMinor,
  });

  static const empty = UpiMandateOverview._(
    active: [],
    paused: [],
    monthlyEquivalentMinor: 0,
  );

  factory UpiMandateOverview.from(Iterable<UpiMandateSchedule> items) {
    final active = items.where((m) => m.isActive).toList()
      ..sort((a, b) {
        final byDate = a.nextDebit.compareTo(b.nextDebit);
        if (byDate != 0) return byDate;
        final byName = a.merchant.toLowerCase().compareTo(
          b.merchant.toLowerCase(),
        );
        if (byName != 0) return byName;
        return a.id.compareTo(b.id);
      });
    final paused = items.where((m) => !m.isActive).toList()
      ..sort((a, b) {
        final byName = a.merchant.toLowerCase().compareTo(
          b.merchant.toLowerCase(),
        );
        if (byName != 0) return byName;
        return a.id.compareTo(b.id);
      });
    final monthly = active.fold<int>(
      0,
      (sum, m) =>
          sum +
          UpiMandateMath.monthlyEquivalentMinor(m.amountMinor, m.frequency),
    );
    return UpiMandateOverview._(
      active: List.unmodifiable(active),
      paused: List.unmodifiable(paused),
      monthlyEquivalentMinor: monthly,
    );
  }

  bool get isEmpty => active.isEmpty && paused.isEmpty;
  int get activeCount => active.length;
  int get pausedCount => paused.length;
  int get totalCount => active.length + paused.length;
  UpiMandateSchedule? get nextDebit => active.isEmpty ? null : active.first;
}
