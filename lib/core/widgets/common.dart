import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'emoji_icon.dart';

/// Big empty state used across screens. Pass [icon] for a themeable Material
/// symbol, or [emoji] for content where an emoji is intentional.
class EmptyState extends StatelessWidget {
  final String? emoji;
  final IconData? icon;
  final String title;
  final String message;
  final Widget? action;
  const EmptyState({
    super.key,
    this.emoji,
    this.icon,
    required this.title,
    required this.message,
    this.action,
  }) : assert(emoji != null || icon != null, 'Provide emoji or icon');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: icon != null
                  ? Icon(icon, size: 44, color: palette.gold)
                  : EmojiIcon(emoji!, label: title, size: 44, color: palette.gold),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  const SectionHeader(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Circular budget-usage ring with % in the middle. Colour by usage:
/// green < 50%, amber < 80%, red at 100%+, scheme.primary otherwise.
class ProgressRing extends StatelessWidget {
  final double fraction; // 0..1+
  final double size;
  final double stroke;
  const ProgressRing({
    super.key,
    required this.fraction,
    this.size = 76,
    this.stroke = 9,
  });

  Color _color(ColorScheme scheme, AppPalette palette) {
    if (fraction >= 1) return palette.danger;
    if (fraction >= 0.8) return palette.warning;
    if (fraction >= 0.5) return scheme.primary;
    return palette.success;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final clamped = fraction.clamp(0.0, 1.0);
    final pct = (fraction * 100).round();
    return Semantics(
      label: '$pct% used',
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(
            fraction: clamped,
            color: _color(scheme, palette),
            track: scheme.surfaceContainerHighest,
            stroke: stroke,
          ),
          child: Center(
            child: Text(
              '$pct%',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: size * 0.19,
                color: fraction > 0
                    ? _color(scheme, palette)
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color color;
  final Color track;
  final double stroke;
  const _RingPainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.stroke,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final inset = stroke / 2 + 1;
    final arcRect = rect.deflate(inset);
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color;
    const startAngle = -3.141592653589793 / 2; // top
    canvas.drawArc(arcRect, 0, 6.283185307179586, false, trackPaint);
    canvas.drawArc(
      arcRect,
      startAngle,
      6.283185307179586 * fraction,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}
