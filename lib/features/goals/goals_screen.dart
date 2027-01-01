import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calc/calc.dart';
import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/entity_tone.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/entity_badge.dart';
import '../../core/widgets/scroll_fade.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/roundup_plan.dart';
import '../../domain/models/roundup_reminder.dart';
import '../net_worth/net_worth_providers.dart';
import '../reminders/reminders_providers.dart';
import '../settings/theme_controller.dart';
import 'roundup_providers.dart';

/// Goals list + create wizard. Embedded inside the Assets Hub and also
/// reachable from Home.
class GoalsScreen extends ConsumerWidget {
  final bool embedded;
  const GoalsScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(goalsWithSavedProvider);
    final body = async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load goals: $e'),
        ),
      ),
      data: (rows) => rows.isEmpty
          ? _EmptyGoals(onCreate: (t) => openGoalWizard(context, ref, template: t))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${rows.where((g) => g.goal.status == GoalStatus.active).length} active goals',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => openGoalWizard(context, ref),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(AppStrings.of(context).text('goalNew')),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const _RoundUpCard(),
                const SizedBox(height: 12),
                for (final g in rows) _GoalCard(item: g),
              ],
            ),
    );
    if (embedded) return body;
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.of(context).text('navGoals'))),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openGoalWizard(context, ref),
        icon: const Icon(Icons.add),
        label: Text(AppStrings.of(context).text('goalNew')),
      ),
    );
  }
}

class _EmptyGoals extends StatelessWidget {
  final ValueChanged<GoalTemplate?> onCreate;
  const _EmptyGoals({required this.onCreate});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 96),
      children: [
        EmptyState(
          emoji: '🎯',
          title: AppStrings.of(context).text('goalSetFirst'),
          message: AppStrings.of(context).text('goalSetFirstMsg'),
        ),
        const SizedBox(height: 8),
        Text(
          AppStrings.of(context).text('goalStartTemplate'),
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final t in goalTemplates)
              ActionChip(
                avatar: EmojiIcon(t.emoji, label: t.name, size: 18),
                label: Text(t.name),
                onPressed: () => onCreate(t),
              ),
          ],
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          onPressed: () => onCreate(null),
          icon: const Icon(Icons.add),
          label: Text(AppStrings.of(context).text('goalCreateCustom')),
        ),
        const SizedBox(height: 18),
        const _RoundUpCard(),
      ],
    );
  }
}

class GoalTemplate {
  final String name;
  final String emoji;
  final int targetMinor;
  final int months;

  /// Optional pre-filled monthly contribution (round-up planner, templates).
  final int? plannedMonthlyMinor;

  const GoalTemplate(
    this.name,
    this.emoji,
    this.targetMinor,
    this.months, {
    this.plannedMonthlyMinor,
  });
}

const goalTemplates = [
  GoalTemplate('Emergency fund', '🛟', 30000000, 12), // ₹3,00,000
  GoalTemplate('New phone', '📱', 8000000, 6), // ₹80,000
  GoalTemplate('Vacation', '✈️', 15000000, 10), // ₹1,50,000
  GoalTemplate('Car down payment', '🚗', 50000000, 24), // ₹5,00,000
  GoalTemplate('Home down payment', '🏠', 200000000, 60), // ₹20,00,000
];

/// Finds spare change in this month's expenses: round each one up to the next
/// ₹10/₹20/₹50 and offer to turn the total into a goal. A zero-friction way to
/// start saving without changing any existing habit.
class _RoundUpCard extends ConsumerStatefulWidget {
  const _RoundUpCard();

  @override
  ConsumerState<_RoundUpCard> createState() => _RoundUpCardState();
}

class _RoundUpCardState extends ConsumerState<_RoundUpCard> {
  int _stepMinor = RoundUpPlan.allowedStepsMinor.first;
  bool _reminderEnabled = false;
  bool _savingReminder = false;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(prefsProvider);
    _stepMinor = RoundUpPlan.normalizeStep(
      prefs.getInt(RoundUpPlan.prefsStepKey),
    );
    _reminderEnabled = prefs.getBool(RoundUpReminder.prefsKeyEnabled) ?? false;
    if (_reminderEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          syncRoundUpReminder(
            ref,
            enabled: true,
            privacy: ref.read(themeControllerProvider).privacyMode,
          ),
        );
      });
    }
  }

  void _selectStep(int step) {
    if (step == _stepMinor) return;
    HapticFeedback.selectionClick();
    setState(() => _stepMinor = step);
    unawaited(ref.read(prefsProvider).setInt(RoundUpPlan.prefsStepKey, step));
    if (_reminderEnabled) {
      unawaited(
        syncRoundUpReminder(
          ref,
          enabled: true,
          privacy: ref.read(themeControllerProvider).privacyMode,
          stepMinor: step,
        ),
      );
    }
  }

  Future<void> _toggleReminder(bool value) async {
    if (_savingReminder) return;
    HapticFeedback.selectionClick();
    final strings = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final scheduler = ref.read(reminderSchedulerProvider);
    if (value) {
      var allowed = await scheduler.areNotificationsEnabled();
      if (!allowed) allowed = await scheduler.requestNotifications();
      if (!mounted) return;
      if (!allowed) {
        showSnack(messenger, snack(strings.roundupReminderDenied));
        return;
      }
    }
    setState(() => _savingReminder = true);
    final prefs = ref.read(prefsProvider);
    await prefs.setBool(RoundUpReminder.prefsKeyEnabled, value);
    try {
      await syncRoundUpReminder(
        ref,
        enabled: value,
        privacy: ref.read(themeControllerProvider).privacyMode,
        stepMinor: _stepMinor,
      );
    } catch (e) {
      debugPrint('round-up reminder toggle failed: $e');
    }
    if (!mounted) return;
    setState(() {
      _reminderEnabled = value;
      _savingReminder = false;
    });
  }

  static String _stepLabel(int minor) => Money.inr(minor);

  void _createGoal(RoundUpPlan plan) {
    HapticFeedback.selectionClick();
    final strings = AppStrings.of(context);
    openGoalWizard(
      context,
      ref,
      template: GoalTemplate(
        strings.roundupGoalName,
        '🪙',
        plan.annualTargetMinor,
        12,
        plannedMonthlyMinor: plan.wholeRupeeSavingsMinor,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(roundUpExpensesProvider);
    // Wait for the first snapshot so the card never flashes "No spare change".
    if (!rows.hasValue) return const SizedBox.shrink();
    ref.listen<AsyncValue<List<int>>>(roundUpExpensesProvider, (
      previous,
      next,
    ) {
      if (_reminderEnabled && next.hasValue) {
        unawaited(
          syncRoundUpReminder(
            ref,
            enabled: true,
            privacy: ref.read(themeControllerProvider).privacyMode,
            stepMinor: _stepMinor,
          ),
        );
      }
    });
    final plan = RoundUpPlan.fromExpenses(
      rows.asData?.value ?? const <int>[],
      stepMinor: _stepMinor,
    );
    final scheme = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.savings_outlined, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  strings.roundupTitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            strings.roundupExplainer,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final step in RoundUpPlan.allowedStepsMinor)
                Tooltip(
                  message: strings.roundupStepSemantic(_stepLabel(step)),
                  child: ChoiceChip(
                    label: Text(_stepLabel(step)),
                    selected: step == _stepMinor,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => _selectStep(step),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (plan.hasSavings) ...[
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                AmountText(
                  plan.savingsMinor,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    strings.roundupThisMonth,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              strings.roundupFromExpenses(plan.expenseCount),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: () => _createGoal(plan),
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: Text(strings.roundupCreateGoal),
            ),
          ] else
            Text(
              strings.roundupEmpty,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.4),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              secondary: Icon(
                Icons.notifications_active_outlined,
                size: 20,
                color: scheme.primary,
              ),
              title: Text(
                strings.roundupReminderTitle,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Text(
                strings.roundupReminderSubtitle,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  height: 1.3,
                ),
              ),
              value: _reminderEnabled,
              onChanged: _savingReminder ? null : _toggleReminder,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoalCard extends ConsumerWidget {
  final GoalWithSaved item;
  const _GoalCard({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final s = AppStrings.of(context);
    final g = item.goal;
    final saved = item.savedMinor;
    final now = DateTime.now();
    final deadline = g.deadline == null ? null : DateTime.tryParse(g.deadline!);
    final monthsLeft = deadline == null ? 0 : GoalMath.monthsBetween(now, deadline);
    final gap = (g.targetMinor - saved).clamp(0, g.targetMinor);
    final required = GoalMath.requiredMonthlyMinor(
      gapMinor: gap,
      annualReturnPct: g.expectedReturnPct,
      months: monthsLeft,
    );
    final status = GoalMath.status(
      savedMinor: saved,
      targetMinor: g.targetMinor,
      deadline: deadline,
      requiredMonthlyMinor: required,
      plannedMonthlyMinor: g.plannedMonthlyMinor,
      now: now,
    );
    final progress = GoalMath.progress(
      savedMinor: saved,
      targetMinor: g.targetMinor,
    );
    final eta = GoalMath.etaDate(
      from: now,
      gapMinor: gap,
      monthlyMinor: g.plannedMonthlyMinor > 0 ? g.plannedMonthlyMinor : required,
      annualReturnPct: g.expectedReturnPct,
    );
    final streak = GoalStreaks.current(item.positiveDayKeys, now: now);
    final bestStreak = GoalStreaks.longest(item.positiveDayKeys);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => GoalDetailScreen(goalId: g.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ProgressRing(
                    progress: progress,
                    color: EntityTone.of(context, g.colorValue, seed: g.id)
                        .accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            EmojiIcon(g.emoji, label: g.name, size: 17),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                g.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            AmountText(
                              saved,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              ' of ',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                            ),
                            AmountText(
                              g.targetMinor,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _StatusChip(status: status, palette: palette),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _MetaChip(
                    icon: Icons.calendar_today_outlined,
                    label: deadline == null
                        ? 'No deadline'
                        : monthsLeft <= 0
                            ? 'Due now'
                            : '$monthsLeft mo left',
                  ),
                  _MetaChip(
                    icon: Icons.savings_outlined,
                    label: 'Need ${_rupees(required)}/mo',
                  ),
                  if (eta != null)
                    _MetaChip(
                      icon: Icons.flag_outlined,
                      label: 'ETA ${AppDate.fmtMonthYear(eta)}',
                    ),
                  if (g.isPaused)
                    const _MetaChip(
                      icon: Icons.pause_circle_outline,
                      label: 'Paused',
                    ),
                  if (streak >= 2)
                    _MetaChip(
                      icon: Icons.local_fire_department,
                      label: s.goalStreakDays(streak),
                      highlight: true,
                    )
                  else if (streak == 1)
                    _MetaChip(
                      icon: Icons.local_fire_department,
                      label: s.goalStreakToday,
                      highlight: true,
                    ),
                  if (bestStreak >= 5 && bestStreak != streak)
                    _MetaChip(
                      icon: Icons.emoji_events_outlined,
                      label: s.goalBestStreak(bestStreak),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _rupees(int minor) => Money.inr(minor);

class _ProgressRing extends StatelessWidget {
  final double progress;
  final Color color;
  const _ProgressRing({required this.progress, required this.color});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 46,
      height: 46,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CircularProgressIndicator(
            value: progress,
            strokeWidth: 5,
            backgroundColor:
                Theme.of(context).colorScheme.surfaceContainerHighest,
            color: color,
          ),
          Text(
            '${(progress * 100).round()}%',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final GoalStatusHint status;
  final AppPalette palette;
  const _StatusChip({required this.status, required this.palette});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      GoalStatusHint.onTrack => ('On track', palette.success),
      GoalStatusHint.slightlyBehind => ('Slightly behind', palette.warning),
      GoalStatusHint.behind => ('Behind', palette.danger),
      GoalStatusHint.achieved => ('Achieved', palette.gold),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withAlpha(90)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool highlight;
  const _MetaChip({
    required this.icon,
    required this.label,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = highlight ? scheme.tertiary : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlight ? scheme.tertiaryContainer : scheme.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: accent),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- Wizard ----------------

Future<void> openGoalWizard(
  BuildContext context,
  WidgetRef ref, {
  GoalTemplate? template,
  Goal? editing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => _GoalWizard(template: template, editing: editing),
  );
}

class _GoalWizard extends ConsumerStatefulWidget {
  final GoalTemplate? template;
  final Goal? editing;
  const _GoalWizard({this.template, this.editing});

  @override
  ConsumerState<_GoalWizard> createState() => _GoalWizardState();
}

class _GoalWizardState extends ConsumerState<_GoalWizard> {
  int _step = 0;
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _monthly = TextEditingController();
  final _return = TextEditingController(text: '12');
  final _inflation = TextEditingController(text: '6');
  String _emoji = '🎯';
  DateTime? _deadline;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _name.text = e.name;
      _target.text = (e.targetMinor / 100).toStringAsFixed(0);
      _monthly.text = e.plannedMonthlyMinor > 0
          ? (e.plannedMonthlyMinor / 100).toStringAsFixed(0)
          : '';
      _return.text = e.expectedReturnPct.toStringAsFixed(0);
      _inflation.text = e.inflationPct.toStringAsFixed(0);
      _emoji = e.emoji;
      _deadline = e.deadline == null ? null : DateTime.tryParse(e.deadline!);
    } else if (widget.template != null) {
      final t = widget.template!;
      _name.text = t.name;
      _target.text = (t.targetMinor / 100).toStringAsFixed(0);
      _emoji = t.emoji;
      _deadline = DateTime.now().add(Duration(days: t.months * 30));
      final monthly = t.plannedMonthlyMinor;
      if (monthly != null && monthly > 0) {
        _monthly.text = (monthly / 100).toStringAsFixed(0);
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _monthly.dispose();
    _return.dispose();
    _inflation.dispose();
    super.dispose();
  }

  int get _targetMinor => _parseRupees(_target.text) ?? 0;
  int get _monthlyMinor => _parseRupees(_monthly.text) ?? 0;
  double get _returnPct => double.tryParse(_return.text) ?? 0;
  double get _inflationPct => double.tryParse(_inflation.text) ?? 0;
  int get _monthsLeft => _deadline == null
      ? 0
      : GoalMath.monthsBetween(DateTime.now(), _deadline!);
  int get _required => GoalMath.requiredMonthlyMinor(
        gapMinor: _targetMinor,
        annualReturnPct: _returnPct,
        months: _monthsLeft,
      );
  int get _inflatedTarget => GoalMath.inflationAdjustedTargetMinor(
        targetMinor: _targetMinor,
        annualInflationPct: _inflationPct,
        years: _monthsLeft / 12,
      );

  void _next() {
    if (_step == 0) {
      if (_name.text.trim().isEmpty || _targetMinor <= 0) {
        showSnack(
          ScaffoldMessenger.of(context),
          snack('Add a name and a target above zero'),
        );
        return;
      }
    }
    setState(() => _step++);
  }

  Future<void> _save() async {
    final repo = ref.read(goalRepoProvider);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (widget.editing != null) {
      await repo.update(
        widget.editing!.copyWith(
          name: _name.text.trim(),
          targetMinor: _targetMinor,
          emoji: _emoji,
          deadline: Value(_deadline == null ? null : AppDate.dateKey(_deadline!)),
          expectedReturnPct: _returnPct,
          inflationPct: _inflationPct,
          plannedMonthlyMinor: _monthlyMinor,
        ),
      );
    } else {
      await repo.insert(
        GoalsCompanion.insert(
          name: _name.text.trim(),
          targetMinor: _targetMinor,
          emoji: Value(_emoji),
          deadline: Value(
            _deadline == null ? null : AppDate.dateKey(_deadline!),
          ),
          expectedReturnPct: Value(_returnPct),
          inflationPct: Value(_inflationPct),
          plannedMonthlyMinor: Value(
            _monthlyMinor > 0 ? _monthlyMinor : _required,
          ),
          createdAt: now,
        ),
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        builder: (context, scroll) => Column(
          children: [
            // Scrollable wizard steps with a fade hint when more content is
            // below the fold; Back / Continue stay pinned underneath.
            Expanded(
              child: ScrollFade(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.editing == null ? 'New goal' : 'Edit goal',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          Expanded(
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: i <= _step
                                    ? scheme.primary
                                    : scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          ),
                          if (i < 2) const SizedBox(width: 6),
                        ],
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (_step == 0)
                      ..._stepOne(context)
                    else if (_step == 1)
                      ..._stepTwo(context)
                    else
                      ..._stepThree(context),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(
                  top: BorderSide(color: scheme.outlineVariant, width: 1),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                  child: Row(
                    children: [
                      if (_step > 0)
                        OutlinedButton(
                          onPressed: () => setState(() => _step--),
                          child: Text(AppStrings.of(context).text('onbBack')),
                        ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _step == 2 ? _save : _next,
                        child: Text(
                          _step == 2
                              ? AppStrings.of(context).text('goalCreate')
                              : AppStrings.of(context).text('next'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _stepOne(BuildContext context) => [
        Text(AppStrings.of(context).text('goalWhatSaving')),
        const SizedBox(height: 10),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Goal name',
            hintText: 'e.g. Emergency fund',
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in const [
              '🎯',
              '🛟',
              '📱',
              '✈️',
              '🚗',
              '🏠',
              '🎓',
              '💍',
              '🪙',
            ])
              ChoiceChip(
                label: EmojiIcon(e, label: _name.text, size: 18),
                selected: _emoji == e,
                onSelected: (_) => setState(() => _emoji = e),
              ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _target,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Target amount',
            prefixText: '₹ ',
          ),
          onChanged: (_) => setState(() {}),
        ),
      ];

  List<Widget> _stepTwo(BuildContext context) => [
        Text(AppStrings.of(context).text('goalByWhen')),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _deadline ?? DateTime.now().add(const Duration(days: 365)),
              firstDate: DateTime.now(),
              lastDate: DateTime.now().add(const Duration(days: 365 * 40)),
            );
            if (picked != null) setState(() => _deadline = picked);
          },
          icon: const Icon(Icons.calendar_today_outlined, size: 18),
          label: Text(
            _deadline == null
                ? 'Pick a target date'
                : AppDate.fmtDate(_deadline!),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _return,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Expected return % p.a.',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _inflation,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Inflation % p.a.'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _monthly,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Monthly contribution (optional)',
            prefixText: '₹ ',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        _CalcPreview(
          rows: [
            ('Months left', '$_monthsLeft'),
            ('Required / month', _rupees(_required)),
            ('Inflation-adjusted target', _rupees(_inflatedTarget)),
          ],
        ),
      ];

  List<Widget> _stepThree(BuildContext context) => [
        Text(AppStrings.of(context).text('goalReview')),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  EntityBadge(
                    emoji: _emoji,
                    label: _name.text.trim(),
                    colorValue: 0,
                    seed: _emoji.codeUnitAt(0),
                    size: 34,
                    shape: EntityBadgeShape.rounded,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _name.text.trim(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              _CalcPreview(
                rows: [
                  ('Target', _rupees(_targetMinor)),
                  ('Inflation-adjusted target', _rupees(_inflatedTarget)),
                  ('Target date',
                      _deadline == null ? 'None' : AppDate.fmtDate(_deadline!)),
                  ('Months left', '$_monthsLeft'),
                  ('Expected return', '${_returnPct.toStringAsFixed(1)}%'),
                  ('Required / month', _rupees(_required)),
                  ('Your monthly plan',
                      _monthlyMinor > 0 ? _rupees(_monthlyMinor) : 'Not set'),
                ],
              ),
            ],
          ),
        ),
      ];
}

class _CalcPreview extends StatelessWidget {
  final List<(String, String)> rows;
  const _CalcPreview({required this.rows});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      r.$1,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    r.$2,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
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

int? _parseRupees(String raw) {
  final v = double.tryParse(raw.replaceAll(',', '').trim());
  if (v == null || v < 0) return null;
  return (v * 100).round();
}

// ---------------- Detail ----------------

class GoalDetailScreen extends ConsumerWidget {
  final int goalId;
  const GoalDetailScreen({super.key, required this.goalId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsWithSavedProvider).asData?.value ?? [];
    final item = goals.where((g) => g.goal.id == goalId).firstOrNull;
    if (item == null) {
      return Scaffold(
        appBar: AppBar(title: Text(AppStrings.of(context).text('navGoals'))),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return _GoalDetailBody(item: item);
  }
}

class _GoalDetailBody extends ConsumerWidget {
  final GoalWithSaved item;
  const _GoalDetailBody({required this.item});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final g = item.goal;
    final saved = item.savedMinor;
    final now = DateTime.now();
    final deadline = g.deadline == null ? null : DateTime.tryParse(g.deadline!);
    final monthsLeft = deadline == null ? 0 : GoalMath.monthsBetween(now, deadline);
    final gap = (g.targetMinor - saved).clamp(0, g.targetMinor);
    final required = GoalMath.requiredMonthlyMinor(
      gapMinor: gap,
      annualReturnPct: g.expectedReturnPct,
      months: monthsLeft,
    );
    final progress = GoalMath.progress(
      savedMinor: saved,
      targetMinor: g.targetMinor,
    );
    final contributions =
        ref.watch(goalContributionsProvider(g.id)).asData?.value ?? [];

    return Scaffold(
      appBar: AppBar(
        title: Text(g.name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => openGoalWizard(context, ref, editing: g),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              final repo = ref.read(goalRepoProvider);
              if (v == 'pause') {
                await repo.update(g.copyWith(isPaused: !g.isPaused));
              } else if (v == 'achieve') {
                await repo.setStatus(g.id, GoalStatus.achieved);
                await repo.update(
                  g.copyWith(
                    status: GoalStatus.achieved,
                    achievedAt: Value(AppDate.dateKey(now)),
                  ),
                );
                if (context.mounted) _celebrate(context, g);
              } else if (v == 'delete') {
                await repo.deleteById(g.id);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'pause',
                child: Text(g.isPaused ? 'Resume' : 'Pause'),
              ),
              const PopupMenuItem(value: 'achieve', child: Text('Mark achieved')),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                _ProgressRing(
                  progress: progress,
                  color: EntityTone.of(context, g.colorValue, seed: g.id).accent,
                ),
                const SizedBox(height: 12),
                AmountText(
                  saved,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  'saved of ${_rupees(g.targetMinor)}',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _DetailStat(
                      label: 'Needed / mo',
                      value: _rupees(required),
                    ),
                    _DetailStat(
                      label: 'Months left',
                      value: '$monthsLeft',
                    ),
                    _DetailStat(
                      label: 'Gap',
                      value: _rupees(gap),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _addMoney(context, ref, g, saved, true),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(AppStrings.of(context).text('goalAddMoney')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _addMoney(context, ref, g, saved, false),
                        icon: const Icon(Icons.remove, size: 18),
                        label: Text(AppStrings.of(context).text('goalWithdraw')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionHeader('History'),
          if (contributions.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No contributions yet.',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
            )
          else
            for (final c in contributions)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  c.amountMinor >= 0
                      ? Icons.add_circle_outline
                      : Icons.remove_circle_outline,
                  color: c.amountMinor >= 0
                      ? AppPalette.of(context).success
                      : AppPalette.of(context).danger,
                ),
                title: AmountText(
                  c.amountMinor,
                  withSign: true,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  c.note?.isNotEmpty == true ? c.note! : c.dateKey,
                ),
                trailing: Text(
                  c.dateKey,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Future<void> _addMoney(
    BuildContext context,
    WidgetRef ref,
    Goal g,
    int saved,
    bool add,
  ) async {
    final controller = TextEditingController();
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(add ? 'Add money' : 'Withdraw'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: note,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppStrings.of(context).text('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(add ? AppStrings.of(context).text('addMoney') : AppStrings.of(context).text('goalWithdraw')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final amount = _parseRupees(controller.text);
    if (amount == null || amount <= 0) return;
    if (!add && amount > saved) {
      if (context.mounted) {
        showSnack(
          ScaffoldMessenger.of(context),
          snack('You cannot withdraw more than you saved'),
        );
      }
      return;
    }
    final signed = add ? amount : -amount;
    await ref.read(goalRepoProvider).addContribution(
          GoalContributionsCompanion.insert(
            goalId: g.id,
            amountMinor: signed,
            dateKey: AppDate.dateKey(DateTime.now()),
            note: Value(note.text.trim().isEmpty ? null : note.text.trim()),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    final newSaved = saved + signed;
    final crossed = _crossedMilestone(saved, newSaved, g.targetMinor);
    if (crossed != null && context.mounted) {
      showSnack(
        ScaffoldMessenger.of(context),
        snack('${(crossed * 100).round()}% of ${g.name} reached!'),
      );
    }
    if (newSaved >= g.targetMinor && g.targetMinor > 0) {
      await ref.read(goalRepoProvider).setStatus(g.id, GoalStatus.achieved);
      if (context.mounted) _celebrate(context, g);
    }
  }

  double? _crossedMilestone(int before, int after, int target) {
    if (target <= 0) return null;
    for (final m in const [0.25, 0.5, 0.75, 1.0]) {
      final threshold = (target * m).round();
      if (before < threshold && after >= threshold) return m;
    }
    return null;
  }

  void _celebrate(BuildContext context, Goal g) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            EmojiIcon(g.emoji, label: g.name, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(AppStrings.of(context).text('goalAchievedTitle')),
            ),
          ],
        ),
        content: Text(
          'You reached "${g.name}". That is real progress — take a moment to enjoy it.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppStrings.of(context).text('goalNice')),
          ),
        ],
      ),
    );
  }
}

class _DetailStat extends StatelessWidget {
  final String label;
  final String value;
  const _DetailStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        Text(
          label,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10.5),
        ),
      ],
    );
  }
}

/// Live contributions for one goal.
final goalContributionsProvider =
    StreamProvider.family<List<GoalContribution>, int>((ref, goalId) {
  return ref.watch(goalRepoProvider).watchContributions(goalId);
});
