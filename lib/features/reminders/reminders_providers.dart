import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/app_database.dart' show Reminder;
import '../../data/providers.dart';
import '../../domain/models/reminder_math.dart';
import 'reminder_notifications.dart';

/// Overridden in `main()` with the real Android scheduler (or a fake in tests).
final reminderSchedulerProvider =
    Provider<ReminderScheduler>((ref) => NoopReminderScheduler());

final remindersProvider = StreamProvider<List<Reminder>>(
  (ref) => ref.watch(reminderRepoProvider).watchAll(),
);

/// Reminder rows bucketed exactly the way the Reminders screen lists them.
class ReminderSections {
  final List<Reminder> overdue;
  final List<Reminder> today;
  final List<Reminder> next7;
  final List<Reminder> later;
  final List<Reminder> paused;
  final List<Reminder> done;

  const ReminderSections({
    required this.overdue,
    required this.today,
    required this.next7,
    required this.later,
    required this.paused,
    required this.done,
  });

  static ReminderSections from(List<Reminder> rows, DateTime now) {
    final overdue = <Reminder>[];
    final today = <Reminder>[];
    final next7 = <Reminder>[];
    final later = <Reminder>[];
    final paused = <Reminder>[];
    final done = <Reminder>[];

    for (final r in rows) {
      if (!r.isActive) {
        paused.add(r);
        continue;
      }
      if (r.isDone) {
        done.add(r);
        continue;
      }
      final due = ReminderMath.parseDateKey(r.dueDate);
      final days = ReminderMath.daysUntil(due, now);
      if (days < 0) {
        overdue.add(r);
      } else if (days == 0) {
        today.add(r);
      } else if (days <= 7) {
        next7.add(r);
      } else {
        later.add(r);
      }
    }

    int byDue(Reminder a, Reminder b) => a.dueDate.compareTo(b.dueDate);
    overdue.sort(byDue);
    today.sort(byDue);
    next7.sort(byDue);
    later.sort(byDue);
    paused.sort(byDue);
    done.sort((a, b) => b.dueDate.compareTo(a.dueDate));

    return ReminderSections(
      overdue: overdue,
      today: today,
      next7: next7,
      later: later,
      paused: paused,
      done: done,
    );
  }

  bool get isEmpty =>
      overdue.isEmpty &&
      today.isEmpty &&
      next7.isEmpty &&
      later.isEmpty &&
      paused.isEmpty &&
      done.isEmpty;

  int get dueCount => overdue.length + today.length;

  /// Everything still coming up, soonest first (used by the Home strip and
  /// the bell badge).
  List<Reminder> get upcoming => [
        ...overdue,
        ...today,
        ...next7,
        ...later,
      ];

  int get totalUpcoming => upcoming.length;
}
