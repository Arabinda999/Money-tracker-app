import '../../core/formatting/app_date.dart';
import '../../core/i18n/app_strings.dart';
import 'enums.dart';

/// Pure reminder scheduling math — no Flutter, no database.
///
/// Everything here is unit-tested (see `test/reminder_math_test.dart`), which
/// is the only way to be confident about month clamping, snooze overrides and
/// "until paid" nagging without waiting a month on a device.
///
/// Conventions:
/// * Due dates are local calendar days (`DateTime` at midnight).
/// * Fire times are local `DateTime`s parsed from the reminder's "HH:mm".
/// * A reminder's `dueDate` is always the *next open* occurrence. Repeating
///   reminders advance it when marked done, so the UI never has to guess
///   which cycle an `isDone` flag belongs to.
class ReminderMath {
  ReminderMath._();

  /// Labels follow the active app language (like `AppDate`), keeping this
  /// class usable from notifications where no BuildContext exists.
  static AppStrings get _s => AppStrings(AppStrings.currentLanguageCode);

  /// Lead choices offered by the editor: a week, three days, a day, on the day.
  static const List<int> leadOptions = [7, 3, 1, 0];

  /// Never schedule more than this many pending alarms per reminder.
  static const int defaultMaxFires = 40;

  /// How far ahead to schedule. Resynced on every app launch/table change.
  static const int defaultHorizonDays = 60;

  static String _two(int v) => v.toString().padLeft(2, '0');

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime parseDateKey(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  static String dateKey(DateTime d) => AppDate.dateKey(d);

  /// "09:30" → today at 09:30 (seconds zeroed).
  static DateTime parseTime(String hhmm) {
    final parts = hhmm.split(':');
    return DateTime(2000, 1, 1, int.parse(parts[0]), int.parse(parts[1]));
  }

  static String formatTime(String hhmm) {
    final t = parseTime(hhmm);
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final suffix = t.hour < 12 ? _s.timeAm : _s.timePm;
    return '$h12:${_two(t.minute)} $suffix';
  }

  /// The day-of-month the user originally chose. Kept separately so a
  /// February clamp (31 → 28) does not permanently drift a monthly bill.
  static int anchorDayOf(String dueDate) => parseDateKey(dueDate).day;

  /// Clamps [day] into the month's real length (Jan 31 → Feb 28/29).
  static DateTime occurrenceInMonth(int year, int month, int anchorDay) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, anchorDay.clamp(1, lastDay));
  }

  /// Parse "7,3,1,0" → [7, 3, 1, 0] (descending, deduped, valid only).
  static List<int> parseLeads(String csv) {
    final set = <int>{};
    for (final part in csv.split(',')) {
      final v = int.tryParse(part.trim());
      if (v != null && v >= 0 && v <= 30) set.add(v);
    }
    final list = set.toList()..sort((a, b) => b.compareTo(a));
    return list.isEmpty ? const [1, 0] : list;
  }

  static String encodeLeads(Iterable<int> leads) {
    final list = leads.where((l) => l >= 0 && l <= 30).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
    return (list.isEmpty ? const [1, 0] : list).join(',');
  }

  static String leadLabel(int lead) {
    final s = _s;
    return switch (lead) {
      0 => s.reminderOnDay,
      1 => s.reminderOneDayBefore,
      _ => s.reminderDaysBefore(lead),
    };
  }

  /// Whole days from [today] to [due]. Negative means overdue.
  static int daysUntil(DateTime due, DateTime today) =>
      dateOnly(due).difference(dateOnly(today)).inDays;

  static bool isOverdue({
    required DateTime due,
    required bool isDone,
    required DateTime today,
  }) =>
      !isDone && daysUntil(due, today) < 0;

  static String dueLabel(DateTime due, DateTime today) {
    final s = _s;
    final days = daysUntil(due, today);
    if (days < 0) {
      final n = -days;
      return n == 1 ? s.reminderOverdueByOne : s.reminderOverdueByDays(n);
    }
    if (days == 0) return s.loanDueToday;
    if (days == 1) return s.reminderDueTomorrow;
    if (days <= 7) return s.reminderDueInDays(days);
    return s.billCalendarOn(AppDate.fmtDate(due));
  }

  /// Notification bodies prefer a countdown ("Due in N days") for any
  /// future date, and fall back to [dueLabel] when due today or overdue.
  static String notificationDueLabel(DateTime due, DateTime today) {
    final days = daysUntil(due, today);
    final s = _s;
    if (days > 0) {
      return days == 1 ? s.reminderDueInOneDay : s.reminderDueInDays(days);
    }
    return dueLabel(due, today);
  }

  /// Each occurrence's due day, starting at [due] and walking monthly with
  /// [anchorDay] clamping. Used when a repeating reminder is marked done.
  static DateTime nextMonthlyAfter({
    required DateTime due,
    required int anchorDay,
    required DateTime today,
  }) {
    var year = due.year;
    var month = due.month + 1;
    if (month > 12) {
      month = 1;
      year++;
    }
    var next = occurrenceInMonth(year, month, anchorDay);
    // A bill paid several cycles late jumps to the next *future* cycle
    // instead of leaving another overdue row behind.
    var guard = 0;
    while (next.isBefore(dateOnly(today)) && guard++ < 240) {
      month++;
      if (month > 12) {
        month = 1;
        year++;
      }
      next = occurrenceInMonth(year, month, anchorDay);
    }
    return next;
  }

  /// Every notification instant between [now] and now + horizon, sorted.
  ///
  /// * Leads of the current (and future monthly) occurrences fire at `HH:mm`.
  /// * `untilPaid` additionally nags daily at `HH:mm` from the day after the
  ///   due date until marked handled.
  /// * An active snooze always adds one extra fire, overriding nothing (the
  ///   normal lead fires stay scheduled; this one is just extra).
  /// * Once reminders that are done produce nothing.
  static List<DateTime> upcomingFires({
    required String dueDate,
    required int anchorDay,
    required String dueTime,
    required String leadsCsv,
    required RepeatKind repeat,
    required bool isDone,
    required bool isActive,
    required DateTime now,
    DateTime? snoozeUntil,
    bool notificationsEnabled = true,
    int horizonDays = defaultHorizonDays,
    int maxFires = defaultMaxFires,
  }) {
    if (!isActive || !notificationsEnabled) return const [];
    if (repeat == RepeatKind.once && isDone) return const [];

    final due = parseDateKey(dueDate);
    final time = parseTime(dueTime);
    final horizon = now.add(Duration(days: horizonDays));
    final out = <DateTime>[];

    void add(DateTime fire) {
      if (out.length >= maxFires) return;
      if (!fire.isAfter(now)) return;
      if (fire.isAfter(horizon)) return;
      out.add(fire);
    }

    DateTime at(DateTime day) =>
        DateTime(day.year, day.month, day.day, time.hour, time.minute);

    void addLeads(DateTime occurrence) {
      for (final lead in parseLeads(leadsCsv)) {
        add(at(occurrence.subtract(Duration(days: lead))));
      }
    }

    if (repeat == RepeatKind.once) {
      addLeads(due);
    } else if (repeat == RepeatKind.untilPaid) {
      // Before the due date the normal leads apply; afterwards the daily nag
      // covers every day (including future cycles' lead days), so there is no
      // need to generate month-by-month lead fires.
      addLeads(due);
      var day = dateOnly(due).add(const Duration(days: 1));
      final today = dateOnly(now);
      if (day.isBefore(today)) day = today;
      while (!day.isAfter(horizon) && out.length < maxFires) {
        add(at(day));
        day = day.add(const Duration(days: 1));
      }
    } else {
      // Start a month early so a lead that straddles the month boundary is
      // never skipped; the `add` filter removes anything already past.
      final from = dateOnly(now).subtract(const Duration(days: 8));
      var cursor = DateTime(from.year, from.month);
      final firstMonth = DateTime(due.year, due.month);
      if (cursor.isBefore(firstMonth)) cursor = firstMonth;

      var guard = 0;
      while (guard++ < 120) {
        final occurrence =
            occurrenceInMonth(cursor.year, cursor.month, anchorDay);
        final maxLead = ReminderMath.parseLeads(leadsCsv).first;
        // Even the earliest lead of this occurrence is past the horizon.
        if (occurrence.subtract(Duration(days: maxLead)).isAfter(horizon)) {
          break;
        }
        if (!occurrence.isBefore(due)) addLeads(occurrence);
        cursor = DateTime(cursor.year, cursor.month + 1);
      }
    }

    if (notificationsEnabled &&
        snoozeUntil != null &&
        snoozeUntil.isAfter(now) &&
        !snoozeUntil.isAfter(horizon)) {
      out.add(snoozeUntil);
    }

    out.sort();
    // The same minute should never notify twice.
    final seenMinutes = <int>{};
    out.retainWhere((f) => seenMinutes.add(f.millisecondsSinceEpoch ~/ 60000));
    if (out.length > maxFires) out.removeRange(maxFires, out.length);
    return out;
  }
}
