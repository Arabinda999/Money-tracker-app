import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formatting/app_date.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../domain/models/report_math.dart';
import 'export_sheet.dart';
import 'export_service.dart';
import 'month_summary_text.dart';
import 'report_search_screen.dart';
import 'report_widgets.dart';
import 'reports_providers.dart';

/// Reports tab: swipe through calendar months, or zoom out to a year.
/// App-bar actions open full-text search and the CSV/PDF export sheet.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  /// Twelve calendar years, ending with December of the current year.
  late final DateTime _firstMonth;
  late final int _lastPage;
  late final PageController _pager;

  /// True while a page change is being written back to the month provider,
  /// so the provider listener does not restart the animation mid-flight.
  bool _pagerDriving = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _firstMonth = DateTime(now.year - 11, 1, 1);
    // December must still be able to page into January of the next year.
    final lastMonth = now.month == 12
        ? DateTime(now.year + 1, 1, 1)
        : DateTime(now.year, 12, 1);
    _lastPage = monthsBetween(_firstMonth, lastMonth);
    _pager = PageController(
      initialPage: _pageFor(ref.read(reportsMonthProvider)),
    );
  }

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  int _pageFor(DateTime month) =>
      monthsBetween(_firstMonth, monthStart(month)).clamp(0, _lastPage);

  DateTime _monthFor(int page) =>
      AppDate.addMonths(_firstMonth, page.clamp(0, _lastPage));

  /// Move the pager in response to an external month change (arrow taps,
  /// year-chart taps). [reportsMonthProvider] is the single source of truth;
  /// callers only update it.
  void _animateToMonth(DateTime month) {
    if (!_pager.hasClients) return;
    final target = _pageFor(month);
    final current = _pager.page ?? 0;
    if (current.round() == target) return;
    _pager.animateToPage(
      target,
      duration: AppMotion.maybe(context, AppMotion.standard),
      curve: Curves.easeOutCubic,
    );
  }

  /// Jump without animating (used when returning from the yearly view).
  void _jumpToMonth(DateTime month) {
    if (!_pager.hasClients) return;
    final target = _pageFor(month);
    final current = _pager.page ?? 0;
    if (current.round() == target) return;
    _pager.jumpToPage(target);
  }

  void _selectView(ReportsView view) {
    if (view == ReportsView.yearly) {
      final month = ref.read(reportsMonthProvider);
      ref
          .read(reportsYearProvider.notifier)
          .select(month.year.clamp(_firstMonth.year, DateTime.now().year));
      ref.read(reportsViewProvider.notifier).select(view);
      return;
    }

    // Coming back to Monthly: keep the month number from the visible year.
    final year = ref.read(reportsYearProvider);
    final monthNumber = ref.read(reportsMonthProvider).month;
    ref
        .read(reportsMonthProvider.notifier)
        .select(_monthFor(_pageFor(DateTime(year, monthNumber, 1))));
    ref.read(reportsViewProvider.notifier).select(view);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _jumpToMonth(ref.read(reportsMonthProvider));
    });
  }

  void _goToMonth(DateTime month) {
    ref
        .read(reportsMonthProvider.notifier)
        .select(_monthFor(_pageFor(month)));
  }

  /// Called when a bar in the yearly chart is tapped.
  void _openMonth(int month) {
    final target = DateTime(ref.read(reportsYearProvider), month, 1);
    ref
        .read(reportsMonthProvider.notifier)
        .select(_monthFor(_pageFor(target)));
    ref.read(reportsViewProvider.notifier).select(ReportsView.monthly);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _jumpToMonth(ref.read(reportsMonthProvider));
    });
  }

  void _openExport(ReportsView view) {
    final month = ref.read(reportsMonthProvider);
    final year = ref.read(reportsYearProvider);
    showExportSheet(
      context,
      month: month,
      year: year,
      initialRange: view == ReportsView.monthly
          ? ExportRangeKind.month
          : ExportRangeKind.year,
    );
  }

  Future<void> _shareSummary() async {
    HapticFeedback.selectionClick();
    final month = ref.read(reportsMonthProvider);
    final report = ref.read(monthReportProvider(month)).asData?.value;
    final strings = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (report == null) return; // The action is only enabled once data is in.
    if (!report.hasData) {
      showSnack(messenger, snack(strings.shareSummaryEmpty));
      return;
    }
    final text = buildMonthSummaryShareText(
      report: report,
      strings: strings,
    );
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: text,
          subject: strings.shareSummarySubject(
            AppDate.fmtMonthYear(month),
          ),
        ),
      );
    } catch (_) {
      if (mounted) showSnack(messenger, snack(strings.shareSummaryFailed));
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(reportsViewProvider);
    final month = ref.watch(reportsMonthProvider);
    final year = ref.watch(reportsYearProvider);
    final monthPage = _pageFor(month);
    final strings = AppStrings.of(context);
    // The share action stays disabled until the visible month has loaded.
    final monthReady = ref.watch(monthReportProvider(month)).hasValue;

    // External month changes (arrow taps, year-chart jumps) move the pager.
    // The provider is the single source of truth: navigation only selects a
    // month, and this listener performs the one animation.
    ref.listen<DateTime>(reportsMonthProvider, (_, next) {
      if (_pagerDriving) return;
      if (ref.read(reportsViewProvider) != ReportsView.monthly) return;
      _animateToMonth(next);
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Reports',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (view == ReportsView.monthly)
            IconButton(
              tooltip: strings.shareSummaryTooltip,
              icon: const Icon(Icons.share_rounded),
              onPressed: monthReady ? _shareSummary : null,
            ),
          IconButton(
            tooltip: 'Search transactions',
            icon: const Icon(Icons.search_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const ReportSearchScreen(),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Export CSV / PDF',
            icon: const Icon(Icons.ios_share_outlined),
            onPressed: () => _openExport(view),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<ReportsView>(
                segments: [
                  ButtonSegment(
                    value: ReportsView.monthly,
                    icon: const Icon(Icons.calendar_view_month_rounded, size: 17),
                    label: Text(AppStrings.of(context).text('monthly')),
                  ),
                  ButtonSegment(
                    value: ReportsView.yearly,
                    icon: const Icon(Icons.bar_chart_rounded, size: 17),
                    label: Text(AppStrings.of(context).text('yearly')),
                  ),
                ],
                selected: {view},
                showSelectedIcon: false,
                onSelectionChanged: (sel) => _selectView(sel.first),
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: WidgetStatePropertyAll(
                    TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
          if (view == ReportsView.monthly)
            _PeriodHeader(
              title: AppDate.fmtMonthYear(month),
              subtitle: month.year == DateTime.now().year &&
                      month.month == DateTime.now().month
                  ? 'This month · swipe or use arrows'
                  : 'Monthly report · swipe or use arrows',
              onPrevious: monthPage > 0
                  ? () => _goToMonth(AppDate.addMonths(month, -1))
                  : null,
              onNext: monthPage < _lastPage
                  ? () => _goToMonth(AppDate.addMonths(month, 1))
                  : null,
              onTitleTap: () => _goToMonth(DateTime.now()),
            )
          else
            _PeriodHeader(
              title: '$year',
              subtitle: 'Yearly report · Jan to Dec',
              onPrevious: year > _firstMonth.year
                  ? () => ref.read(reportsYearProvider.notifier).select(year - 1)
                  : null,
              onNext: year < DateTime.now().year
                  ? () => ref.read(reportsYearProvider.notifier).select(year + 1)
                  : null,
              onTitleTap: () =>
                  ref.read(reportsYearProvider.notifier).select(DateTime.now().year),
            ),
          Expanded(
            child: view == ReportsView.monthly
                ? PageView.builder(
                    controller: _pager,
                    itemCount: _lastPage + 1,
                    onPageChanged: (page) {
                      _pagerDriving = true;
                      ref
                          .read(reportsMonthProvider.notifier)
                          .select(_monthFor(page));
                      _pagerDriving = false;
                    },
                    itemBuilder: (context, page) {
                      final pageMonth = _monthFor(page);
                      return MonthReportPage(
                        key: ValueKey('month-${AppDate.dateKey(pageMonth)}'),
                        month: pageMonth,
                      );
                    },
                  )
                : YearReportPage(
                    key: ValueKey('year-$year'),
                    year: year,
                    onOpenMonth: _openMonth,
                  ),
          ),
        ],
      ),
    );
  }
}

class _PeriodHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onTitleTap;
  const _PeriodHeader({
    required this.title,
    required this.subtitle,
    required this.onPrevious,
    required this.onNext,
    required this.onTitleTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded, size: 26),
          ),
          Expanded(
            child: InkWell(
              onTap: onTitleTap,
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: [
                    AnimatedSwitcher(
                      duration: AppMotion.maybe(context, AppMotion.standard),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SizeTransition(
                          sizeFactor: animation,
                          axis: Axis.vertical,
                          child: child,
                        ),
                      ),
                      child: Text(
                        title,
                        key: ValueKey(title),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded, size: 26),
          ),
        ],
      ),
    );
  }
}
