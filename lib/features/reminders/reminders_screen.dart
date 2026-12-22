import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/app_database.dart' show Reminder;
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/reminder_math.dart';
import 'bill_calendar_screen.dart';
import 'reminder_editor_sheet.dart';
import 'reminder_ui.dart';
import 'reminders_providers.dart';

/// Reminders: list by urgency, a month calendar of every due date, and quick
/// mark-paid with Undo. Notifications themselves are scheduled in the
/// background by [ReminderScheduler]; this screen only edits rows.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  bool _showCalendar = false;
  late DateTime _month;
  late DateTime _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month, 1);
    _selectedDay = ReminderMath.dateOnly(now);
  }

  Future<void> _markHandled(Reminder reminder) async {
    final repo = ref.read(reminderRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repo.markHandled(reminder.id);
    HapticFeedback.mediumImpact();
    if (!mounted) return;
    showSnack(
      messenger,
      snack(
        reminder.repeat == RepeatKind.once
            ? 'Marked done'
            : 'Marked paid — next cycle scheduled',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.restore(reminder),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(remindersProvider);
    final now = DateTime.now();
    final t = AppStrings.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reminders'),
        actions: [
          IconButton(
            tooltip: _showCalendar ? 'Show list' : 'Show calendar',
            onPressed: () => setState(() => _showCalendar = !_showCalendar),
            icon: Icon(
              _showCalendar
                  ? Icons.view_agenda_outlined
                  : Icons.calendar_month_outlined,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (value) {
              if (value == 'tips') _showReliabilityGuide(context);
              if (value == 'billCalendar') {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BillCalendarScreen(),
                  ),
                );
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'tips',
                child: Text('Keep reminders reliable'),
              ),
              PopupMenuItem(
                value: 'billCalendar',
                child: Text(t.billCalendarTitle),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: 'New reminder',
        onPressed: () => ReminderEditorSheet.show(context),
        child: const Icon(Icons.add_alert_outlined),
      ),
      body: rows.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load reminders: $e')),
        data: (list) {
          final sections = ReminderSections.from(list, now);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
            children: [
              const _NotificationHealth(),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: EmptyState(
                    emoji: '🔔',
                    title: 'No reminders yet',
                    message:
                        'Add rent, EMI, card bills or renewals. They fire offline, '
                        'on time, even after a reboot.',
                    action: FilledButton.icon(
                      onPressed: () => ReminderEditorSheet.show(context),
                      icon: const Icon(Icons.add_alert_outlined),
                      label: const Text('Add a reminder'),
                    ),
                  ),
                )
              else if (_showCalendar) ...[
                const SizedBox(height: 8),
                _MonthCalendar(
                  month: _month,
                  selected: _selectedDay,
                  rows: list,
                  onMonthChanged: (month) => setState(() => _month = month),
                  onSelect: (day) => setState(() => _selectedDay = day),
                ),
                const SizedBox(height: 14),
                SectionHeader(
                  _selectedDay == ReminderMath.dateOnly(now)
                      ? 'Today · ${AppDate.fmtDate(_selectedDay)}'
                      : 'Due ${AppDate.fmtDate(_selectedDay)}',
                  trailing: TextButton(
                    onPressed: () => ReminderEditorSheet.show(
                      context,
                      initialDate: _selectedDay,
                    ),
                    child: const Text('Add'),
                  ),
                ),
                _dayList(
                  list.where(
                    (r) => r.dueDate == ReminderMath.dateKey(_selectedDay),
                  ),
                  now,
                  emptyMessage: 'Nothing due on this day.',
                ),
              ] else ...[
                const SizedBox(height: 8),
                if (sections.isEmpty)
                  const EmptyState(
                    emoji: '🔔',
                    title: 'No reminders',
                    message: 'Add one to get a nudge before it is due.',
                  ),
                if (sections.overdue.isNotEmpty)
                  _section(
                    'Overdue',
                    sections.overdue,
                    now,
                    accent: AppColors.danger,
                  ),
                if (sections.today.isNotEmpty)
                  _section('Today', sections.today, now),
                if (sections.next7.isNotEmpty)
                  _section('Next 7 days', sections.next7, now),
                if (sections.later.isNotEmpty)
                  _section('Later', sections.later, now),
                if (sections.paused.isNotEmpty)
                  _section('Paused', sections.paused, now),
                if (sections.done.isNotEmpty)
                  _section('Done', sections.done, now, done: true),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _dayList(
    Iterable<Reminder> rows,
    DateTime now, {
    required String emptyMessage,
  }) {
    final list = rows.toList()..sort((a, b) => a.dueTime.compareTo(b.dueTime));
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(
          emptyMessage,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 13,
          ),
        ),
      );
    }
    return Column(
      children: [
        for (final r in list)
          _ReminderTile(
            reminder: r,
            now: now,
            onTap: () => ReminderEditorSheet.show(context, editing: r),
            onToggleDone: () => _markHandled(r),
          ),
      ],
    );
  }

  Widget _section(
    String title,
    List<Reminder> rows,
    DateTime now, {
    Color? accent,
    bool done = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          rows.length == 1 ? title : '$title · ${rows.length}',
          trailing: accent == null
              ? null
              : Icon(Icons.priority_high_rounded, size: 16, color: accent),
        ),
        for (final r in rows)
          _ReminderTile(
            reminder: r,
            now: now,
            done: done,
            onTap: () => ReminderEditorSheet.show(context, editing: r),
            onToggleDone: done
                ? () => ref.read(reminderRepoProvider).reopen(r.id)
                : () => _markHandled(r),
          ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _ReminderTile extends StatelessWidget {
  final Reminder reminder;
  final DateTime now;
  final bool done;
  final VoidCallback onTap;
  final VoidCallback onToggleDone;

  const _ReminderTile({
    required this.reminder,
    required this.now,
    required this.onTap,
    required this.onToggleDone,
    this.done = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final due = ReminderMath.parseDateKey(reminder.dueDate);
    final label = ReminderMath.dueLabel(due, now);
    final overdue = ReminderMath.isOverdue(
      due: due,
      isDone: reminder.isDone,
      today: now,
    );
    final muted = done || !reminder.isActive;
    final accent = overdue ? AppColors.danger : scheme.primary;
    final time = ReminderMath.formatTime(reminder.dueTime);

    return Opacity(
      opacity: muted ? 0.55 : 1,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.13),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      reminder.kind.emoji,
                      style: const TextStyle(fontSize: 20),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          reminder.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: overdue
                                      ? AppColors.danger
                                      : scheme.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: overdue
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            Text(
                              ' · $time',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        if (reminder.snoozeUntil != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Snoozed until '
                            '${TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(reminder.snoozeUntil!)).format(context)}',
                            style: TextStyle(
                              color: scheme.tertiary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (reminder.amountMinor > 0)
                        AmountText(
                          reminder.amountMinor,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                            color: overdue
                                ? AppColors.danger
                                : scheme.onSurface,
                          ),
                        ),
                      if (reminder.repeat != RepeatKind.once)
                        Text(
                          reminder.repeat.shortLabel,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                  IconButton(
                    tooltip: done ? 'Reopen' : 'Mark paid / done',
                    onPressed: onToggleDone,
                    icon: Icon(
                      done
                          ? Icons.check_circle_rounded
                          : Icons.check_circle_outline_rounded,
                      color: done ? AppColors.success : scheme.onSurfaceVariant,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthCalendar extends StatelessWidget {
  final DateTime month;
  final DateTime selected;
  final List<Reminder> rows;
  final ValueChanged<DateTime> onMonthChanged;
  final ValueChanged<DateTime> onSelect;

  const _MonthCalendar({
    required this.month,
    required this.selected,
    required this.rows,
    required this.onMonthChanged,
    required this.onSelect,
  });

  List<Reminder> _onDay(DateTime day) => [
    for (final r in rows)
      if (r.dueDate == ReminderMath.dateKey(day)) r,
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = ReminderMath.dateOnly(DateTime.now());
    final leading = month.weekday - 1; // Monday-first
    final days = DateTime(month.year, month.month + 1, 0).day;
    final cells = leading + days;
    final total = ((cells + 6) ~/ 7) * 7;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                onPressed: () =>
                    onMonthChanged(DateTime(month.year, month.month - 1, 1)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '${AppDate.monthsLong[month.month - 1]} ${month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                onPressed: () =>
                    onMonthChanged(DateTime(month.year, month.month + 1, 1)),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          Row(
            children: [
              for (final w in AppDate.weekdaysShort)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 0.92,
            ),
            itemCount: total,
            itemBuilder: (context, index) {
              final dayNum = index - leading + 1;
              if (dayNum < 1 || dayNum > days) return const SizedBox();
              final day = DateTime(month.year, month.month, dayNum);
              final dayRows = _onDay(day);
              final hasOverdue = dayRows.any(
                (r) =>
                    !r.isDone &&
                    ReminderMath.daysUntil(
                          ReminderMath.parseDateKey(r.dueDate),
                          today,
                        ) <
                        0,
              );
              final isSelected =
                  ReminderMath.dateKey(day) == ReminderMath.dateKey(selected);
              final isToday =
                  ReminderMath.dateKey(day) == ReminderMath.dateKey(today);

              return InkWell(
                onTap: () => onSelect(day),
                borderRadius: BorderRadius.circular(30),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? scheme.primary
                            : isToday
                            ? scheme.primaryContainer
                            : null,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$dayNum',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: isSelected || isToday
                              ? FontWeight.w800
                              : FontWeight.w500,
                          color: isSelected
                              ? scheme.onPrimary
                              : isToday
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (dayRows.isNotEmpty)
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: hasOverdue
                              ? AppColors.danger
                              : dayRows.every((r) => r.isDone)
                              ? scheme.outline
                              : scheme.primary,
                          shape: BoxShape.circle,
                        ),
                      )
                    else
                      const SizedBox(height: 5),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Notifications + exact-alarm health, with one-tap fixes. Android delay is
/// the number-one reason reminders "don't work", so this is deliberately
/// visible instead of buried in settings.
class _NotificationHealth extends ConsumerStatefulWidget {
  const _NotificationHealth();

  @override
  ConsumerState<_NotificationHealth> createState() =>
      _NotificationHealthState();
}

class _NotificationHealthState extends ConsumerState<_NotificationHealth>
    with WidgetsBindingObserver {
  bool? _notifications;
  bool? _exact;
  bool _busy = false;

  /// True once the user has tapped the fix action. If the OS still says no,
  /// the banner adds the exact Settings path instead of repeating itself.
  bool _triedNotifications = false;
  bool _triedExact = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The user may have flipped a permission in Android Settings and returned.
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final scheduler = ref.read(reminderSchedulerProvider);
    final notifications = await scheduler.areNotificationsEnabled();
    final exact = await scheduler.canScheduleExact();
    if (!mounted) return;
    setState(() {
      _notifications = notifications;
      _exact = exact;
    });
  }

  Future<void> _enableNotifications() async {
    setState(() {
      _busy = true;
      _triedNotifications = true;
    });
    try {
      await ref.read(reminderSchedulerProvider).requestNotifications();
    } catch (e) {
      // Some OEMs throw instead of showing the prompt; fall through to the
      // manual Settings instructions.
      debugPrint('notification permission request failed: $e');
    }
    await _load();
    if (mounted) {
      setState(() => _busy = false);
      // Permission granted → schedule everything that was waiting.
      ref.invalidate(remindersProvider);
    }
  }

  Future<void> _enableExact() async {
    setState(() {
      _busy = true;
      _triedExact = true;
    });
    try {
      await ref.read(reminderSchedulerProvider).requestExactAlarms();
    } catch (e) {
      // Android 14+ can refuse to show the dialog; the banner then points to
      // the Alarms & reminders settings screen.
      debugPrint('exact-alarm permission request failed: $e');
    }
    await _load();
    if (mounted) {
      setState(() => _busy = false);
      ref.invalidate(remindersProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final banners = <Widget>[];

    if (_notifications == false) {
      banners.add(
        _Banner(
          icon: Icons.notifications_off_outlined,
          color: AppColors.warning,
          title: 'Notifications are off',
          message:
              'Reminders will not alert you. Allow notifications for '
              'Dhan Diary.'
              '${_triedNotifications ? ' If no prompt appeared, open Settings → '
                        'Apps → Dhan Diary → Notifications and allow them.' : ''}',
          actionLabel: _busy ? null : 'Enable',
          onAction: _busy ? null : _enableNotifications,
        ),
      );
    } else if (_exact == false) {
      banners.add(
        _Banner(
          icon: Icons.alarm_outlined,
          color: scheme.primary,
          title: 'Allow exact alarms',
          message:
              'Android may delay reminders by minutes. Allow "Alarms & '
              'reminders" for this app.'
              '${_triedExact ? ' Android 14+ may not show a dialog: open '
                        'Settings → Apps → Dhan Diary → Alarms & reminders, then '
                        'return here.' : ''}',
          actionLabel: _busy ? null : 'Allow',
          onAction: _busy ? null : _enableExact,
        ),
      );
    }

    if (banners.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (final banner in banners) ...[banner, const SizedBox(height: 10)],
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _Banner({
    required this.icon,
    required this.color,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  message,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

void _showReliabilityGuide(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (context) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Keep reminders reliable',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Dhan Diary schedules alarms on your phone — no internet or '
              'account involved. Android can still delay them when battery '
              'saving is aggressive.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 13,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            const _TipLine(
              icon: Icons.notifications_active_outlined,
              title: 'Allow notifications',
              body:
                  'Android 13+: Settings → Apps → Dhan Diary → Notifications → Allow.',
            ),
            const _TipLine(
              icon: Icons.alarm_on_outlined,
              title: 'Allow alarms & reminders',
              body:
                  'Android 12+: Settings → Apps → Special access → Alarms & reminders → Allow.',
            ),
            const _TipLine(
              icon: Icons.battery_saver_outlined,
              title: 'Battery: unrestricted',
              body:
                  'Settings → Apps → Dhan Diary → Battery → Unrestricted (or Don\'t optimize).',
            ),
            const SizedBox(height: 8),
            Text(
              'Aggressive phone brands',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const _TipLine(
              icon: Icons.phone_android_outlined,
              title: 'Xiaomi / Redmi / POCO',
              body:
                  'Security → Autostart → allow. Battery saver → No restrictions. '
                  'Lock Dhan Diary in the recent-apps screen.',
            ),
            const _TipLine(
              icon: Icons.phone_android_outlined,
              title: 'Samsung',
              body:
                  'Battery → Background usage limits → Never sleeping apps → add '
                  'Dhan Diary.',
            ),
            const _TipLine(
              icon: Icons.phone_android_outlined,
              title: 'Oppo / Vivo / Realme / OnePlus',
              body:
                  'Allow Auto-start and background activity; set battery to '
                  'Don\'t optimize / Unrestricted.',
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Got it'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TipLine extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _TipLine({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                Text(
                  body,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
