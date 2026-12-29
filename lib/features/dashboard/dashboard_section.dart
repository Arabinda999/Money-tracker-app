import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../../domain/models/savings_insight.dart';
import '../settings/theme_controller.dart';
import 'dashboard_providers.dart';

/// The dashboard block on Home: period switcher, spend headline with trend,
/// category donut, daily bars, top categories and quick insights.
///
/// All amounts go through [AmountText], so privacy mode masks every figure;
/// the chart painters also drop their numeric labels while masked.
class DashboardSection extends ConsumerWidget {
  const DashboardSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dash = ref.watch(dashProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          'Dashboard',
          trailing: dash.maybeWhen(
            data: (d) => d.demoActive ? const _DemoChip() : null,
            orElse: () => null,
          ),
        ),
        dash.when(
          // Keep showing the last period's numbers while the new period is
          // loading; the segmented control is derived from `d.period`, so the
          // title and the selected segment can never disagree.
          skipLoadingOnReload: true,
          loading: () => const _DashSkeleton(),
          error: (e, _) => Text(
            'Could not load dashboard: $e',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          data: (d) => AnimatedSwitcher(
            duration: MediaQuery.of(context).disableAnimations
                ? Duration.zero
                : const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: _DashCard(key: ValueKey(d.period), d: d),
          ),
        ),
      ],
    );
  }
}

/// Chip shown while demo data is loaded — tap to remove it instantly.
class _DemoChip extends ConsumerWidget {
  const _DemoChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ActionChip(
      avatar: Icon(Icons.science_outlined, size: 17, color: scheme.primary),
      label: const Text(
        'Demo data',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
      visualDensity: VisualDensity.compact,
      onPressed: () async {
        final messenger = ScaffoldMessenger.of(context);
        final service = ref.read(demoServiceProvider);
        await service.remove();
        if (context.mounted) {
          // One stray tap shouldn't permanently destroy the demo dataset —
          // offer Undo right in the feedback snackbar.
          showSnack(
            messenger,
            snack(
              'Demo data removed',
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () async {
                  await service.load();
                  showSnack(messenger, snack('Demo data restored'));
                },
              ),
            ),
          );
        }
      },
    );
  }
}

class _DashSkeleton extends StatelessWidget {
  const _DashSkeleton();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 110,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      alignment: Alignment.center,
      child: const CircularProgressIndicator(strokeWidth: 2.5),
    );
  }
}

class _DashCard extends ConsumerWidget {
  final DashData d;
  const _DashCard({super.key, required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    // Selection comes from the data itself (period + numbers are one
    // immutable snapshot), never from a separately-watched provider.
    final period = d.period;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Scrolls horizontally instead of overflowing at large text
            // scales (200% accessibility font made the three segments ~93px
            // wider than the card).
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<DashPeriod>(
                segments: [
                  for (final p in DashPeriod.values)
                    ButtonSegment(value: p, label: Text(p.label)),
                ],
                selected: {period},
                showSelectedIcon: false,
                onSelectionChanged: (sel) =>
                    ref.read(dashPeriodProvider.notifier).select(sel.first),
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: WidgetStatePropertyAll(
                    TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              switch (d.period) {
                DashPeriod.today => 'Spent today',
                DashPeriod.week => 'Spent this week',
                DashPeriod.month => 'Spent this month',
              },
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            // Wrap instead of Row so the trend pill drops to its own line at
            // large accessibility text sizes instead of overflowing.
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: AmountText(
                    d.spentMinor,
                    animate: true,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.8,
                    ),
                  ),
                ),
                _TrendPill(d: d),
              ],
            ),
            if (d.incomeMinor > 0) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    'Income ',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                    ),
                  ),
                  AmountText(
                    d.incomeMinor,
                    colored: true,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _SavingsRateCard(
                incomeMinor: d.incomeMinor,
                spentMinor: d.spentMinor,
              ),
            ],
            if (!d.hasSpend) ...[
              const SizedBox(height: 8),
              _NoSpend(d: d),
            ] else ...[
              const SizedBox(height: 18),
              _DonutChart(d: d),
              const SizedBox(height: 18),
              _DailyBars(d: d),
              const SizedBox(height: 14),
              _TopCategories(d: d),
              const SizedBox(height: 12),
              _Insights(d: d),
            ],
          ],
        ),
      ),
    );
  }
}

/// Savings-rate insight: `(income − spent) / income`, shown only when the
/// period actually has income. The tone is factual, never shaming: an
/// overspent period says how far past income it went and shows both figures.
class _SavingsRateCard extends ConsumerWidget {
  final int incomeMinor;
  final int spentMinor;
  const _SavingsRateCard({
    required this.incomeMinor,
    required this.spentMinor,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insight = SavingsInsight.from(
      incomeMinor: incomeMinor,
      spentMinor: spentMinor,
    );
    if (!insight.hasIncome) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final strings = AppStrings.of(context);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final toneColor = switch (insight.tone) {
      SavingsTone.healthy => palette.success,
      SavingsTone.steady => scheme.onSurfaceVariant,
      SavingsTone.deficit => palette.warning,
      SavingsTone.unknown => scheme.onSurfaceVariant,
    };
    String money(int minor) =>
        privacy ? '₹••••' : Money.inr(minor, withSymbol: true);

    final headline = insight.isDeficit
        ? strings.savingsRateOver(insight.overPct)
        : strings.savingsRateKept(insight.keptPct);
    final detail = insight.isDeficit
        ? strings.savingsRateOverSub(
            money(insight.incomeMinor),
            money(insight.spentMinor),
          )
        : strings.savingsRateKeptSub(
            money(insight.savedMinor),
            money(insight.incomeMinor),
          );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: toneColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: toneColor.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.savings_outlined, size: 18, color: toneColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.savingsRateTitle,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  headline,
                  style: TextStyle(
                    color: toneColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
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
    );
  }
}

/// ▲/▼ % against the previous window; neutral pill when there is no baseline.
class _TrendPill extends StatelessWidget {
  final DashData d;
  const _TrendPill({required this.d});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final prevWord = switch (d.period) {
      DashPeriod.today => 'yesterday',
      DashPeriod.week => 'last week',
      DashPeriod.month => 'last month',
    };

    String text;
    Color color;
    IconData? icon;
    if (d.prevSpentMinor == 0) {
      text = 'no spend $prevWord';
      color = scheme.onSurfaceVariant;
    } else {
      final diff = d.spentMinor - d.prevSpentMinor;
      if (diff == 0) {
        text = 'same as $prevWord';
        color = scheme.onSurfaceVariant;
      } else {
        final pct = (diff / d.prevSpentMinor * 100).round().abs();
        final up = diff > 0;
        // Spending more is bad (red); spending less is good (green).
        color = up ? palette.danger : palette.success;
        icon = up ? Icons.trending_up : Icons.trending_down;
        text = '$pct% vs $prevWord';
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty-period message, with a demo-data shortcut when the period is truly
/// blank (nothing spent and nothing earned).
class _NoSpend extends ConsumerWidget {
  final DashData d;
  const _NoSpend({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'No spending in this period yet — add an expense to see charts.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.35,
              ),
            ),
          ),
          if (!d.demoActive && d.incomeMinor == 0) ...[
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await ref.read(demoServiceProvider).load();
                showSnack(
                  messenger,
                  snack('Demo data loaded — explore the charts!'),
                );
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.science_outlined, size: 16),
              label: const Text(
                'Try demo',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Slice {
  final Color color;
  final int value;
  final String label;
  const _Slice(this.color, this.value, this.label);
}

/// Donut of category shares (top 5 + "Other"), total in the middle.
class _DonutChart extends ConsumerWidget {
  final DashData d;
  const _DonutChart({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    final top = d.byCategory.take(5).toList();
    final otherValue = d.byCategory
        .skip(5)
        .fold<int>(0, (sum, c) => sum + c.totalMinor);

    var fallbackIndex = 0;
    final slices = <_Slice>[
      for (final c in top)
        _Slice(
          Color(
            c.category?.colorValue ??
                palette.chart[fallbackIndex++ % palette.chart.length]
                    .toARGB32(),
          ),
          c.totalMinor,
          c.category?.name ?? 'Uncategorised',
        ),
      if (otherValue > 0) _Slice(scheme.outline, otherValue, 'Other'),
    ];

    // Build semantics label: top categories with amounts and percentages
    final topLabels = <String>[];
    for (final c in d.byCategory.take(5)) {
      final pct = (c.totalMinor / d.spentMinor * 100).round();
      topLabels.add('${c.category?.name ?? 'Uncategorised'} ₹${Money.inr(c.totalMinor)} $pct%');
    }
    final topStr = topLabels.isNotEmpty ? topLabels.join(', ') : 'No data';
    final semanticsLabel = 'Spending breakdown: $topStr';

    return Semantics(
      label: semanticsLabel,
      child: Row(
      children: [
        SizedBox(
          width: 132,
          height: 132,
          child: CustomPaint(
            painter: _DonutPainter(slices),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AmountText(
                    d.spentMinor,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'spent',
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
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            children: [
              for (final s in slices)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: s.color,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          s.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${(s.value / d.spentMinor * 100).round()}%',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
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

class _DonutPainter extends CustomPainter {
  final List<_Slice> slices;
  const _DonutPainter(this.slices);

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<int>(0, (s, x) => s + x.value);
    if (total <= 0) return;

    const stroke = AppChart.donutStroke;
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    final gap = AppChart.sliceGap; // ~2.6° between slices (0 for one slice)
    final useGap = slices.length > 1 ? gap : 0.0;
    var start = -math.pi / 2;
    for (final s in slices) {
      final sweep = s.value / total * 2 * math.pi;
      paint.color = s.color;
      canvas.drawArc(
        rect,
        start + useGap / 2,
        math.max(0.0, sweep - useGap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) {
    if (old.slices.length != slices.length) return true;
    for (var i = 0; i < slices.length; i++) {
      final a = old.slices[i];
      final b = slices[i];
      if (a.color != b.color || a.value != b.value || a.label != b.label) {
        return true;
      }
    }
    return false;
  }
}

class _BarsColors {
  final Color bar;
  final Color highlight;
  final Color baseline;
  final Color label;
  const _BarsColors(this.bar, this.highlight, this.baseline, this.label);

  factory _BarsColors.from(ColorScheme scheme) => _BarsColors(
    scheme.surfaceContainerHighest,
    scheme.primary,
    scheme.outlineVariant,
    scheme.onSurfaceVariant,
  );
}

/// Zero-filled daily bars; today's bar highlighted in the scheme primary.
class _BarsPainter extends CustomPainter {
  final List<int> values;
  final List<String> labels;
  final int labelEvery; // 1 = every slot; 0 = no labels
  final int highlight; // index of today's bar, or -1
  final bool maskAmounts;
  final _BarsColors colors;
  const _BarsPainter({
    required this.values,
    required this.labels,
    required this.labelEvery,
    required this.highlight,
    required this.maskAmounts,
    required this.colors,
  });

  static const _labelH = 16.0;
  static const _topPad = 16.0;

  @override
  void paint(Canvas canvas, Size size) {
    final n = values.length;
    if (n == 0) return;
    final labelH = labelEvery > 0 ? _labelH : 0.0;
    final baseY = size.height - labelH;
    final plotH = (baseY - _topPad).clamp(8.0, double.infinity);
    final maxV = values.fold<int>(0, (a, b) => math.max(a, b));
    final slot = size.width / n;
    final barW = math.min(20.0, slot * 0.62);

    canvas.drawLine(
      Offset(0, baseY - 0.5),
      Offset(size.width, baseY - 0.5),
      Paint()
        ..color = colors.baseline
        ..strokeWidth = AppChart.baselineWidth,
    );

    for (var i = 0; i < n; i++) {
      final v = values[i];
      if (v <= 0) continue;
      final cx = slot * i + slot / 2;
      final h = math.max(2.5, v / maxV * plotH);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barW / 2, baseY - h, barW, h),
          topLeft: const Radius.circular(AppChart.barRadius),
          topRight: const Radius.circular(AppChart.barRadius),
        ),
        Paint()..color = i == highlight ? colors.highlight : colors.bar,
      );
      // Amount above the bar — only when bars are wide enough to matter.
      if (!maskAmounts && n <= 8) {
        _text(
          canvas,
          Money.compact(v, withSymbol: false),
          colors.label,
          AppChart.labelSize - 1.5,
          Offset(cx, baseY - h - 4),
          true,
        );
      }
    }

    // Scale hint for long windows.
    if (n > 8 && maxV > 0 && !maskAmounts) {
      _text(
        canvas,
        'peak ${Money.compact(maxV)}',
        colors.label,
        AppChart.labelSize - 1.5,
        Offset(size.width, _topPad - 12),
        false,
      );
    }

    // X labels.
    for (var i = 0; i < n; i++) {
      if (labelEvery == 0 || i % labelEvery != 0) continue;
      _text(
        canvas,
        labels[i],
        colors.label,
        AppChart.labelSize - 1.5,
        Offset(slot * i + slot / 2, size.height),
        true,
      );
    }
  }

  void _text(
    Canvas canvas,
    String s,
    Color color,
    double fontSize,
    Offset at,
    bool centerAlign,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: s,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = centerAlign ? at.dx - tp.width / 2 : at.dx - tp.width;
    tp.paint(canvas, Offset(dx, at.dy - tp.height));
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      !listEquals(old.values, values) ||
      !listEquals(old.labels, labels) ||
      old.labelEvery != labelEvery ||
      old.highlight != highlight ||
      old.maskAmounts != maskAmounts ||
      old.colors.bar != colors.bar ||
      old.colors.highlight != colors.highlight ||
      old.colors.baseline != colors.baseline ||
      old.colors.label != colors.label;
}

class _DailyBars extends ConsumerWidget {
  final DashData d;
  const _DailyBars({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;

    final n = d.dayKeys.length;
    final highlight = d.dayKeys.indexOf(AppDate.dateKey(DateTime.now()));
    final labelEvery = n <= 8 ? 1 : (n / 6).ceil();
    final labels = [
      for (final key in d.dayKeys)
        switch (d.period) {
          DashPeriod.today => 'Today',
          DashPeriod.week => AppDate.fmtWeekday(AppDate.parseKey(key)),
          DashPeriod.month => AppDate.parseKey(key).day.toString(),
        },
    ];

    // Build semantics label: daily spend range and total
    final dailyValues = d.byDay;
    final dailyTotal = dailyValues.fold(0, (sum, v) => sum + v);
    final nonzero = dailyValues.where((v) => v > 0).toList();
    final minDaily = nonzero.isNotEmpty ? Money.inr(nonzero.first) : '₹0';
    final maxDaily = Money.inr(dailyValues.reduce(math.max));
    final rangeStr = '${nonzero.length} days with spend';
    final semanticsLabel = 'Daily spend chart. Range: $minDaily to $maxDaily. $rangeStr. Total: ₹$dailyTotal';

    return Semantics(
      label: semanticsLabel,
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Daily spend',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 118,
          child: CustomPaint(
            size: Size.infinite,
            painter: _BarsPainter(
              values: d.byDay,
              labels: labels,
              labelEvery: labelEvery,
              highlight: highlight,
              maskAmounts: privacy,
              colors: _BarsColors.from(scheme),
            ),
          ),
        ),
      ],
    ),
    );
  }
}

/// Top 5 categories with a proportional mini bar under each row.
class _TopCategories extends ConsumerWidget {
  final DashData d;
  const _TopCategories({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final top = d.byCategory.take(5).toList();
    final maxTotal = top.isEmpty ? 1 : top.first.totalMinor;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Top categories',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        for (final c in top)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        c.category?.emoji ?? '❔',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        c.category?.name ?? 'Uncategorised',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AmountText(
                      c.totalMinor,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: SizedBox(
                    height: 4,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Container(color: scheme.surfaceContainerHighest),
                        FractionallySizedBox(
                          widthFactor: (c.totalMinor / maxTotal).clamp(
                            0.02,
                            1.0,
                          ),
                          child: Container(
                            color: Color(
                              c.category?.colorValue ??
                                  palette
                                      .chart[top.indexOf(c) %
                                          palette.chart.length]
                                      .toARGB32(),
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
      ],
    );
  }
}

/// Two mini insight cards: the single biggest expense and the busiest day.
class _Insights extends ConsumerWidget {
  final DashData d;
  const _Insights({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    final biggest = d.biggest;
    final biggestBody = biggest == null
        ? Text('—', style: TextStyle(color: scheme.onSurfaceVariant))
        : Row(
            children: [
              Text(
                biggest.category?.emoji ?? '❔',
                style: const TextStyle(fontSize: 17),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      biggest.tx.note ??
                          biggest.category?.name ??
                          'Uncategorised',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    AmountText(
                      biggest.tx.amountMinor,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

    String? busiestLabel;
    if (d.busiestDayKey != null) {
      final day = AppDate.parseKey(d.busiestDayKey!);
      busiestLabel = '${AppDate.fmtWeekday(day)}, ${AppDate.fmtDateShort(day)}';
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _MiniCard(label: 'Biggest expense', child: biggestBody),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _MiniCard(
              label: 'Busiest day',
              child: busiestLabel == null
                  ? Text(
                      '—',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          busiestLabel,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        AmountText(
                          d.busiestMinor,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniCard extends StatelessWidget {
  final String label;
  final Widget child;
  const _MiniCard({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}
