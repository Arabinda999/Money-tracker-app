import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/entity_tone.dart';
import 'emoji_icon.dart';

/// Shape used by [EntityBadge]. Avatars in lists are circles; chips use a
/// softly rounded square so the tonal tint reads as a tile.
enum EntityBadgeShape { circle, rounded }

/// Tonal icon avatar for a category / account / entity.
///
/// The same widget is used in History, Home, Budgets, Reports, Loans and the
/// Quick Add chips, so a category always looks the same everywhere and in
/// every theme (light, dark, AMOLED).
class EntityBadge extends StatelessWidget {
  final String emoji;
  final String? label;
  final int colorValue;
  final int seed;
  final double size;
  final double iconSize;
  final bool selected;
  final EntityBadgeShape shape;

  const EntityBadge({
    super.key,
    required this.emoji,
    this.label,
    required this.colorValue,
    this.seed = 0,
    this.size = 42,
    double? iconSize,
    this.selected = false,
    this.shape = EntityBadgeShape.circle,
  }) : iconSize = iconSize ?? size * 0.45;

  @override
  Widget build(BuildContext context) {
    final tone = EntityTone.of(context, colorValue, seed: seed);
    final radius = shape == EntityBadgeShape.circle
        ? BorderRadius.circular(size / 2)
        : BorderRadius.circular(size * 0.32);
    return Semantics(
      label: label == null ? null : '$label icon',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: AppMotion.maybe(context, AppMotion.fast),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: selected ? tone.selectedContainer : tone.container,
          borderRadius: radius,
          border: selected
              ? Border.all(color: tone.accent, width: 1.6)
              : Border.all(
                  color: tone.accent.withValues(alpha: 0.22),
                  width: 1,
                ),
        ),
        alignment: Alignment.center,
        child: EmojiIcon(
          emoji,
          label: label,
          size: iconSize,
          color: selected ? tone.onSelectedContainer : tone.onContainer,
        ),
      ),
    );
  }
}

/// Accessible tonal selectable chip used for categories and accounts.
///
/// * Distinct per-entity tint (from the stored colour, AA-corrected).
/// * Selected state uses a stronger tint, a 2dp accent outline and a check
///   mark — never colour alone.
/// * Tapping animates a subtle press scale (disabled under reduce-motion).
class EntityChip extends StatefulWidget {
  final String emoji;
  final String label;
  final int colorValue;
  final int seed;
  final bool selected;
  final VoidCallback onTap;

  const EntityChip({
    super.key,
    required this.emoji,
    required this.label,
    required this.colorValue,
    this.seed = 0,
    required this.selected,
    required this.onTap,
  });

  @override
  State<EntityChip> createState() => _EntityChipState();
}

class _EntityChipState extends State<EntityChip> {
  double _scale = 1.0;

  void _setScale(double value) {
    if (!mounted || _scale == value) return;
    setState(() => _scale = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final tone = EntityTone.of(context, widget.colorValue, seed: widget.seed);
    final duration = reduceMotion ? Duration.zero : AppMotion.fast;
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.selected
          ? '${widget.label}, selected'
          : widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => _setScale(0.96),
        onTapUp: (_) => _setScale(1.0),
        onTapCancel: () => _setScale(1.0),
        child: AnimatedScale(
          scale: _scale,
          duration: duration,
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: duration,
            padding: const EdgeInsets.fromLTRB(10, 9, 14, 9),
            decoration: BoxDecoration(
              color: widget.selected
                  ? tone.selectedContainer
                  : tone.container,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: widget.selected
                    ? tone.accent
                    : tone.accent.withValues(alpha: 0.28),
                width: widget.selected ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                EmojiIcon(
                  widget.emoji,
                  label: widget.label,
                  size: 18,
                  color: widget.selected
                      ? tone.onSelectedContainer
                      : tone.onContainer,
                ),
                const SizedBox(width: 8),
                Text(
                  widget.label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: widget.selected
                        ? FontWeight.w800
                        : FontWeight.w700,
                    color: widget.selected
                        ? tone.onSelectedContainer
                        : tone.onContainer,
                  ),
                ),
                if (widget.selected) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.check_circle_rounded,
                    key: const ValueKey('entity-chip-check'),
                    size: 18,
                    color: tone.onSelectedContainer,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
