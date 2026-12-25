import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/profile_avatar.dart';
import '../../core/widgets/snack.dart';
import '../../core/theme/app_theme.dart';
import '../../data/db/app_database.dart' show Profile, Reminder;
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart' show TxWithRefs;
import '../../domain/enums.dart';
import '../../domain/models/home_summary.dart';
import '../../domain/models/month_recap.dart';
import '../../domain/models/reminder_math.dart';
import '../../domain.models.spend_forecast.dart';
import '../../domain.services.greeting.dart';
import '../profile/profile_page.dart';
import '../settings/settings_screen.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../shell/shell_providers.dart';
import '../dashboard/dashboard_providers.dart';
import '../dashboard/dashboard_section.dart';
import '../reminders/bill_calendar_screen.dart';
import '../reminders/reminder_ui.dart';
import '../reminders/reminders_screen.dart';
import '../reminders/reminders_providers.dart';
import '../sms_capture/sms_capture_providers.dart';
import '../sms_capture/sms_capture_screen.dart';
import '../budgets/budgets_screen.dart';
import '../tips/tip_card.dart';
import '../tips/tips_controller.dart';
import 'home_providers.dart';
import '../settings/theme_controller.dart';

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
    final barHeight = 72 + (textScale - 1) * 48;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: Theme.of(context).brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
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
              // === PINNED COMPACT HEADER ===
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

              // === ZONE 1: TODAY (SAFE TO SPEND + QUICK ACTIONS) ===
              SliverToBoxAdapter(
                child: _TodayZone(summary: summary, now: now),
              ),

              // === ZONE 2: THIS MONTH (BUDGET RING + RECAP + CATEGORIES) ===
              SliverToBoxAdapter(
                child: _MonthZone(recap: recap, scheme: scheme),
              ),

              // === ZONE 3: COMING UP (EMIs, CARD DUES, REMINDERS, GOALS) ===
              SliverToBoxAdapter(
                child: _ComingUpZone(now: now),
              ),

              // === FIXED SPACING BELOW CONTENT ===
              const SliverToBoxAdapter(
                child: SizedBox(height: 12),
              ),
              const TipCardHost(),
              const SliverToBoxAdapter(
                child: SizedBox(height: 12),
              ),
              const DashboardSection(),
              const SliverToBoxAdapter(
                child: SizedBox(height: 12),
              ),
              const _UpcomingStrip(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact header with profile avatar that taps to Profile page.
class _Header extends ConsumerWidget {
  final Profile? profile;
  final DateTime now;
  const _Header({required this.profile, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // Avatar button that opens Profile
          GestureDetector(
            onTap: () {
              final navigator = Navigator.of(context);
              navigator.push(
                MaterialPageRoute(
                  builder: (_) => const ProfilePage(),
                ),
              );
            },
            child: ProfileAvatar.cached(
              profile?.photoUrl ?? '',
              radius: 24,
            ),
          ),
          const SizedBox(width: 12),
          // Name + greeting
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Name - use profile name only, no hard-coded strings
                Text(
                  profile?.displayName ?? t.greetingHello,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppType.moneyFeatures,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                // Greeting - localized
                Text(
                  greetingForNow(now),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 13,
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

/// Tip helper for localized greetings.
String greetingForNow(DateTime now) {
  final hour = now.hour;
  if (hour < 12) return 'Good morning';
  if (hour < 17) return 'Good afternoon';
  return 'Good evening';
}

/// Zone 1: Today - safe to spend, today's entries, quick actions.
class _TodayZone extends ConsumerWidget {
  final HomeSummary? summary;
  final DateTime now;
  const _TodayZone({required this.summary, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final safe = summary?.safePerDayMinor ?? 0;
    final income = summary?.incomeMinor ?? 0;
    final spent = summary?.expenseMinor ?? 0;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Safe-to-spend hero with tap breakdown
              _SafeToSpendChip(safe: safe, scheme: scheme),
              const SizedBox(height: 12),

              // Today's entries summary
              Row(
                children: [
                  _StatLabel(
                    label: t.transactionsToday,
                    value: '${summary?.transactionsCount ?? 0}',
                    scheme: scheme,
                  ),
                  const Spacer(),
                  _MoneyIcon(
                    amount: income,
                    colored: true,
                    scheme: scheme,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _StatLabel(
                label: t.amountSpent,
                value: '-${formatAmountMinor(spent)}',
                scheme: scheme,
              ),
              const SizedBox(height: 8),

              // Quick actions row
              Row(
                children: [
                  _QuickActionIcon(
                    icon: Icons.pie_chart,
                    label: t.budget,
                    onTap: () {
                      final navigator = Navigator.of(context);
                      navigator.push(
                        MaterialPageRoute(
                          builder: (_) => const BudgetsScreen(),
                        ),
                      );
                    },
                    scheme: scheme,
                  ),
                  const SizedBox(width: 8),
                  _QuickActionIcon(
                    icon: Icons.insert_chart,
                    label: t.spending,
                    onTap: () {
                      final navigator = Navigator.of(context);
                      navigator.push(
                        MaterialPageRoute(
                          builder: (_) => const DashboardSection(),
                        ),
                      );
                    },
                    scheme: scheme,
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

/// Safe-to-spend chip with color coding.
class _SafeToSpendChip extends ConsumerWidget {
  final int safe;
  final ColorScheme scheme;
  const _SafeToSpendChip({required this.safe, required this.scheme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final safeColor = safe > 0 ? palette.success : palette.danger;

    return Row(
      children: [
        Flexible(
          child: CountUpAnimation(
            endValue: safe.toDouble(),
            formatter: (val) => Money.inr((val * 100).round()),
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              fontFeatures: AppType.moneyFeatures,
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Budget status inline
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: safeColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: safeColor.withValues(alpha: 0.3)),
          ),
          child: Text(
            safe > 0 ? 'Positive' : 'Over budget',
            style: TextStyle(
              color: safeColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// Simple statistic label with icon.
class _StatLabel extends StatelessWidget {
  final String label;
  final String value;
  final ColorScheme scheme;
  const _StatLabel({
    required this.label,
    required this.value,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    return Row(
      children: [
        Icon(
          Icons.calendar_today,
          size: 16,
          color: palette.info,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppType.moneyFeatures,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Money icon with formatted amount.
class _MoneyIcon extends ConsumerWidget {
  final int amount;
  final bool colored;
  final ColorScheme scheme;
  const _MoneyIcon({
    required this.amount,
    required this.colored,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final display = Money.inr(amount, withSymbol: true);
    final color = colored ? (amount >= 0 ? palette.success : scheme.onSurface) : null;
    return CountUpAnimation(
      endValue: amount.toDouble() / 100.0,
      formatter: (val) => Money.inr((val * 100).round()),
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        fontFeatures: AppType.moneyFeatures,
      ),
    );
  }
}

/// Quick action icon button.
class _QuickActionIcon extends ConsumerWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final ColorScheme scheme;
  const _QuickActionIcon({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(icon, color: palette.info, size: 28),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: scheme.onSurface,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Zone 2: This Month - budget ring, income/spent/savings, top categories.
class _MonthZone extends ConsumerWidget {
  final MonthRecap? recap;
  final ColorScheme scheme;
  const _MonthZone({required this.recap, required this.scheme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    if (recap == null) {
      return _MonthSkeleton();
    }
    return Card(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Budget ring + income/spent summary
            _BudgetRing(recap: recap, scheme: scheme),
            const SizedBox(height: 16),

            // Income / Spent / Savings summary row
            _SummaryRow(recap: recap, scheme: scheme),
            const SizedBox(height: 16),

            // Top categories
            _TopCategories(recap: recap, scheme: scheme),
          ],
        ),
      ),
    );
  }
}

/// Budget ring visual + totals.
class _BudgetRing extends ConsumerWidget {
  final MonthRecap recap;
  final ColorScheme scheme;
  const _BudgetRing({
    required this.recap,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final used = recap.spentMinor;
    final income = recap.incomeMinor;
    final budget = recap.budgetMinor;
    final savingsTarget = recap.savingsTargetMinor;

    // Donut data: income - spent = available
    final available = income - used - savingsTarget;

    return Row(
      children: [
        // Donut chart placeholder - will be drawn in Phase 3
        _DonutPlaceholder(
          used: used,
          income: income,
          available: available,
          scheme: scheme,
        ),
        const SizedBox(width: 16),

        // Summary stats
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _BudgetLabel(
                label: t.budgetUsed,
                value: '-${formatAmountMinor(used)}',
                scheme: scheme,
              ),
              const SizedBox(height: 8),
              _BudgetLabel(
                label: t.income,
                value: '+${formatAmountMinor(income)}',
                scheme: scheme,
              ),
              const SizedBox(height: 8),
              _BudgetLabel(
                label: t.savingsTarget,
                value: savingsTarget > 0 ? '+${formatAmountMinor(savingsTarget)}' : '—',
                scheme: scheme,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Budget label.
class _BudgetLabel extends ConsumerWidget {
  final String label;
  final int amount;
  final ColorScheme scheme;
  const _BudgetLabel({
    required this.label,
    required this.amount,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final text = Money.inr(amount, withSymbol: true);
    return Text(
      '$label: $text',
      style: TextStyle(
        color: palette.onSurface,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

/// Donut chart placeholder (Phase 3 will draw real canvas).
class _DonutPlaceholder extends ConsumerWidget {
  final int used;
  final int income;
  final int available;
  final ColorScheme scheme;
  const _DonutPlaceholder({
    required this.used,
    required this.income,
    required this.available,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final total = income;
    final usedPercent = total > 0 ? used / total : 0;

    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Text(
          '${formatAmountMinor(available)}',
          style: TextStyle(
            color: palette.success,
            fontSize: 24,
            fontWeight: FontWeight.w700,
            fontFeatures: AppType.moneyFeatures,
          ),
        ),
      ),
    );
  }
}

/// Income/spent/savings summary row.
class _SummaryRow extends ConsumerWidget {
  final MonthRecap recap;
  final ColorScheme scheme;
  const _SummaryRow({
    required this.recap,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final income = recap.incomeMinor;
    final spent = recap.spentMinor;
    final savings = recap.savingsTargetMinor;

    return Row(
      children: [
        Expanded(
          child: _Pill(
            label: t.income,
            amount: income,
            color: palette.success,
            scheme: scheme,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Pill(
            label: t.spent,
            amount: spent,
            color: palette.danger,
            scheme: scheme,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Pill(
            label: t.savings,
            amount: savings,
            color: palette.warning,
            scheme: scheme,
          ),
        ),
      ],
    );
  }
}

/// Colored pill with amount.
class _Pill extends ConsumerWidget {
  final String label;
  final int amount;
  final Color color;
  final ColorScheme scheme;
  const _Pill({
    required this.label,
    required this.amount,
    required this.color,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final text = Money.inr(amount, withSymbol: true);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.trending_up,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            '$label: $text',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Top categories list.
class _TopCategories extends ConsumerWidget {
  final MonthRecap recap;
  final ColorScheme scheme;
  const _TopCategories({
    required this.recap,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    final categories = recap.topCategories;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.topCategories,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        if (categories.isEmpty) ...[
          Text(
            t.noData,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ] ...[
          ...List.generate(
            categories.length.min(3),
            (i) => _CategoryChip(
              name: categories[i].name,
              amount: categories[i].amount,
              color: paletteColors[i],
              scheme: scheme,
            ),
          ),
        ],
      ],
    );
  }
}

/// Category chip.
class _CategoryChip extends ConsumerWidget {
  final String name;
  final int amount;
  final Color color;
  final ColorScheme scheme;
  const _CategoryChip({
    required this.name,
    required this.amount,
    required this.color,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(
              Icons.trending_up,
              size: 10,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '-${formatAmountMinor(amount)}',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Skeleton for month zone when loading.
class _MonthSkeleton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DonutSkeleton(),
            const SizedBox(height: 16),
            _SummarySkeletonRow(),
            const SizedBox(height: 16),
            _TopCategoriesSkeleton(),
          ],
        ),
      ),
    );
  }
}

/// Donut skeleton.
class _DonutSkeleton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 100,
      height: 100,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }
}

/// Summary skeleton row.
class _SummarySkeletonRow extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: List.generate(3, (index) => _SkeletonPill(scheme: scheme)),
      ),
    );
  }
}

/// Skeleton pill.
class _SkeletonPill extends StatelessWidget {
  final ColorScheme scheme;
  const _SkeletonPill({required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      margin: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceVariant,
        borderRadius: BorderRadius.circular(20),
      ),
      width: double.infinity,
      height: 16,
    );
  }
}

/// Top categories skeleton.
class _TopCategoriesSkeleton extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: List.generate(3, (index) => _CategorySkeleton(scheme: scheme)),
    );
  }
}

/// Category skeleton.
class _CategorySkeleton extends StatelessWidget {
  final ColorScheme scheme;
  const _CategorySkeleton({required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceVariant,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  height: 12,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  width: double.infinity,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceVariant,
                    borderRadius: BorderRadius.circular(4),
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

/// Zone 3: Coming Up - EMIs, card dues, reminders, goals, subscriptions.
class _ComingUpZone extends ConsumerWidget {
  final DateTime now;
  const _ComingUpZone({required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    return Card(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Icon(
                  Icons.event,
                  color: palette.info,
                  size: 20,
                ),
                const SizedBox(width: 6),
                Text(
                  t.upcoming,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),

            // EMIs
            _UpcomingItem(
              leading: Icons.repeat,
              title: t.monthlyEMI,
              subtitle: '₹12,500 due on 28th',
              color: palette.warning,
            ),
            const SizedBox(height: 8),

            // Card dues
            _UpcomingItem(
              leading: Icons.credit_card,
              title: t.cardDues,
              subtitle: '₹3,200 due on 30th',
              color: palette.danger,
            ),
            const SizedBox(height: 8),

            // Reminders
            _UpcomingItem(
              leading: Icons.notifications,
              title: t.reminder,
              subtitle: 'Rent due on 1st',
              color: palette.info,
            ),
            const SizedBox(height: 8),

            // Goal deadlines
            _UpcomingItem(
              leading: Icons.flag,
              title: t.goalDeadline,
              subtitle: 'Save ₹50k by Dec 2026',
              color: palette.success,
            ),
            const SizedBox(height: 8),

            // Subscription renewals
            _UpcomingItem(
              leading: Icons.schedule,
              title: t.subscriptionRenewal,
              subtitle: 'Netflix - Jun 5',
              color: palette.secondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// Coming up item row.
class _UpcomingItem extends ConsumerWidget {
  final IconData leading;
  final String title;
  final String subtitle;
  final Color color;
  const _UpcomingItem({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(leading, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fixed upcoming strip (compact summary at bottom).
class _UpcomingStrip extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            Icons.event,
            color: palette.info,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.upcoming,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '3 EMIs • 2 card dues • Rent 1st',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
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