import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/entity_badge.dart';
import '../../core/widgets/profile_avatar.dart';
import '../../core/widgets/snack.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/app_database.dart' show Profile, Reminder;
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart' show TxWithRefs;
import '../../domain/models/enums.dart';
import '../../domain/models/home_summary.dart';
import '../../domain/models/month_recap.dart';
import '../../domain/models/reminder_math.dart';
import '../../domain/models/spend_forecast.dart';
import '../../domain/services/greeting.dart';
import '../profile/profile_page.dart';
import '../settings/settings_screen.dart';
import '../settings/theme_controller.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../shell/shell_providers.dart';
import '../dashboard/dashboard_providers.dart';
import '../dashboard/dashboard_section.dart';
import '../reminders/bill_calendar_screen.dart';
import '../reminders/reminder_ui.dart';
import '../reminders/reminders_providers.dart';
import '../reminders/reminders_screen.dart';
import '../sms_capture/sms_capture_providers.dart';
import '../sms_capture/sms_capture_screen.dart';
import '../budgets/budgets_screen.dart';
import '../tips/tip_card.dart';
import '../tips/tips_controller.dart';
import 'home_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(homeSummaryProvider);
    final recap = ref.watch(monthRecapProvider).asData?.value;
    final recent = ref.watch(recentTxProvider);
    final profile = ref.watch(profileProvider);
    final now = DateTime.now();
    final scheme = Theme.of(context).colorScheme;
    final topInset = MediaQuery.paddingOf(context).top;
    // The header is a real title row, not just SafeArea padding: grow the
    // toolbar with the text scale so a 200% font never clips the name.
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1.0).clamp(1.0, 2.5);
    final barHeight = 64 + (textScale - 1) * 44;

    return Scaffold(
      body: RefreshIndicator(
        // Pull-to-refresh starts below the pinned bar, not behind it.
        edgeOffset: topInset + barHeight,
        onRefresh: () async {
          ref.invalidate(homeSummaryProvider);
          ref.invalidate(monthRecapProvider);
          ref.invalidate(recentTxProvider);
          ref.invalidate(dashProvider);
          // Pull-to-refresh also rotates the tip (no consecutive repeat).
          await ref.read(tipsControllerProvider.notifier).next();
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverAppBar(
              pinned: true,
              automaticallyImplyLeading: false,
              toolbarHeight: barHeight,
              titleSpacing: 16,
              // Translucent so the page scrolls beneath the bar while the
              // header stays readable and never collides with the clock.
              backgroundColor: scheme.surface.withValues(alpha: 0.92),
              surfaceTintColor: Colors.transparent,
              scrolledUnderElevation: 0,
              elevation: 0,
              shape: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                  width: 0.5,
                ),
              ),
              systemOverlayStyle:
                  Theme.of(context).brightness == Brightness.dark
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark,
              title: _Header(profile: profile.value, now: now),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              sliver: SliverList.list(
                children: [
                  summary.when(
                    loading: () => const _SummarySkeleton(),
                    error: (e, _) => Text('Could not load summary: $e'),
                    data: (s) => _SafeToSpendHero(s: s),
                  ),
                  const SizedBox(height: 12),
                  const _ToolsRow(),
                  if (recap != null) ...[
                    const SizedBox(height: 12),
                    _MonthRecapCard(recap: recap),
                  ],
                  const SizedBox(height: 12),
                  // Kept above the (tall) dashboard so it mounts on the first
                  // frame: cold-open rotation and the 4-hour timer must run
                  // even when the lower part of Home is still off-screen.
                  const TipCardHost(),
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
                            icon: Icons.receipt_long_outlined,
                            title: 'No transactions yet',
                            message:
                                'Tap the + button — adding an expense takes 3 taps and under 5 seconds.',
                          )
                        : Column(
                            children: [
                              for (final row in rows)
                                _TxRow(
                                  item: row,
                                  onTap: () => QuickEntrySheet.show(
                                    context,
                                    editing: row,
                                  ),
                                ),
                              const SizedBox(height: 4),
                            ],
                          ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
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
    final str = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final theme = ref.watch(themeControllerProvider);
    final name = profile?.name ?? '';
    final greeting = timeGreeting(now.hour);
    final displayName = name.trim().isEmpty ? 'there' : name.trim();

    // Compact header: avatar | two single-line rows (greeting, name) | icons.
    // Each text row ellipsizes so a long name or 200% text never wraps to a
    // third line or squeezes the avatar / actions.
    return Row(
      children: [
        GestureDetector(
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const ProfilePage())),
          // ProfileAvatar renders the Hero itself (heroTag), so don't wrap it.
          child: ProfileAvatar(
            profile: profile,
            fallbackName: displayName,
            size: 44,
            heroTag: 'profile-avatar',
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$greeting,',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
              Text(
                displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: str.privacyTooltip,
          visualDensity: VisualDensity.compact,
          onPressed: () => ref
              .read(themeControllerProvider.notifier)
              .setPrivacy(!theme.privacyMode),
          icon: Icon(theme.privacyMode ? Icons.visibility_off : Icons.visibility),
        ),
        const _RemindersBell(),
        IconButton(
          tooltip: str.settingsTooltip,
          visualDensity: VisualDensity.compact,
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
    final t = AppStrings.of(context);
    final rows = ref.watch(remindersProvider).asData?.value ?? const [];
    final sections = ReminderSections.from(rows, DateTime.now());
    return IconButton(
      tooltip: t.remindersTooltip,
      onPressed: () => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const RemindersScreen())),
      icon: Badge.count(
        count: sections.dueCount,
        isLabelVisible: sections.dueCount > 0,
        child: const Icon(Icons.notifications_none_rounded),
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

/// "Safe to Spend" hero card — replaces the old _SummaryCard.
/// Shows the primary "safe per day" figure prominently, with mini stats below.
class _SafeToSpendHero extends StatelessWidget {
  final HomeSummary s;
  const _SafeToSpendHero({required this.s});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final safe = s.safePerDayMinor;
    final hasBudget = s.hasBudget;
    final daysLeft = s.daysLeft;

    // Color coding: green if positive, amber if low, red if zero/negative.
    final safeColor = safe > 0
        ? (hasBudget
              ? (safe * daysLeft >= s.budgetMinor * 0.3
                    ? palette.success
                    : palette.warning)
              : palette.success)
        : palette.danger;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _showBreakdown(context, s),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: safeColor.withAlpha(60)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: "Safe to spend" + budget status chip
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                t.safeToSpend,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AmountText(
                                safe,
                                style: TextStyle(
                                  fontSize: 36,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.0,
                                  color: safeColor,
                                  fontFeatures: AppType.moneyFeatures,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                t.perDay,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (hasBudget) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: safeColor.withAlpha(20),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: safeColor.withAlpha(80)),
                      ),
                      child: Text(
                        t.daysLeft(s.daysLeft),
                        style: TextStyle(
                          color: safeColor,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              // Mini stats row
              Row(
                children: [
                  Expanded(
                    child: _MiniStat(
                      label: t.income,
                      value: s.incomeMinor,
                      icon: Icons.arrow_downward_rounded,
                      iconColor: palette.success,
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: t.spend,
                      value: s.expenseMinor,
                      icon: Icons.arrow_upward_rounded,
                      iconColor: palette.danger,
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: t.savings,
                      value: s.savingsMinor,
                      icon: Icons.savings_outlined,
                      iconColor: s.savingsMinor >= 0
                          ? palette.success
                          : palette.danger,
                    ),
                  ),
                  if (hasBudget)
                    Expanded(
                      child: _MiniStat(
                        label: t.budgetLeft,
                        value: (s.budgetMinor - s.expenseMinor).clamp(
                          0,
                          s.budgetMinor,
                        ),
                        icon: Icons.account_balance_wallet_outlined,
                        iconColor: safeColor,
                      ),
                    ),
                ],
              ),
              if (s.forecast case final f?) ...[
                const SizedBox(height: 14),
                _ForecastLine(forecast: f),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "At this pace" month-end estimate (roadmap B1).
///
/// Purely informational and always labelled as an estimate ("≈" + a basis
/// line naming the days used). Sits inside the hero's InkWell, so tapping it
/// opens the same breakdown sheet, which spells out the formula. Respects
/// privacy mode and reads as one TalkBack sentence.
class _ForecastLine extends ConsumerWidget {
  final SpendForecast forecast;
  const _ForecastLine({required this.forecast});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final amount = privacy ? '₹••••' : Money.inr(forecast.projectedMinor);
    return Semantics(
      label: t.forecastSemantic(amount, forecast.daysElapsed),
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.trending_up_rounded,
                size: 16,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.forecastAtPace(amount),
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t.forecastBasis(forecast.daysElapsed),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "What changed this month" recap (roadmap B2).
///
/// Read-only card comparing category spending with the same days last month.
/// Factual tone only: arrows and amounts, no red/green judgement and no
/// "overspending" wording. Respects privacy mode and hides itself whenever
/// [MonthRecap.maybe] returns null (never rendered empty).
class _MonthRecapCard extends ConsumerWidget {
  final MonthRecap recap;
  const _MonthRecapCard({required this.recap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.compare_arrows_rounded,
                  size: 18,
                  color: scheme.primary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t.recapTitle,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            t.recapBasis(recap.daysCompared),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11.5,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 8),
          for (final shift in recap.shifts)
            _RecapRow(shift: shift, privacy: privacy),
        ],
      ),
    );
  }
}

class _RecapRow extends StatelessWidget {
  final CategoryShift shift;
  final bool privacy;
  const _RecapRow({required this.shift, required this.privacy});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final rawName = shift.categoryName?.trim();
    final name = (rawName == null || rawName.isEmpty)
        ? t.recapUncategorised
        : rawName;
    final rawEmoji = shift.categoryEmoji?.trim();
    final emoji = (rawEmoji == null || rawEmoji.isEmpty) ? '❔' : rawEmoji;
    final amount = privacy ? '₹••••' : Money.inr(shift.absDeltaMinor);
    final more = shift.deltaMinor > 0;
    final change = more ? t.recapMore(amount) : t.recapLess(amount);
    return Semantics(
      container: true,
      label: t.recapSemanticRow(name, change),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            EntityBadge(
              emoji: emoji,
              label: name,
              colorValue: shift.categoryColorValue,
              seed: shift.categoryName?.hashCode ?? 0,
              size: 36,
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Text(
                  name,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 1),
                      child: Icon(
                        more
                            ? Icons.arrow_upward_rounded
                            : Icons.arrow_downward_rounded,
                        size: 14,
                        color: more ? scheme.onSurfaceVariant : scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Text(
                        change,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Breakdown of how the daily safe-to-spend figure was derived.
void _showBreakdown(BuildContext context, HomeSummary s) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (context) {
      final scheme = Theme.of(context).colorScheme;
      final t = AppStrings.of(context);
      Widget row(String label, int value, {bool negative = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13.5,
                ),
              ),
            ),
            AmountText(
              negative ? -value : value,
              withSign: negative,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ],
        ),
      );
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.breakdownTitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t.close,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              t.breakdownExplain(s.daysLeft, s.monthLabel),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
            const Divider(height: 24),
            row(t.breakdownIncome, s.incomeMinor),
            if (s.openingBalanceMinor > 0)
              row(t.breakdownOpeningBalance, s.openingBalanceMinor),
            row(t.breakdownSpent, s.expenseMinor, negative: true),
            if (s.committedMinor > 0)
              row(
                t.breakdownCommitted,
                s.committedMinor,
                negative: true,
              ),
            if (s.savingsTargetMinor > 0)
              row(t.breakdownSavingsTarget, s.savingsTargetMinor, negative: true),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.breakdownLeftToSpend,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                AmountText(
                  s.remainingMinor,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t.breakdownPerDay(s.daysLeft),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                ),
                AmountText(
                  s.safePerDayMinor,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            if (s.remainingMinor < 0) ...[
              const Divider(height: 24),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.belowZeroWarning,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: scheme.onErrorContainer,
                              fontSize: 13.5,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            t.belowZeroAction,
                            style: TextStyle(
                              color: scheme.onErrorContainer,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (s.forecast case final f?) ...[
              const Divider(height: 24),
              Text(
                t.forecastSheetTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                t.forecastSheetExplain,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.forecastSheetRow(f.daysElapsed, f.totalDays),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Text(
                    '≈ ',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 14,
                    ),
                  ),
                  Flexible(
                    child: AmountText(
                      f.projectedMinor,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      );
    },
  );
}

/// Compact stat used in the hero card.
class _MiniStat extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final Color iconColor;

  const _MiniStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 13, color: iconColor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: AmountText(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
          ),
        ),
      ],
    );
  }
}

/// Quick-action tool buttons row (below the hero).
class _ToolsRow extends ConsumerWidget {
  const _ToolsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    // The Play build has no SMS permission, so the same sheet is a paste
    // importer. Label it honestly instead of offering a scan that cannot run.
    final importOnly =
        ref.watch(smsInboxCapabilityProvider).asData?.value == false;

    final tools = [
      _ToolItem(
        label: t.addExpense,
        icon: Icons.add_circle_outline_rounded,
        color: scheme.primary,
        onTap: () => QuickEntrySheet.show(context, initialKind: TxKind.expense),
      ),
      _ToolItem(
        label: t.addIncome,
        icon: Icons.add_circle_outline_rounded,
        color: palette.success,
        onTap: () => QuickEntrySheet.show(context, initialKind: TxKind.income),
      ),
      _ToolItem(
        label: importOnly ? t.importSms : t.scanSms,
        icon: importOnly ? Icons.content_paste_go_rounded : Icons.sms_outlined,
        color: palette.warning,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => SmsCaptureScreen())),
      ),
      _ToolItem(
        label: t.navBudgets,
        icon: Icons.account_balance_wallet_outlined,
        color: palette.gold,
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const BudgetsScreen())),
      ),
    ];

    // The cards live in a horizontal list, so their height must be bounded.
    // Grow it with the label's scaled line height so the cards never overflow
    // at large accessibility text sizes (e.g. 200%).
    final textScale = MediaQuery.of(context).textScaler.scale(100) / 100;
    final lineHeight = DefaultTextStyle.of(context).style.height ?? 1.4;
    final rowHeight = 44 + 6 + 11.5 * lineHeight * textScale + 20 + 8;

    return ShaderMask(
      // Fade the right edge so it reads as "more to scroll" instead of a
      // clipped card.
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Colors.white, Colors.white, Colors.transparent],
        stops: [0.0, 0.88, 1.0],
      ).createShader(rect),
      blendMode: BlendMode.dstIn,
      child: SizedBox(
        height: rowHeight,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          itemCount: tools.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) => tools[i],
        ),
      ),
    );
  }
}

class _ToolItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ToolItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 88,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withAlpha(20),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpcomingStrip extends ConsumerWidget {
  const _UpcomingStrip();

  void _open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const RemindersScreen()));

  void _openCalendar(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const BillCalendarScreen()));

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
    final t = AppStrings.of(context);
    final rows = ref.watch(remindersProvider).asData?.value ?? const [];
    final sections = ReminderSections.from(rows, DateTime.now());
    final upcoming = sections.upcoming;

    if (upcoming.isEmpty) {
      return InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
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
              IconButton(
                tooltip: t.billCalendarTitle,
                visualDensity: VisualDensity.compact,
                onPressed: () => _openCalendar(context),
                icon: Icon(
                  Icons.calendar_month_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
              ),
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
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () => _open(context),
                child: Text(
                  upcoming.length > 3
                      ? 'See all ${upcoming.length}'
                      : 'See all',
                ),
              ),
              IconButton(
                tooltip: t.billCalendarTitle,
                visualDensity: VisualDensity.compact,
                onPressed: () => _openCalendar(context),
                icon: Icon(
                  Icons.calendar_month_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
              ),
            ],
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
    final palette = AppPalette.of(context);
    final accent = overdue ? palette.danger : scheme.primary;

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
                  child: EmojiIcon(
                    reminder.kind.emoji,
                    size: 18,
                    color: accent,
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
                              ? palette.danger
                              : scheme.onSurfaceVariant,
                          fontSize: 11.5,
                          fontWeight: overdue
                              ? FontWeight.w600
                              : FontWeight.w400,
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
                      color: overdue ? palette.danger : scheme.onSurface,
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
    final palette = AppPalette.of(context);
    final tx = item.tx;
    final cat = item.category;
    final acc = item.account;
    final isIncome = tx.kind == TxKind.income;
    final isTransfer = tx.kind == TxKind.transfer;
    final emoji = cat?.emoji ?? acc?.emoji ?? '💸';
    final badgeLabel = cat?.name ?? acc?.name ?? 'Expense';
    final colorValue = cat?.colorValue ?? acc?.colorValue ?? 0;
    final seed = cat?.id ?? acc?.id ?? 0;
    final title = tx.merchant?.isNotEmpty == true
        ? tx.merchant!
        : cat?.name ??
              tx.note ??
              (isTransfer
                  ? 'Transfer'
                  : isIncome
                  ? 'Income'
                  : 'Expense');
    final subtitle =
        '${acc?.name ?? ''}  •  ${AppDate.keyToShort(tx.dateKey)}${isTransfer ? '  ⇄' : ''}';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            EntityBadge(
              emoji: emoji,
              label: badgeLabel,
              colorValue: colorValue,
              seed: seed,
              size: 42,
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
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14.5,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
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
                color: isIncome ? palette.success : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
