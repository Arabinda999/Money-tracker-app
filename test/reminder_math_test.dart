import 'package:flutter_test/flutter_test.dart';

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:dhan_diary/domain/models/enums.dart';
import 'package:dhan_diary/domain/models/reminder_math.dart';

DateTime dt(int y, int m, int d, [int h = 0, int min = 0]) =>
    DateTime(y, m, d, h, min);

List<DateTime> fires({
  String due = '2026-11-21',
  int? anchor,
  String time = '09:00',
  String leads = '1,0',
  RepeatKind repeat = RepeatKind.once,
  bool done = false,
  bool active = true,
  DateTime? snooze,
  DateTime? now,
  bool enabled = true,
  int horizon = 60,
  int max = 40,
}) =>
    ReminderMath.upcomingFires(
      dueDate: due,
      anchorDay: anchor ?? ReminderMath.anchorDayOf(due),
      dueTime: time,
      leadsCsv: leads,
      repeat: repeat,
      isDone: done,
      isActive: active,
      notificationsEnabled: enabled,
      now: now ?? dt(2026, 11, 19, 10),
      snoozeUntil: snooze,
      horizonDays: horizon,
      maxFires: max,
    );

void main() {
  group('leads', () {
    test('parses, dedupes and sorts descending', () {
      expect(ReminderMath.parseLeads('3, 7,3,0,abc,-2,99'), [7, 3, 0]);
    });

    test('falls back to 1,0 when empty', () {
      expect(ReminderMath.parseLeads(''), [1, 0]);
      expect(ReminderMath.parseLeads('nonsense'), [1, 0]);
    });

    test('encodes descending', () {
      expect(ReminderMath.encodeLeads({0, 7, 1}), '7,1,0');
      expect(ReminderMath.encodeLeads(const []), '1,0');
    });

    test('labels', () {
      expect(ReminderMath.leadLabel(0), 'On the day');
      expect(ReminderMath.leadLabel(1), '1 day before');
      expect(ReminderMath.leadLabel(7), '7 days before');
    });
  });

  group('month clamping', () {
    test('Jan 31 clamps to Feb 28 in 2026 and Feb 29 in 2028', () {
      final feb26 = ReminderMath.occurrenceInMonth(2026, 2, 31);
      expect(feb26, dt(2026, 2, 28));
      final feb28 = ReminderMath.occurrenceInMonth(2028, 2, 31);
      expect(feb28, dt(2028, 2, 29));
    });

    test('clamps to 30-day months', () {
      expect(ReminderMath.occurrenceInMonth(2026, 4, 31), dt(2026, 4, 30));
    });

    test('nextMonthlyAfter preserves the anchor day after a clamp', () {
      // Due Jan 31, marked done on Jan 31 → Feb 28, not Feb 31.
      expect(
        ReminderMath.nextMonthlyAfter(
          due: dt(2026, 1, 31),
          anchorDay: 31,
          today: dt(2026, 1, 31),
        ),
        dt(2026, 2, 28),
      );
      // Next cycle starts from the anchor again → Mar 31 (no drift to 28th).
      expect(
        ReminderMath.nextMonthlyAfter(
          due: dt(2026, 2, 28),
          anchorDay: 31,
          today: dt(2026, 2, 28),
        ),
        dt(2026, 3, 31),
      );
    });

    test('paying a stale bill jumps to the next future cycle', () {
      // Due 21 Sep, paid 19 Nov → next open occurrence is 21 Nov.
      expect(
        ReminderMath.nextMonthlyAfter(
          due: dt(2026, 9, 21),
          anchorDay: 21,
          today: dt(2026, 11, 19),
        ),
        dt(2026, 11, 21),
      );
      // Paying on the due day advances a full month.
      expect(
        ReminderMath.nextMonthlyAfter(
          due: dt(2026, 11, 21),
          anchorDay: 21,
          today: dt(2026, 11, 21),
        ),
        dt(2026, 12, 21),
      );
    });
  });

  group('once', () {
    test('fires on each lead day at the chosen time', () {
      expect(
        fires(
          leads: '7,3,1,0',
          time: '09:30',
          now: dt(2026, 11, 10, 10),
        ),
        [
        dt(2026, 11, 14, 9, 30),
        dt(2026, 11, 18, 9, 30),
        dt(2026, 11, 20, 9, 30),
        dt(2026, 11, 21, 9, 30),
      ]);
    });

    test('past fire times are skipped', () {
      expect(
        fires(due: '2026-11-19', leads: '1,0', time: '09:00'),
        isEmpty, // 09:00 already passed at "now" 10:00
      );
      expect(
        fires(due: '2026-11-19', leads: '1,0', time: '18:00'),
        [dt(2026, 11, 19, 18)],
      );
    });

    test('done once reminders produce nothing', () {
      expect(fires(done: true), isEmpty);
    });

    test('paused reminders produce nothing', () {
      expect(fires(active: false), isEmpty);
    });

    test('disabling notifications produces nothing', () {
      expect(fires(enabled: false), isEmpty);
    });
  });

  group('monthly', () {
    test('rolls forward each month at the same time', () {
      expect(
        fires(repeat: RepeatKind.monthly, leads: '1,0'),
        [
          dt(2026, 11, 20, 9),
          dt(2026, 11, 21, 9),
          dt(2026, 12, 20, 9),
          dt(2026, 12, 21, 9),
          // 19 Nov + 60 days = 18 Jan, so January is outside the horizon.
        ],
      );
    });

    test('clamps February but returns to the anchor in March', () {
      final f = fires(
        due: '2026-01-31',
        repeat: RepeatKind.monthly,
        leads: '0',
        now: dt(2026, 1, 1),
        horizon: 100,
      );
      expect(f, [
        dt(2026, 1, 31, 9),
        dt(2026, 2, 28, 9),
        dt(2026, 3, 31, 9),
      ]);
    });

    test('an overdue monthly cycle still schedules the next cycle', () {
      final f = fires(
        due: '2026-09-21',
        repeat: RepeatKind.monthly,
        leads: '1,0',
      );
      expect(f, [
        dt(2026, 11, 20, 9),
        dt(2026, 11, 21, 9),
        dt(2026, 12, 20, 9),
        dt(2026, 12, 21, 9),
      ]);
    });
  });

  group('until paid', () {
    test('nags daily after the due date until handled', () {
      final f = fires(
        due: '2026-11-21',
        repeat: RepeatKind.untilPaid,
        leads: '0',
        horizon: 10,
      );
      expect(f, [
        dt(2026, 11, 21, 9),
        dt(2026, 11, 22, 9),
        dt(2026, 11, 23, 9),
        dt(2026, 11, 24, 9),
        dt(2026, 11, 25, 9),
        dt(2026, 11, 26, 9),
        dt(2026, 11, 27, 9),
        dt(2026, 11, 28, 9),
        dt(2026, 11, 29, 9),
      ]);
    });

    test('a past due date starts nagging from today, not the past', () {
      final f = fires(
        due: '2026-11-10',
        repeat: RepeatKind.untilPaid,
        leads: '1,0',
        now: dt(2026, 11, 19, 10),
        horizon: 2,
      );
      expect(f, [
        // Today's 09:00 nag is already past; tomorrow starts the sequence.
        dt(2026, 11, 20, 9),
        dt(2026, 11, 21, 9),
      ]);
    });
  });

  group('snooze', () {
    test('adds one sorted fire before the lead fires', () {
      final f = fires(
        snooze: dt(2026, 11, 19, 15),
      );
      expect(f, [
        dt(2026, 11, 19, 15),
        dt(2026, 11, 20, 9),
        dt(2026, 11, 21, 9),
      ]);
    });

    test('past snoozes are ignored', () {
      final f = fires(snooze: dt(2026, 11, 19, 8));
      expect(f, [dt(2026, 11, 20, 9), dt(2026, 11, 21, 9)]);
    });
  });

  group('labels', () {
    final today = dt(2026, 11, 19);

    test('overdue / today / tomorrow / soon / later', () {
      expect(ReminderMath.dueLabel(dt(2026, 11, 18), today),
          'Overdue by 1 day');
      expect(ReminderMath.dueLabel(dt(2026, 11, 12), today),
          'Overdue by 7 days');
      expect(ReminderMath.dueLabel(dt(2026, 11, 19), today), 'Due today');
      expect(ReminderMath.dueLabel(dt(2026, 11, 20), today), 'Due tomorrow');
      expect(ReminderMath.dueLabel(dt(2026, 11, 24), today), 'Due in 5 days');
      expect(ReminderMath.dueLabel(dt(2026, 11, 30), today),
          'Due 30 Nov 2026');
      expect(ReminderMath.dueLabel(dt(2027, 1, 5), today), 'Due 5 Jan 2027');
    });

    test('localised labels follow the active language', () {
      addTearDown(() => AppStrings.currentLanguageCode = 'en');
      final hi = AppStrings('hi');
      final or = AppStrings('or');

      AppStrings.currentLanguageCode = 'hi';
      expect(
        ReminderMath.dueLabel(dt(2026, 11, 18), today),
        hi.reminderOverdueByOne,
      );
      expect(ReminderMath.dueLabel(dt(2026, 11, 19), today), hi.loanDueToday);
      expect(
        ReminderMath.dueLabel(dt(2026, 11, 20), today),
        hi.reminderDueTomorrow,
      );
      expect(
        ReminderMath.dueLabel(dt(2026, 11, 24), today),
        hi.reminderDueInDays(5),
      );
      expect(
        ReminderMath.dueLabel(dt(2026, 11, 30), today),
        hi.billCalendarOn('30 नव 2026'),
      );
      expect(ReminderMath.leadLabel(0), hi.reminderOnDay);
      expect(ReminderMath.leadLabel(1), hi.reminderOneDayBefore);
      expect(ReminderMath.leadLabel(7), hi.reminderDaysBefore(7));
      expect(ReminderMath.formatTime('09:05'), '9:05 ${hi.timeAm}');
      expect(
        ReminderMath.notificationDueLabel(dt(2026, 11, 20), today),
        hi.reminderDueInOneDay,
      );
      expect(
        ReminderMath.notificationDueLabel(dt(2026, 11, 24), today),
        hi.reminderDueInDays(5),
      );
      expect(
        ReminderMath.notificationDueLabel(dt(2026, 11, 19), today),
        hi.loanDueToday,
      );

      AppStrings.currentLanguageCode = 'or';
      expect(
        ReminderMath.dueLabel(dt(2026, 11, 20), today),
        or.reminderDueTomorrow,
      );
      expect(ReminderMath.leadLabel(0), or.reminderOnDay);
      expect(ReminderMath.formatTime('21:30'), '9:30 ${or.timePm}');
      expect(
        ReminderMath.notificationDueLabel(dt(2027, 1, 5), today),
        or.reminderDueInDays(47),
      );

      AppStrings.currentLanguageCode = 'en';
      expect(ReminderMath.dueLabel(dt(2026, 11, 20), today), 'Due tomorrow');
      expect(
        ReminderMath.notificationDueLabel(dt(2026, 11, 20), today),
        'Due in 1 day',
      );
      expect(
        ReminderMath.notificationDueLabel(dt(2026, 11, 24), today),
        'Due in 5 days',
      );
      expect(
        ReminderMath.notificationDueLabel(dt(2026, 11, 18), today),
        'Overdue by 1 day',
      );
      expect(
        ReminderMath.notificationDueLabel(dt(2027, 1, 5), today),
        'Due in 47 days',
      );
    });

    test('isOverdue ignores done rows', () {
      expect(
        ReminderMath.isOverdue(
            due: dt(2026, 11, 1), isDone: false, today: today),
        isTrue,
      );
      expect(
        ReminderMath.isOverdue(
            due: dt(2026, 11, 1), isDone: true, today: today),
        isFalse,
      );
      expect(
        ReminderMath.isOverdue(
            due: dt(2026, 11, 19), isDone: false, today: today),
        isFalse,
      );
    });
  });

  test('maxFires caps and keeps the earliest fires', () {
    final f = fires(
      due: '2026-11-21',
      repeat: RepeatKind.untilPaid,
      leads: '0',
      horizon: 60,
      max: 5,
    );
    expect(f, [
      dt(2026, 11, 21, 9),
      dt(2026, 11, 22, 9),
      dt(2026, 11, 23, 9),
      dt(2026, 11, 24, 9),
      dt(2026, 11, 25, 9),
    ]);
  });
}
