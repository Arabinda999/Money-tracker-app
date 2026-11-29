import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/app_database.dart' show Profile, Reminder;
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart' show TxWithRefs;
import '../../domain/models/enums.dart';
import '../../domain/models/home_summary.dart';
import '../../domain/models/reminder_math.dart';
import '../../domain/services/greeting.dart';
import '../settings/settings_screen.dart';
import '../settings/theme_controller.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../shell/shell_providers.dart';
import '../dashboard/dashboard_providers.dart';
import '../dashboard/dashboard_section.dart';
import '../reminders/reminder_ui.dart';
import '../reminders/reminders_providers.dart';
import '../reminders/reminders_screen.dart';
import '../sms_capture/sms_capture_providers.dart';
import '../sms_capture/sms_capture_screen.dart';
import 'home_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(homeSummaryProvider);
    final recent = ref.watch(recentTxProvider);
    final profile = ref.watch(profileProvider);
    final now = DateTime.now();

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(homeSummaryProvider);
          ref.invalidate(recentTxProvider);
          ref.invalidate(dashProvider);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _Header(profile: profile.value, now: now),
              ),
            ),
            const SizedBox(height: 12),
            _TipCard(now: now),
            const SizedBox(height: 12),
            summary.when(
              loading: () => const _SummarySkeleton(),
              error: (e, _) => Text('Could not load summary: $e'),
              data: (s) => _SummaryCard(s: s),
            ),
            const SizedBox(height: 12),
            const DashboardSection(),
            const SizedBox(height: 12),
            const _UpcomingStrip(),
            const SizedBox(height: 8),
            SectionHeader(
              'Recent activity',
              trailing: recent.maybeWhen(
                data: (rows) => rows.isEmpty
                    ? null
                    : TextButton(
                        onPressed: () =>
                            ref.read(tabIndexProvider.notifier).goTo(1),
                        child: const Text('See all'),
                      ),
                orElse: () => null,
              ),
            ),
            recent.when(
              loading: () => const _SummarySkeleton(),
              error: (e, _) => Text('Could not load activity: $e'),
              data: (rows) => rows.isEmpty
                  ? EmptyState(
                      emoji: '🧾',
                      title: 'No transactions yet',
                      message:
                          'Tap the + button — adding an expense takes 3 taps and under 5 seconds.',
                    )
                  : Column(
                      children: [
                        for (final row in rows)
                          _TxRow(item: row, onTap: () => QuickEntrySheet.show(context, editing: row)),
                        const SizedBox(height: 4),
                      ],
                    ),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  final Profile? profile;
  final DateTime now;
  const _Header({required this.profile, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final t = ref.watch(themeControllerProvider);
    final name = profile?.name ?? 'Arabinda';
    final greeting = timeGreeting(now.hour);
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            name.isEmpty ? 'A' : name[0].toUpperCase(),
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: scheme.onPrimaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$greeting, $name',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              Text(
                '${AppDate.fmtWeekday(now)}, ${AppDate.fmtDate(now)}',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Privacy mode',
          onPressed: () =>
              ref.read(themeControllerProvider.notifier).setPrivacy(!t.privacyMode),
          icon: Icon(t.privacyMode ? Icons.visibility_off : Icons.visibility),
        ),
        const _SmsAutoScanBadge(),
        const _RemindersBell(),
        IconButton(
          tooltip: 'Settings',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
          ),
          icon: const Icon(Icons.settings_outlined),
        ),
      ],
    );
  }
}

/// Bell with a live badge: overdue + due-today reminders.
class _RemindersBell extends ConsumerWidget {
  const _RemindersBell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(remindersProvider).asData?.value ?? const [];
    final sections = ReminderSections.from(rows, DateTime.now());
    return IconButton(
      tooltip: 'Reminders',
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const RemindersScreen()),
      ),
      icon: Badge.count(
        count: sections.dueCount,
        isLabelVisible: sections.dueCount > 0,
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}

/// Badge shown when SMS auto-scan finds new payment messages.
/// Opens the SMS capture screen when tapped.
class _SmsAutoScanBadge extends ConsumerWidget {
  const _SmsAutoScanBadge();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final countAsync = ref.watch(smsAutoScanProvider);

    return countAsync.when(
      data: (count) {
        if (count == 0) return const SizedBox.shrink();
        return IconButton(
          tooltip: '$count new payment message${count == 1 ? '' : 's'} found',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SmsCaptureScreen()),
          ),
          icon: Badge.count(
            count: count,
            isLabelVisible: true,
            child: Icon(Icons.sms_outlined, color: scheme.primary),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _TipCard extends StatelessWidget {
  final DateTime now;
  const _TipCard({required this.now});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Text('💡', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              dailyTip(now),
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SummarySkeleton extends StatelessWidget {
  const _SummarySkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 148,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.6),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final HomeSummary s;
  const _SummaryCard({required this.s});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Spent this month • ${s.monthLabel}',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AmountText(
                      s.expenseMinor,
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                      ),
                    ),
                  ],
                ),
              ),
              if (s.hasBudget)
                ProgressRing(fraction: s.budgetUsage)
              else
                Text(
                  'No budget yet',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: 'Income',
                  value: s.incomeMinor,
                  icon: Icons.arrow_downward_rounded,
                  iconColor: AppColors.success,
                ),
              ),
              Expanded(
                child: _Stat(
                  label: 'Savings',
                  value: s.savingsMinor,
                  icon: Icons.savings_outlined,
                  iconColor:
                      s.savingsMinor >= 0 ? AppColors.success : AppColors.danger,
                ),
              ),
              Expanded(
                child: _Stat(
                  label: 'Safe / day',
                  value: s.safePerDayMinor,
                  icon: Icons.speed_rounded,
                  iconColor: scheme.primary,
                  suffix: '/day',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${s.daysLeft} days left in this month',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color iconColor;
  final String suffix;
  const _Stat({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    this.suffix = '',
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: iconColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        AmountText(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        ),
        if (suffix.isNotEmpty)
          Text(
            suffix,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10.5),
          ),
      ],
    );
  }
}

class _UpcomingStrip extends ConsumerWidget {
  const _UpcomingStrip();

  void _open(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const RemindersScreen()),
      );

  Future<void> _markHandled(
    BuildContext context,
    WidgetRef ref,
    Reminder reminder,
  ) async {
    final repo = ref.read(reminderRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repo.markHandled(reminder.id);
    if (!context.mounted) return;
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
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final rows = ref.watch(remindersProvider).asData?.value ?? const [];
    final sections = ReminderSections.from(rows, DateTime.now());
    final upcoming = sections.upcoming;

    if (upcoming.isEmpty) {
      return InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              const Text('🗓️', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'No upcoming dues — add a reminder for EMIs, bills or card dates.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12.5,
                    height: 1.35,
                  ),
                ),
              ),
              Icon(Icons.add_alert_outlined,
                  size: 18, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      );
    }

    final shown = upcoming.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Upcoming',
          trailing: TextButton(
            onPressed: () => _open(context),
            child: Text(upcoming.length > 3
                ? 'See all ${upcoming.length}'
                : 'See all'),
          ),
        ),
        for (final reminder in shown)
          _DueRow(
            reminder: reminder,
            now: DateTime.now(),
            onTap: () => _open(context),
            onMarkPaid: () => _markHandled(context, ref, reminder),
          ),
      ],
    );
  }
}

class _DueRow extends StatelessWidget {
  final Reminder reminder;
  final DateTime now;
  final VoidCallback onTap;
  final VoidCallback onMarkPaid;

  const _DueRow({
    required this.reminder,
    required this.now,
    required this.onTap,
    required this.onMarkPaid,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final due = ReminderMath.parseDateKey(reminder.dueDate);
    final overdue = ReminderMath.isOverdue(
      due: due,
      isDone: reminder.isDone,
      today: now,
    );
    final label = ReminderMath.dueLabel(due, now);
    final accent = overdue ? AppColors.danger : scheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.13),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    reminder.kind.emoji,
                    style: const TextStyle(fontSize: 17),
                  ),
                ),
                const SizedBox(width: 10),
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
                          fontSize: 13.5,
                        ),
                      ),
                      Text(
                        overdue
                            ? '$label · ${reminder.kind.label}'
                            : '${label.replaceFirst('Due ', '')}'
                                ' · ${ReminderMath.formatTime(reminder.dueTime)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: overdue
                              ? AppColors.danger
                              : scheme.onSurfaceVariant,
                          fontSize: 11.5,
                          fontWeight:
                              overdue ? FontWeight.w600 : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                if (reminder.amountMinor > 0)
                  AmountText(
                    reminder.amountMinor,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                      color: overdue ? AppColors.danger : scheme.onSurface,
                    ),
                  ),
                IconButton(
                  tooltip: 'Mark paid / done',
                  visualDensity: VisualDensity.compact,
                  onPressed: onMarkPaid,
                  icon: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 22,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  final TxWithRefs item;
  final VoidCallback onTap;
  const _TxRow({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tx = item.tx;
    final cat = item.category;
    final acc = item.account;
    final isIncome = tx.kind == TxKind.income;
    final isTransfer = tx.kind == TxKind.transfer;
    final emoji = cat?.emoji ?? acc?.emoji ?? '💸';
    final title = tx.merchant?.isNotEmpty == true
        ? tx.merchant!
        : cat?.name ?? tx.note ?? (isTransfer ? 'Transfer' : isIncome ? 'Income' : 'Expense');
    final subtitle =
        '${acc?.name ?? ''}  •  ${AppDate.keyToShort(tx.dateKey)}${isTransfer ? '  ⇄' : ''}';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Color(cat?.colorValue ?? acc?.colorValue ?? 0xFF90A4AE)
                    .withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(emoji, style: const TextStyle(fontSize: 19)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AmountText(
              tx.amountMinor,
              withSign: isIncome,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
                color: isIncome ? AppColors.success : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
