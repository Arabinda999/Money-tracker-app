import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/entity_badge.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/budget_status.dart';
import '../settings/theme_controller.dart';
import 'budgets_providers.dart';

/// Phase 4: overall monthly budget + per-category envelopes.
///
/// Spend is measured over the profile's income-day window, so "this month"
/// matches the Home card and the dashboard exactly. Every row shows usage
/// (green < 50% < primary < 80% < amber < 100% < red), and deleting a budget
/// offers instant Undo.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(budgetsViewProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.of(context).text('navBudgets'))),
      body: view.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load budgets: $e',
                style: TextStyle(color: scheme.error)),
          ),
        ),
        data: (d) {
          if (!d.hasAny) {
            return _EmptyBudgets(d: d);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              _StatusCard(d: d),
              const SizedBox(height: 12),
              _OverallCard(overall: d.overall, d: d),
              const SizedBox(height: 18),
              SectionHeader(
                AppStrings.of(context).text('budgetsSectionHeader'),
                trailing: TextButton.icon(
                  onPressed: () => _openEnvelopeEditor(context, ref),
                  icon: const Icon(Icons.add, size: 17),
                  label: Text(AppStrings.of(context).text('addEnvelope'),
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
              ),
              if (d.envelopes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    AppStrings.of(context).text('noEnvelopesYet'),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                )
              else
                for (final e in d.envelopes)
                  _EnvelopeRow(status: e),
            ],
          );
        },
      ),
    );
  }
}

// ---------- empty state ----------

class _EmptyBudgets extends ConsumerWidget {
  final BudgetsViewData d;
  const _EmptyBudgets({required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        const SizedBox(height: 12),
        Text(
          'This month • ${AppDate.fmtMonthYear(d.window.start)}',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        AmountText(
          d.spentMinor,
          style: const TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.6,
          ),
        ),
        Text(
          'spent so far',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                ListTile(
                  onTap: () => _openOverallEditor(context, ref),
                  leading: Icon(Icons.account_balance_wallet_outlined,
                      color: scheme.primary),
                  title: Text(AppStrings.of(context).text('setMonthlyBudget')),
                  subtitle: Text(AppStrings.of(context).text('aCapForEverythingYouSpend')),
                  trailing: const Icon(Icons.chevron_right),
                ),
                const Divider(height: 1),
                ListTile(
                  onTap: () => _openEnvelopeEditor(context, ref),
                  leading: Icon(Icons.category_outlined, color: scheme.primary),
                  title: Text(AppStrings.of(context).text('addAnEnvelope')),
                  subtitle: Text(AppStrings.of(context).text('capOneCategory')),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          AppStrings.of(context).text('budgetEnvelopeHint'),
          textAlign: TextAlign.center,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

// ---------- status header ----------

/// Big usage ring for the headline budget, split into a spent segment and a
/// remaining segment with a small gap so both are readable. Over-budget draws
/// one full danger-coloured arc.
class _SegmentedRing extends StatelessWidget {
  static const _size = 82.0;
  static const _stroke = 9.0;

  final double fraction;
  final Color color;
  final Color track;
  final int spentMinor;
  final int limitMinor;

  const _SegmentedRing({
    required this.fraction,
    required this.color,
    required this.track,
    this.spentMinor = 0,
    this.limitMinor = 0,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (fraction * 100).round();
    final scheme = Theme.of(context).colorScheme;
    String label;
    if (fraction >= 1.0) {
      label = 'Over budget. Spent ${Money.inr(spentMinor)} of ${Money.inr(limitMinor)}';
    } else {
      label = '$pct percent of budget used. Spent ${Money.inr(spentMinor)} of ${Money.inr(limitMinor)}';
    }
    return Semantics(
      label: label,
      child: SizedBox(
        width: _size,
        height: _size,
        child: CustomPaint(
          painter: _SegmentedRingPainter(
            fraction: fraction.clamp(0.0, 1.0),
            color: color,
            track: track,
            stroke: _stroke,
          ),
          child: Center(
            child: Text(
              '$pct%',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: _size * 0.19,
                color: fraction > 0 ? color : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentedRingPainter extends CustomPainter {
  final double fraction;
  final Color color;
  final Color track;
  final double stroke;

  const _SegmentedRingPainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.stroke,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final arcRect =
        (Offset.zero & size).deflate(stroke / 2 + 1);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    const start = -math.pi / 2;
    const full = math.pi * 2;

    if (fraction >= 1) {
      paint.color = color;
      canvas.drawArc(arcRect, start, full, false, paint);
      return;
    }

    // Spent segment and remaining segment, separated by a visible gap.
    const gap = 0.12;
    final spentSweep = fraction * full;
    if (spentSweep > gap) {
      paint.color = color;
      canvas.drawArc(arcRect, start, spentSweep - gap, false, paint);
    } else if (spentSweep > 0) {
      paint.color = color;
      canvas.drawArc(arcRect, start, spentSweep, false, paint);
    }

    final remainingStart = start + spentSweep + gap / 2;
    final remainingSweep = full - spentSweep - gap * 1.5;
    if (remainingSweep > 0) {
      paint.color = track;
      canvas.drawArc(arcRect, remainingStart, remainingSweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SegmentedRingPainter old) =>
      old.fraction != fraction ||
      old.color != color ||
      old.track != track ||
      old.stroke != stroke;
}

class _BudgetKv extends StatelessWidget {
  final String label;
  final int amountMinor;
  final Color? color;

  const _BudgetKv({
    required this.label,
    required this.amountMinor,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
        ),
        AmountText(
          amountMinor,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  final BudgetsViewData d;
  const _StatusCard({required this.d});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final t = AppStrings.of(context);
    final remaining = d.headlineRemainingMinor;
    final over = remaining < 0;
    final usageColor = _usageColor(scheme, palette, d.headlineUsage);

    String? alert;
    Color? alertColor;
    if (d.overCount > 0) {
      alert =
          '${d.overCount} envelope${d.overCount == 1 ? '' : 's'} over budget'
          '${d.watchCount > 0 ? ' · ${d.watchCount} close to the limit' : ''}';
      alertColor = palette.danger;
    } else if (d.watchCount > 0) {
      alert = '${d.watchCount} close to the limit';
      alertColor = palette.warning;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'This month • ${AppDate.fmtMonthYear(d.window.start)}',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: AmountText(
                              d.headlineSpentMinor,
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.6,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'spent',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        _BudgetKv(
                          label: 'Budgeted',
                          amountMinor: d.headlineBudgetMinor,
                        ),
                        _BudgetKv(
                          label: over ? 'Over' : 'Left',
                          amountMinor: remaining.abs(),
                          color: over ? palette.danger : scheme.primary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (d.headlineBudgetMinor > 0) ...[
                const SizedBox(width: 12),
                _SegmentedRing(
                  fraction: d.headlineUsage,
                  color: usageColor,
                  track: scheme.surfaceContainerHighest,
                  spentMinor: d.headlineSpentMinor,
                  limitMinor: d.headlineBudgetMinor,
                ),
              ],
            ],
          ),
          if (d.headlineRolloverMinor > 0) ...[
            const SizedBox(height: 10),
            _Note(
              icon: Icons.autorenew_rounded,
              color: palette.success,
              amountMinor: d.headlineRolloverMinor,
              label: 'carried over from last month',
            ),
          ],
          if (d.headlineUsesEnvelopes && d.unbudgetedSpentMinor > 0) ...[
            const SizedBox(height: 4),
            _Note(
              icon: Icons.receipt_long_outlined,
              color: scheme.onSurfaceVariant,
              amountMinor: d.unbudgetedSpentMinor,
              label: 'outside envelopes — not counted above',
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.event_available_outlined,
                  size: 13, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                t.daysLeft(d.window.daysLeft(DateTime.now())),
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
              ),
              if (alert != null) ...[
                const SizedBox(width: 8),
                Icon(Icons.warning_amber_rounded,
                    size: 14, color: alertColor),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    alert,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: alertColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact explainer line: icon + amount + label.
class _Note extends StatelessWidget {
  final IconData icon;
  final Color color;
  final int amountMinor;
  final String label;

  const _Note({
    required this.icon,
    required this.color,
    required this.amountMinor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        AmountText(
          amountMinor,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
          ),
        ),
      ],
    );
  }
}

// ---------- overall budget card ----------

class _OverallCard extends ConsumerWidget {
  final BudgetStatus? overall;
  final BudgetsViewData d;
  const _OverallCard({required this.overall, required this.d});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    return Card(
      child: ListTile(
        onTap: () => _openOverallEditor(context, ref),
        leading: Icon(Icons.account_balance_wallet_outlined,
            color: scheme.primary),
        title: Text(
          overall == null ? AppStrings.of(context).text('setMonthlyBudget') : AppStrings.of(context).text('overallMonthlyBudget'),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
        ),
        subtitle: overall == null
            ? Text(AppStrings.of(context).text('aCapForEverythingYouSpend'))
            : Row(
                children: [
                  AmountText(
                    overall!.amountMinor,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w800),
                  ),
                  if (overall!.rolloverMinor > 0) ...[
                    const SizedBox(width: 6),
                    Text('↻ +',
                        style: TextStyle(
                            color: palette.success,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                    AmountText(
                      overall!.rolloverMinor,
                      style: TextStyle(
                          color: palette.success,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 4),
                    Text('rolled in',
                        style: TextStyle(
                            color: palette.success,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                  ] else if (overall!.rolloverEnabled) ...[
                    const SizedBox(width: 8),
                    Text('↻ rolls over',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 11.5)),
                  ],
                ],
              ),
        trailing: Icon(overall == null ? Icons.add : Icons.edit_outlined),
      ),
    );
  }
}

// ---------- envelope rows ----------

/// Colour for a usage fraction — matches the ring and envelope bars.
Color _usageColor(ColorScheme scheme, AppPalette palette, double usage) {
  if (usage >= 1) return palette.danger;
  if (usage >= 0.8) return palette.warning;
  if (usage >= 0.5) return scheme.primary;
  return palette.success;
}

class _EnvelopeRow extends ConsumerWidget {
  final BudgetStatus status;
  const _EnvelopeRow({required this.status});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final s = status;
    final color = _usageColor(scheme, palette, s.usage);
    final pct = (s.usage * 100).round();
    String semanticsLabel;
    if (s.health == BudgetHealth.over) {
      semanticsLabel = '$s.categoryName envelope. Over budget by ${Money.inr(s.overMinor)}. $pct percent used.';
    } else {
      semanticsLabel = '$s.categoryName envelope. ${Money.inr(s.remainingMinor)} remaining. $pct percent used.';
    }

    final Widget statusLabel;
    if (s.health == BudgetHealth.over) {
      statusLabel = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Over ',
              style: TextStyle(
                  color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
          AmountText(
            s.overMinor,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ],
      );
    } else {
      statusLabel = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Left ',
              style: TextStyle(
                  color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
          AmountText(
            s.remainingMinor,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w800),
          ),
        ],
      );
    }

    return Semantics(
      button: true,
      label: semanticsLabel,
      child: InkWell(
        onTap: () => _openEnvelopeEditor(
          context,
          ref,
          editing: s,
        ),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            EntityBadge(
              emoji: s.categoryEmoji ?? '🎯',
              label: s.categoryName ?? 'Envelope',
              colorValue: s.categoryColorValue,
              seed: s.categoryId ?? s.id,
              size: 40,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.categoryName ?? 'Envelope',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700),
                        ),
                      ),
                      statusLabel,
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: SizedBox(
                      height: 5,
                      width: double.infinity,
                      child: Stack(
                        children: [
                          Container(color: scheme.surfaceContainerHighest),
                          FractionallySizedBox(
                            widthFactor: s.usage.clamp(0.02, 1.0),
                            child: Container(color: color),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      AmountText(
                        s.spentMinor,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        ' of ',
                        style: TextStyle(
                            color: scheme.onSurfaceVariant, fontSize: 12),
                      ),
                      AmountText(
                        s.effectiveMinor,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (s.rolloverMinor > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '↻ +',
                                style: TextStyle(
                                  color: palette.success,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              AmountText(
                                s.rolloverMinor,
                                style: TextStyle(
                                  color: palette.success,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'rolled',
                                style: TextStyle(
                                  color: palette.success,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: 'Delete budget',
              onPressed: () => _deleteWithUndo(context, ref, s),
              icon: Icon(Icons.delete_outline,
                  size: 20, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    ),
  );
  }
}

// ---------- actions ----------

Future<void> _openOverallEditor(BuildContext context, WidgetRef ref) async {
  final view = ref.read(budgetsViewProvider).value;
  final d = view;
  if (d == null) return;
  await _BudgetEditorSheet.show(
    context,
    categoryId: null,
    categoryName: 'Overall monthly budget',
    categoryEmoji: '💰',
    editing: d.overall,
    thisMonthSpent: d.spentMinor,
    lastMonthSpent: d.prevSpentMinor,
  );
}

Future<void> _openEnvelopeEditor(
  BuildContext context,
  WidgetRef ref, {
  BudgetStatus? editing,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final d = ref.read(budgetsViewProvider).value;
  if (d == null) return;
  // The category stream is lazy (no listener until now): `.value` is still
  // loading at tap time, so await its first emission instead.
  final cats = editing == null
      ? await ref.read(expenseCategoriesProvider.future)
      : const <Category>[];
  if (!context.mounted) return;
  final budgetedIds = {
    for (final e in d.envelopes) e.categoryId,
  };
  final available = [
    for (final c in cats) if (!budgetedIds.contains(c.id)) c,
  ];

  if (editing == null && available.isEmpty) {
    showSnack(
      messenger,
      snack('Every expense category already has an envelope'),
    );
    return;
  }

  await _BudgetEditorSheet.show(
    context,
    categoryId: editing?.categoryId,
    categoryName: editing?.categoryName,
    categoryEmoji: editing?.categoryEmoji,
    categoryColorValue: editing?.categoryColorValue,
    editing: editing,
    availableCategories: editing == null ? available : null,
    thisMonthSpent: editing?.spentMinor ?? 0,
    lastMonthSpent: editing?.prevSpentMinor ?? 0,
  );
}

Future<void> _deleteWithUndo(
  BuildContext context,
  WidgetRef ref,
  BudgetStatus status,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(budgetRepoProvider);
  final rows = await repo.activeWithCategoriesOnce();
  Budget? row;
  for (final (b, _) in rows) {
    if (b.id == status.id) {
      row = b;
      break;
    }
  }
  if (row == null) return; // already gone
  final removedRow = row;

  await repo.deleteById(status.id);
  showSnack(
    messenger,
    snack(
      '${status.categoryName ?? "Overall"} budget deleted',
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          await repo.restoreRow(removedRow);
          showSnack(messenger, snack('Budget restored'));
        },
      ),
    ),
  );
}

// ---------- editor sheet ----------

/// Bottom sheet to create/edit one budget (overall or envelope).
class _BudgetEditorSheet extends ConsumerStatefulWidget {
  final int? categoryId;
  final String? categoryName;
  final String? categoryEmoji;
  final int? categoryColorValue;

  /// When editing, [categoryId]/name/emoji come from this status.
  final BudgetStatus? editing;

  /// Pickable expense categories (only when creating an envelope).
  final List<Category>? availableCategories;

  final int thisMonthSpent;
  final int lastMonthSpent;

  const _BudgetEditorSheet({
    required this.categoryId,
    required this.categoryName,
    required this.categoryEmoji,
    this.categoryColorValue,
    required this.editing,
    required this.thisMonthSpent,
    required this.lastMonthSpent,
    this.availableCategories,
  });

  static Future<void> show(
    BuildContext context, {
    required int? categoryId,
    String? categoryName,
    String? categoryEmoji,
    int? categoryColorValue,
    BudgetStatus? editing,
    List<Category>? availableCategories,
    required int thisMonthSpent,
    required int lastMonthSpent,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => _BudgetEditorSheet(
        categoryId: categoryId,
        categoryName: categoryName,
        categoryEmoji: categoryEmoji,
        categoryColorValue: categoryColorValue,
        editing: editing,
        availableCategories: availableCategories,
        thisMonthSpent: thisMonthSpent,
        lastMonthSpent: lastMonthSpent,
      ),
    );
  }

  @override
  ConsumerState<_BudgetEditorSheet> createState() => _BudgetEditorSheetState();
}

class _BudgetEditorSheetState extends ConsumerState<_BudgetEditorSheet> {
  late int? _categoryId = widget.editing?.categoryId ?? widget.categoryId;
  late final TextEditingController _amountCtrl = TextEditingController(
    text: widget.editing == null
        ? ''
        : _minorToRaw(widget.editing!.amountMinor),
  );
  late bool _rollover = widget.editing?.rolloverEnabled ?? false;
  String? _amountError;

  /// Preserve paise when editing: ₹1,234.50 must round-trip as "1234.50",
  /// not "1234" (which would silently drop the 50 paise on save).
  static String _minorToRaw(int minor) {
    final r = minor ~/ 100, p = minor % 100;
    return p == 0 ? '$r' : '$r.${p.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final minor = Money.parse(_amountCtrl.text);
    if (minor <= 0) {
      setState(() => _amountError = 'Enter an amount');
      return;
    }
    // Never let a missing pick silently become an overall budget.
    if (widget.availableCategories != null && widget.editing == null &&
        _categoryId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(snack('Pick a category first'));
      return;
    }
    final repo = ref.read(budgetRepoProvider);
    await repo.upsert(
      categoryId: _categoryId,
      amountMinor: minor,
      rollover: _rollover,
    );
    if (mounted) {
      Navigator.of(context).pop();
      showSnack(ScaffoldMessenger.of(context), snack('Budget saved'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final categories = widget.availableCategories;
    final picking = categories != null && widget.editing == null;

    final editing = widget.editing;
    final title = editing != null
        ? (editing.categoryId == null
            ? 'Edit overall budget'
            : 'Edit ${editing.categoryName} envelope')
        : (widget.availableCategories != null
            ? 'New envelope'
            : 'Set monthly budget');

    // Round last month's spend to the nearest ₹100 as a starting hint
    // (ceil always nudged the suggestion up to the next hundred).
    final lastMonthR100 =
        ((widget.lastMonthSpent + 5000) ~/ 10000) * 10000; // minor units

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (picking) ...[
              DropdownButtonFormField<int>(
                initialValue: _categoryId,
                // Let the field (not the widest item) decide the width, so a
                // badge + name row never gets unbounded constraints.
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final c in categories)
                    DropdownMenuItem(
                      value: c.id,
                      child: Row(
                        children: [
                          EntityBadge(
                            emoji: c.emoji,
                            label: c.name,
                            colorValue: c.colorValue,
                            seed: c.id,
                            size: 26,
                            shape: EntityBadgeShape.rounded,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _categoryId = v),
              ),
              const SizedBox(height: 14),
            ] else ...[
              Row(
                children: [
                  EntityBadge(
                    emoji: widget.categoryEmoji ?? '💰',
                    label: widget.categoryName ?? '',
                    colorValue: widget.categoryColorValue ?? 0,
                    seed: widget.categoryId ?? 0,
                    size: 30,
                    shape: EntityBadgeShape.rounded,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.categoryName ?? '',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _amountCtrl,
              autofocus: widget.editing == null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: 'Monthly limit',
                prefixText: '₹ ',
                errorText: _amountError,
                border: const OutlineInputBorder(),
                helperText: 'Rupees per month',
              ),
              onChanged: (_) {
                if (_amountError != null) {
                  setState(() => _amountError = null);
                }
              },
            ),
            const SizedBox(height: 10),
            if (!privacy)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (widget.lastMonthSpent > 0)
                    ActionChip(
                      avatar: const Icon(Icons.history, size: 15),
                      label:
                          Text('Last month: ₹${Money.group(lastMonthR100 ~/ 100)}'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        _amountCtrl.text = (lastMonthR100 ~/ 100).toString();
                        setState(() => _amountError = null);
                      },
                    ),
                  if (widget.thisMonthSpent > 0)
                    InputChip(
                      avatar: const Icon(Icons.trending_up, size: 15),
                      label: Text(
                          'This month: ₹${Money.group(widget.thisMonthSpent ~/ 100)}'),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        _amountCtrl.text =
                            (widget.thisMonthSpent ~/ 100).toString();
                        setState(() => _amountError = null);
                      },
                    ),
                ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(AppStrings.of(context).text('rollOverUnusedBudget')),
              subtitle: Text(
                  AppStrings.of(context).text('rollOverUnusedBudgetSubtitle'),
                  style: TextStyle(fontSize: 12)),
              value: _rollover,
              onChanged: (v) => setState(() => _rollover = v),
            ),
            if (_rollover)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  widget.editing != null &&
                          widget.editing!.rolloverMinor > 0
                      ? (privacy
                          ? 'Includes last month\'s leftover in this window. '
                              'Overspending never carries a negative balance.'
                          : 'Includes '
                              '${Money.inr(widget.editing!.rolloverMinor)} '
                              'carried over from last month. Overspending never '
                              'carries a negative balance.')
                      : 'Unused money carries over once; overspending never '
                          'carries a negative balance.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _save,
                child: Text(widget.editing == null ? 'Create budget' : 'Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
