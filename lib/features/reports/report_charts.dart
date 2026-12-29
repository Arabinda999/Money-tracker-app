import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/report_math.dart';

/// Category donut used by the monthly + yearly report cards.
class ReportDonut extends StatelessWidget {
  final List<ReportCategory> categories;
  final int totalMinor;
  final Widget center;
  final double size;
  const ReportDonut({
    super.key,
    required this.categories,
    required this.totalMinor,
    required this.center,
    this.size = 132,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final top = categories.take(5).toList();
    final other =
        categories.skip(5).fold<int>(0, (sum, c) => sum + c.totalMinor);

    final slices = <_Slice>[
      for (final c in top)
        _Slice(Color(c.colorValue), c.totalMinor),
      if (other > 0) _Slice(scheme.outline, other),
    ];

    // Build a text summary for screen readers (top 5 categories with %)
    final topCats = top
        .take(5)
        .map((c) =>
            '${c.name} ${Money.inr(c.totalMinor)} ${(c.totalMinor / totalMinor * 100).round()}%')
        .join(', ');
    final otherStr = other > 0 ? ', Other ${Money.inr(other)}' : '';
    final semanticsLabel =
        'Spending breakdown: $topCats$otherStr';

    return Semantics(
      label: semanticsLabel,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _DonutPainter(slices),
          child: Center(child: center),
        ),
      ),
    );
  }
}

class _Slice {
  final Color color;
  final int value;
  const _Slice(this.color, this.value);
}

class _DonutPainter extends CustomPainter {
  final List<_Slice> slices;
  const _DonutPainter(this.slices);

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<int>(0, (sum, s) => sum + s.value);
    if (total <= 0) return;

    const stroke = 20.0;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    final gap = slices.length > 1 ? 0.045 : 0.0;
    var start = -math.pi / 2;
    for (final s in slices) {
      final sweep = s.value / total * 2 * math.pi;
      paint.color = s.color;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0.0, sweep - gap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => true;
}

/// Twelve grouped columns: income (green) and spending (primary).
/// Tap a column to open that month.
class YearBars extends StatelessWidget {
  final List<YearSlice> months;
  final ValueChanged<int>? onMonthTap;
  final double height;
  const YearBars({
    super.key,
    required this.months,
    this.onMonthTap,
    this.height = 168,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxValue = months.fold<int>(
      0,
      (m, s) => math.max(m, math.max(s.spentMinor, s.incomeMinor)),
    );

    // Build semantics summary
    final summaries = <String>[];
    for (var i = 0; i < months.length; i++) {
      final m = months[i];
      final monthName = AppDate.monthsLong[i];
      if (m.incomeMinor > 0 || m.spentMinor > 0) {
        summaries.add('$monthName: income ${Money.inr(m.incomeMinor)}, spent ${Money.inr(m.spentMinor)}');
      } else {
        summaries.add('$monthName: no data');
      }
    }
    final semanticsLabel = 'Yearly income and spending chart. ${summaries.join('. ')}';

    return Semantics(
      label: semanticsLabel,
      child: SizedBox(
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: onMonthTap == null
                  ? null
                  : (details) {
                      final slot = constraints.maxWidth / 12;
                      final month =
                          (details.localPosition.dx / slot).floor().clamp(0, 11) +
                              1;
                      onMonthTap!(month);
                    },
              child: CustomPaint(
                size: Size.infinite,
                painter: _YearBarsPainter(
                  months: months,
                  maxValue: maxValue,
                  spend: scheme.primary,
                  income: AppColors.success,
                  baseline: scheme.outlineVariant,
                  label: scheme.onSurfaceVariant,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _YearBarsPainter extends CustomPainter {
  final List<YearSlice> months;
  final int maxValue;
  final Color spend;
  final Color income;
  final Color baseline;
  final Color label;
  const _YearBarsPainter({
    required this.months,
    required this.maxValue,
    required this.spend,
    required this.income,
    required this.baseline,
    required this.label,
  });

  static const _labelH = 17.0;
  static const _topPad = 10.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (months.isEmpty) return;
    final baseY = size.height - _labelH;
    final plotH = (baseY - _topPad).clamp(8.0, double.infinity);
    final slot = size.width / months.length;
    final groupW = math.min(26.0, slot * 0.64);
    final barW = (groupW - 3) / 2;

    canvas.drawLine(
      Offset(0, baseY - 0.5),
      Offset(size.width, baseY - 0.5),
      Paint()
        ..color = baseline
        ..strokeWidth = 1,
    );

    for (var i = 0; i < months.length; i++) {
      final s = months[i];
      final cx = slot * i + slot / 2;
      final x = cx - groupW / 2;
      if (maxValue > 0) {
        final incomeH = math.max(0.0, s.incomeMinor / maxValue * plotH);
        final spendH = math.max(0.0, s.spentMinor / maxValue * plotH);
        if (s.incomeMinor > 0) {
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              Rect.fromLTWH(x, baseY - incomeH, barW, incomeH),
              topLeft: const Radius.circular(2),
              topRight: const Radius.circular(2),
            ),
            Paint()..color = income.withValues(alpha: 0.72),
          );
        }
        if (s.spentMinor > 0) {
          canvas.drawRRect(
            RRect.fromRectAndCorners(
              Rect.fromLTWH(x + barW + 3, baseY - spendH, barW, spendH),
              topLeft: const Radius.circular(2),
              topRight: const Radius.circular(2),
            ),
            Paint()..color = spend,
          );
        }
      }

      final tp = TextPainter(
        text: TextSpan(
          text: AppDate.monthsShort[i],
          style: TextStyle(
              color: label, fontSize: 9, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, size.height - tp.height));
    }
  }

  @override
  bool shouldRepaint(_YearBarsPainter old) => true;
}

/// Monday-first calendar shading each day by its share of the month's peak.
class SpendHeatMap extends StatelessWidget {
  final DateTime month;
  final Map<String, int> byDay;
  final Map<String, int> countByDay;
  final int maxMinor;
  final String? selectedKey;
  final ValueChanged<String> onSelect;
  const SpendHeatMap({
    super.key,
    required this.month,
    required this.byDay,
    required this.countByDay,
    required this.maxMinor,
    required this.selectedKey,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cells = monthGridKeys(month);
    final todayKey = AppDate.dateKey(DateTime.now());

    final levelColors = [
      scheme.surfaceContainerHigh,
      scheme.primary.withValues(alpha: 0.18),
      scheme.primary.withValues(alpha: 0.36),
      scheme.primary.withValues(alpha: 0.60),
      scheme.primary,
    ];

    return Column(
      children: [
        Row(
          children: [
            for (final d in AppDate.weekdaysShort)
              Expanded(
                child: Center(
                  child: Text(
                    d.substring(0, 1),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var row = 0; row < cells.length ~/ 7; row++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 1.5),
            child: Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.5),
                      child: _cell(
                        context,
                        cells[row * 7 + col],
                        levelColors,
                        todayKey,
                        scheme,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(
    BuildContext context,
    String? key,
    List<Color> levelColors,
    String todayKey,
    ColorScheme scheme,
  ) {
    if (key == null) return const SizedBox(height: 34);
    final value = byDay[key] ?? 0;
    final count = countByDay[key] ?? 0;
    final level = heatLevel(value, maxMinor);
    final selected = key == selectedKey;
    final isToday = key == todayKey;
    final onDark = level >= 3;
    final date = AppDate.parseKey(key);
    final spoken = count == 0
        ? 'no spend'
        : '$count expense${count == 1 ? '' : 's'}';

    return Semantics(
      button: true,
      selected: selected,
      label:
          '${AppDate.fmtWeekday(date)}, ${AppDate.fmtDate(date)}: $spoken',
      child: InkWell(
        onTap: () => onSelect(key),
        borderRadius: BorderRadius.circular(7),
        child: Container(
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: levelColors[level],
            borderRadius: BorderRadius.circular(7),
            border: selected
                ? Border.all(color: scheme.onSurface, width: 1.6)
                : isToday
                    ? Border.all(color: scheme.primary, width: 1.1)
                    : null,
          ),
          child: Text(
            '${date.day}',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: onDark ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
