import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/report_math.dart';
import 'report_charts.dart';
import 'reports_providers.dart';

/// Shared card chrome for report sections.
class ReportCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const ReportCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
  }
}

/// One swipeable month: summary, calendar heat-map, category split,
/// merchants and highlights. All figures respect privacy mode.
class MonthReportPage extends ConsumerStatefulWidget {
  final DateTime month;
  const MonthReportPage({super.key, required this.month});

  @override
  ConsumerState<MonthReportPage> createState() => _MonthReportPageState();
}

class _MonthReportPageState extends ConsumerState<MonthReportPage> {
  String? _selectedDay;

  @override
  void didUpdateWidget(covariant MonthReportPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.month != widget.month) _selectedDay = null;
  }

  @override
  Widget build(BuildContext context) {
    final report = ref.watch(monthReportProvider(widget.month));
    return report.when(
      loading: () => const ReportSkeleton(),
      error: (e, _) => ReportError(error: e),
      data: (r) => r.hasData
          ? _MonthBody(
              report: r,
              selectedDay: _selectedDay,
              onSelectDay: (key) => setState(
                () => _selectedDay = _selectedDay == key ? null : key,
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
              children: [
                EmptyState(
                  emoji: '🗓️',
                  title: 'Nothing in ${AppDate.fmtMonthYear(r.month)}',
                  message:
                      'No transactions recorded for this month. Swipe to another month, or add an expense with the + button.',
                ),
              ],
            ),
    );
  }
}

class _MonthBody extends StatelessWidget {
  final MonthReport report;
  final String? selectedDay;
  final ValueChanged<String> onSelectDay;
  const _MonthBody({
    required this.report,
    required this.selectedDay,
    required this.onSelectDay,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectedAmount =
        selectedDay == null ? 0 : report.byDay[selectedDay] ?? 0;
    final selectedCount =
        selectedDay == null ? 0 : report.countByDay[selectedDay] ?? 0;
    final selectedDate =
        selectedDay == null ? null : AppDate.parseKey(selectedDay!);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      children: [
        _SummaryCard(report: report),
        const SizedBox(height: 12),
        ReportCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: _CardTitle('Spending calendar')),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _HeatLegend(maxMinor: report.busiestMinor),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SpendHeatMap(
                month: report.month,
                byDay: report.byDay,
                countByDay: report.countByDay,
                maxMinor: report.busiestMinor,
                selectedKey: selectedDay,
                onSelect: onSelectDay,
              ),
              const SizedBox(height: 10),
              AnimatedSwitcher(
                duration: AppMotion.maybe(context, AppMotion.standard),
                child: selectedDate == null
                    ? Text(
                        'Tap a day to see the spend and entry count.',
                        key: const ValueKey('hint'),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      )
                    : Column(
                        key: ValueKey(selectedDay),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${AppDate.fmtWeekday(selectedDate)}, '
                                  '${AppDate.fmtDate(selectedDate)}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              AmountText(
                                selectedAmount,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            selectedCount == 0
                                ? 'No expenses on this day'
                                : '$selectedCount '
                                    '${selectedCount == 1 ? 'entry' : 'entries'}'
                                    ' · tap again to clear',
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
        ),
        const SizedBox(height: 12),
        _CategoryCard(
          categories: report.byCategory,
          spentMinor: report.spentMinor,
          centerLabel: 'Spent',
        ),
        if (report.merchants.isNotEmpty) ...[
          const SizedBox(height: 12),
          _MerchantCard(merchants: report.merchants),
        ],
        const SizedBox(height: 12),
        _Highlights(report: report),
      ],
    );
  }
}

/// A full year: summary, 12-month bars (tap to open a month), category
/// split, merchants and year highlights.
class YearReportPage extends ConsumerWidget {
  final int year;
  final ValueChanged<int>? onOpenMonth;
  const YearReportPage({
    super.key,
    required this.year,
    this.onOpenMonth,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(yearReportProvider(year));
    return report.when(
      loading: () => const ReportSkeleton(),
      error: (e, _) => ReportError(error: e),
      data: (r) => r.hasData
          ? _YearBody(report: r, onOpenMonth: onOpenMonth)
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
              children: [
                EmptyState(
                  emoji: '📅',
                  title: 'Nothing in $year',
                  message:
                      'No transactions recorded for this year. Step to another year, or switch back to Monthly.',
                ),
              ],
            ),
    );
  }
}

class _YearBody extends StatelessWidget {
  final YearReport report;
  final ValueChanged<int>? onOpenMonth;
  const _YearBody({required this.report, this.onOpenMonth});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final best = report.bestMonth == null ? null : report.slice(report.bestMonth!);
    final highest = report.highestSpendMonth == null
        ? null
        : report.slice(report.highestSpendMonth!);
    final monthlyAvg =
        report.activeMonths == 0 ? 0 : report.spentMinor ~/ report.activeMonths;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      children: [
        _SummaryCard(report: report),
        const SizedBox(height: 12),
        ReportCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: _CardTitle('Month by month')),
                  if (onOpenMonth != null)
                    Text(
                      'Tap a month',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              YearBars(
                months: report.months,
                onMonthTap: onOpenMonth,
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  _LegendDot(
                    color: scheme.primary,
                    label: 'Spent',
                  ),
                  const SizedBox(width: 14),
                  _LegendDot(
                    color: AppColors.success,
                    label: 'Income',
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CategoryCard(
          categories: report.byCategory,
          spentMinor: report.spentMinor,
          centerLabel: 'Spent',
        ),
        if (report.merchants.isNotEmpty) ...[
          const SizedBox(height: 12),
          _MerchantCard(merchants: report.merchants),
        ],
        const SizedBox(height: 12),
        _YearHighlights(
          report: report,
          best: best,
          highest: highest,
          monthlyAvg: monthlyAvg,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Summary
// ---------------------------------------------------------------------------

class _SummaryCard extends StatelessWidget {
  final Object report; // MonthReport | YearReport
  const _SummaryCard({required this.report});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isMonth = report is MonthReport;
    final int income = isMonth
        ? (report as MonthReport).incomeMinor
        : (report as YearReport).incomeMinor;
    final int spent = isMonth
        ? (report as MonthReport).spentMinor
        : (report as YearReport).spentMinor;
    final int saved = income - spent;
    final bool hasData = isMonth
        ? (report as MonthReport).hasData
        : (report as YearReport).hasData;
    final double rate = income <= 0
        ? 0
        : ((saved / income) * 100).clamp(-999, 999).toDouble();

    final String contextLine;
    if (isMonth) {
      final m = report as MonthReport;
      contextLine =
          '${m.txCount} ${m.txCount == 1 ? 'transaction' : 'transactions'}'
          '  ·  ${m.activeDays} active ${m.activeDays == 1 ? 'day' : 'days'}';
    } else {
      final y = report as YearReport;
      contextLine =
          '${y.txCount} ${y.txCount == 1 ? 'transaction' : 'transactions'}'
          '  ·  ${y.activeMonths} active ${y.activeMonths == 1 ? 'month' : 'months'}';
    }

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
                child: Text(
                  isMonth ? 'SPENT THIS MONTH' : 'SPENT THIS YEAR',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              if (hasData && income > 0 && saved >= 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${rate.round()}% saved',
                    style: const TextStyle(
                      color: AppColors.success,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          AmountText(
            spent,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SummaryStat(
                  label: 'Income',
                  minor: income,
                  color: AppColors.success,
                ),
              ),
              Expanded(
                child: _SummaryStat(
                  label: income <= 0
                      ? 'Net'
                      : saved >= 0
                          ? 'Saved'
                          : 'Overspent',
                  minor: saved,
                  color: saved >= 0 ? scheme.primary : AppColors.danger,
                ),
              ),
              Expanded(
                child: _SummaryStat(
                  label: isMonth ? 'Per day' : 'Per month',
                  minor: isMonth
                      ? (report as MonthReport).avgPerDayMinor
                      : (report as YearReport).activeMonths == 0
                          ? 0
                          : spent ~/ (report as YearReport).activeMonths,
                  color: scheme.onSurface,
                  suffix: isMonth ? '/day' : '/mo',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            contextLine,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _SummaryStat extends StatelessWidget {
  final String label;
  final int minor;
  final Color color;
  final String suffix;
  const _SummaryStat({
    required this.label,
    required this.minor,
    required this.color,
    this.suffix = '',
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            Flexible(
              child: AmountText(
                minor,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: 14.5,
                ),
              ),
            ),
            if (suffix.isNotEmpty)
              Text(
                suffix,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 10,
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Category breakdown
// ---------------------------------------------------------------------------

class _CategoryCard extends StatelessWidget {
  final List<ReportCategory> categories;
  final int spentMinor;
  final String centerLabel;
  const _CategoryCard({
    required this.categories,
    required this.spentMinor,
    required this.centerLabel,
  });

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final top = categories.take(5).toList();
    final other = categories
        .skip(5)
        .fold<int>(0, (sum, c) => sum + c.totalMinor);
    final total = spentMinor <= 0 ? 1 : spentMinor;

    return ReportCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle('Where it went'),
          const SizedBox(height: 14),
          Row(
            children: [
              ReportDonut(
                categories: categories,
                totalMinor: spentMinor,
                size: 128,
                center: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      centerLabel,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    AmountText(
                      spentMinor,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  children: [
                    for (final c in top)
                      _CategoryLegendRow(
                        category: c,
                        percent: (c.totalMinor / total * 100).round(),
                      ),
                    if (other > 0)
                      _CategoryLegendRow(
                        category: ReportCategory(
                          id: null,
                          name: 'Others',
                          emoji: '•',
                          colorValue: scheme.outline.toARGB32(),
                          totalMinor: other,
                        ),
                        percent: (other / total * 100).round(),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryLegendRow extends StatelessWidget {
  final ReportCategory category;
  final int percent;
  const _CategoryLegendRow({required this.category, required this.percent});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: Color(category.colorValue),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              category.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              AmountText(
                category.totalMinor,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$percent%',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 9.5,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Merchants
// ---------------------------------------------------------------------------

class _MerchantCard extends StatelessWidget {
  final List<MerchantSpend> merchants;
  const _MerchantCard({required this.merchants});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ReportCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle('Top merchants & notes'),
          const SizedBox(height: 8),
          for (var i = 0; i < merchants.length; i++) ...[
            if (i > 0) Divider(height: 10, color: scheme.outlineVariant),
            Row(
              children: [
                Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${i + 1}',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        merchants[i].label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${merchants[i].count} '
                        '${merchants[i].count == 1 ? 'payment' : 'payments'}',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 10.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                AmountText(
                  merchants[i].totalMinor,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Highlights
// ---------------------------------------------------------------------------

class _Highlights extends StatelessWidget {
  final MonthReport report;
  const _Highlights({required this.report});

  @override
  Widget build(BuildContext context) {
    final biggest = report.biggest;
    final busiestDate = report.busiestDayKey == null
        ? null
        : AppDate.parseKey(report.busiestDayKey!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _CardTitle('Highlights'),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _HighlightCard(
                  icon: Icons.local_fire_department_outlined,
                  label: 'Biggest expense',
                  title: biggest == null
                      ? '—'
                      : (biggest.tx.merchant?.isNotEmpty == true
                          ? biggest.tx.merchant!
                          : biggest.tx.note?.isNotEmpty == true
                              ? biggest.tx.note!
                              : biggest.category?.name ?? 'Expense'),
                  amount: biggest?.tx.amountMinor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HighlightCard(
                  icon: Icons.event_busy_outlined,
                  label: 'Busiest day',
                  title: busiestDate == null
                      ? '—'
                      : '${AppDate.fmtWeekday(busiestDate)}, '
                          '${AppDate.fmtDateShort(busiestDate)}',
                  amount: report.busiestDayKey == null
                      ? null
                      : report.busiestMinor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _HighlightCard(
                  icon: Icons.today_outlined,
                  label: 'Active days',
                  title: '${report.activeDays} of ${report.dayCount}',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HighlightCard(
                  icon: Icons.speed_rounded,
                  label: 'Daily average',
                  amount: report.avgPerDayMinor,
                  suffix: '/day',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _YearHighlights extends StatelessWidget {
  final YearReport report;
  final YearSlice? best;
  final YearSlice? highest;
  final int monthlyAvg;
  const _YearHighlights({
    required this.report,
    required this.best,
    required this.highest,
    required this.monthlyAvg,
  });

  @override
  Widget build(BuildContext context) {
    final bestLabel = best == null
        ? '—'
        : AppDate.monthsLong[best!.month - 1];
    final highestLabel =
        highest == null ? '—' : AppDate.monthsLong[highest!.month - 1];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _CardTitle('Year highlights'),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _HighlightCard(
                  icon: Icons.emoji_events_outlined,
                  label: 'Best savings month',
                  title: bestLabel,
                  amount: best?.savedMinor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HighlightCard(
                  icon: Icons.trending_up_rounded,
                  label: 'Highest spend',
                  title: highestLabel,
                  amount: highest?.spentMinor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _HighlightCard(
                  icon: Icons.calendar_month_outlined,
                  label: 'Active months',
                  title: '${report.activeMonths} of 12',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _HighlightCard(
                  icon: Icons.speed_rounded,
                  label: 'Monthly average',
                  amount: monthlyAvg,
                  suffix: '/mo',
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HighlightCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? title;
  final int? amount;
  final String suffix;
  const _HighlightCard({
    required this.icon,
    required this.label,
    this.title,
    this.amount,
    this.suffix = '',
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (title != null)
            Text(
              title!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (amount != null)
            Row(
              children: [
                Flexible(
                  child: AmountText(
                    amount!,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                if (suffix.isNotEmpty)
                  Text(
                    suffix,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Small shared bits
// ---------------------------------------------------------------------------

class _CardTitle extends StatelessWidget {
  final String text;
  const _CardTitle(this.text);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      text,
      style: TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _HeatLegend extends StatelessWidget {
  final int maxMinor;
  const _HeatLegend({required this.maxMinor});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = [
      scheme.surfaceContainerHigh,
      scheme.primary.withValues(alpha: 0.18),
      scheme.primary.withValues(alpha: 0.36),
      scheme.primary.withValues(alpha: 0.60),
      scheme.primary,
    ];
    return Semantics(
      label: 'Heat map legend: less to more daily spend',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Less',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 9.5),
          ),
          const SizedBox(width: 4),
          for (final c in colors)
            Container(
              width: 8,
              height: 8,
              margin: const EdgeInsets.symmetric(horizontal: 1.5),
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          const SizedBox(width: 4),
          Text(
            'More',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 9.5),
          ),
          if (maxMinor > 0) ...[
            const SizedBox(width: 6),
            Text(
              'peak ',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 9.5),
            ),
            AmountText(
              maxMinor,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10.5),
        ),
      ],
    );
  }
}

/// Compact transaction row used by report search results.
class ReportTxTile extends StatelessWidget {
  final TxWithRefs item;
  final VoidCallback onTap;
  final bool showDate;
  const ReportTxTile({
    super.key,
    required this.item,
    required this.onTap,
    this.showDate = true,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tx = item.tx;
    final cat = item.category;
    final acc = item.account;
    final isIncome = tx.kind == TxKind.income;
    final isTransfer = tx.kind == TxKind.transfer;
    final emoji = cat?.emoji ?? acc?.emoji ?? '💸';
    final title = tx.merchant?.trim().isNotEmpty == true
        ? tx.merchant!.trim()
        : tx.note?.trim().isNotEmpty == true
            ? tx.note!.trim()
            : cat?.name ??
                (isTransfer
                    ? 'Transfer'
                    : isIncome
                        ? 'Income'
                        : 'Expense');
    final date = AppDate.parseKey(tx.dateKey);
    final subtitle = [
      if (showDate) AppDate.fmtDate(date),
      if (cat != null && title != cat.name) cat.name,
      acc?.name ?? '',
      if (isTransfer && tx.toAccountId != null) '⇄'
      else if (isTransfer) 'transfer',
    ].where((s) => s.isNotEmpty).join('  ·  ');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Color(cat?.colorValue ?? acc?.colorValue ?? 0xFF90A4AE)
                    .withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(emoji, style: const TextStyle(fontSize: 17)),
            ),
            const SizedBox(width: 11),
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
                      fontSize: 13.5,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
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
                fontSize: 13.5,
                color: isIncome ? AppColors.success : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReportSkeleton extends StatelessWidget {
  const ReportSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 92),
      children: [
        Container(
          height: 190,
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
        ),
        const SizedBox(height: 12),
        Container(
          height: 300,
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ],
    );
  }
}

class ReportError extends StatelessWidget {
  final Object error;
  const ReportError({super.key, required this.error});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Icon(Icons.error_outline, color: scheme.error, size: 42),
        const SizedBox(height: 12),
        const Text(
          'Could not build this report',
          textAlign: TextAlign.center,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        const SizedBox(height: 6),
        Text(
          '$error',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
        ),
      ],
    );
  }
}
