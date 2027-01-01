import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/entity_badge.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/services/net_worth_service.dart';
import 'net_worth_providers.dart';

/// Automatic net worth: assets (accounts + gold + holdings) minus liabilities
/// (loan outstanding, card dues, money borrowed). Snapshots are written once
/// a day so the trend chart has history without manual entry.
class NetWorthScreen extends ConsumerWidget {
  /// When embedded as a tab we skip the Scaffold/AppBar.
  final bool embedded;
  const NetWorthScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(netWorthBreakdownProvider);
    final body = async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load net worth: $e'),
        ),
      ),
      data: (b) => _NetWorthBody(breakdown: b),
    );

    if (embedded) return body;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.of(context).text('netWorthTitle')),
        actions: [
          IconButton(
            tooltip: 'Customise',
            icon: const Icon(Icons.tune_rounded),
            onPressed: () => _openCustomise(context, ref),
          ),
        ],
      ),
      body: body,
    );
  }
}

class _NetWorthBody extends ConsumerWidget {
  final NetWorthBreakdown breakdown;
  const _NetWorthBody({required this.breakdown});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(netWorthSelectionProvider);
    final snapshots = ref.watch(netWorthSnapshotsProvider).asData?.value ?? [];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        _HeroCard(breakdown: breakdown, selection: selection),
        const SizedBox(height: 12),
        _StackedBar(breakdown: breakdown),
        const SizedBox(height: 12),
        _Insights(breakdown: breakdown),
        const SizedBox(height: 18),
        SectionHeader(
          'Breakdown',
          trailing: TextButton.icon(
            onPressed: () => _openCustomise(context, ref),
            icon: const Icon(Icons.tune_rounded, size: 16),
            label: Text(AppStrings.of(context).text('netWorthCustomise')),
          ),
        ),
        if (breakdown.assets.isEmpty && breakdown.liabilities.isEmpty)
          EmptyState(
            emoji: '📈',
            title: AppStrings.of(context).text('nothingToShowYet'),
            message: AppStrings.of(context).text('nothingToShowYetMsg'),
          )
        else ...[
          for (final a in breakdown.assets) _AssetRow(asset: a),
          if (breakdown.liabilities.isNotEmpty) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                AppStrings.of(context).text('liabilities'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 4),
            for (final l in breakdown.liabilities) _LiabilityRow(liability: l),
          ],
        ],
        const SizedBox(height: 18),
        _TrendCard(snapshots: snapshots),
      ],
    );
  }
}

class _HeroCard extends ConsumerWidget {
  final NetWorthBreakdown breakdown;
  final NetWorthSelection selection;
  const _HeroCard({required this.breakdown, required this.selection});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final snapshots = ref.watch(netWorthSnapshotsProvider).asData?.value ?? [];
    final change = _changeVsLastMonth(breakdown.netMinor, snapshots);
    final chip = selection.preset == 'custom'
        ? 'Custom: ${breakdown.includedCount} of ${breakdown.totalCount} included'
        : selection.preset == 'liquid'
            ? 'Liquid assets'
            : 'All assets';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primaryContainer, scheme.secondaryContainer],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Net worth',
                  style: TextStyle(
                    color: scheme.onPrimaryContainer.withAlpha(200),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Material(
                color: scheme.surface.withAlpha(120),
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => _openCustomise(context, ref),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          chip,
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.tune_rounded,
                          size: 13,
                          color: scheme.onPrimaryContainer,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AmountText(
              breakdown.netMinor,
              style: TextStyle(
                color: scheme.onPrimaryContainer,
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
          ),
          const SizedBox(height: 4),
          if (change == null)
            Text(
              'Add snapshots over time to see the change',
              style: TextStyle(
                color: scheme.onPrimaryContainer.withAlpha(170),
                fontSize: 12,
              ),
            )
          else
            Row(
              children: [
                Icon(
                  change >= 0
                      ? Icons.trending_up_rounded
                      : Icons.trending_down_rounded,
                  size: 16,
                  color: change >= 0 ? palette.success : palette.danger,
                ),
                const SizedBox(width: 4),
                AmountText(
                  change,
                  withSign: true,
                  style: TextStyle(
                    color: change >= 0 ? palette.success : palette.danger,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  ' vs last month',
                  style: TextStyle(
                    color: scheme.onPrimaryContainer.withAlpha(170),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

int? _changeVsLastMonth(int current, List<NetWorthSnapshot> snapshots) {
  if (snapshots.isEmpty) return null;
  final now = DateTime.now();
  // Latest snapshot that belongs to an earlier calendar month.
  for (final s in snapshots) {
    final d = DateTime.tryParse(s.dateKey);
    if (d == null) continue;
    if (d.year < now.year || (d.year == now.year && d.month < now.month)) {
      return current - (s.assetsMinor - s.liabilitiesMinor);
    }
  }
  return null;
}

class _StackedBar extends StatelessWidget {
  final NetWorthBreakdown breakdown;
  const _StackedBar({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final total = breakdown.assetsMinor + breakdown.liabilitiesMinor;
    final assetFlex = total == 0
        ? 1
        : math.max(1, (breakdown.assetsMinor * 1000 / total).round());
    final liabilityFlex = total == 0
        ? 1
        : math.max(1, (breakdown.liabilitiesMinor * 1000 / total).round());

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _LegendDot(color: palette.success, label: 'Assets'),
              const SizedBox(width: 14),
              _LegendDot(color: palette.danger, label: 'Liabilities'),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: SizedBox(
              height: 12,
              child: Row(
                children: [
                  Expanded(
                    flex: assetFlex,
                    child: Container(color: palette.success),
                  ),
                  Expanded(
                    flex: liabilityFlex,
                    child: Container(color: palette.danger),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AmountText(
                  breakdown.assetsMinor,
                  style: TextStyle(
                    color: palette.success,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              AmountText(
                breakdown.liabilitiesMinor,
                style: TextStyle(
                  color: palette.danger,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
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
  Widget build(BuildContext context) => Row(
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
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
}

class _Insights extends StatelessWidget {
  final NetWorthBreakdown breakdown;
  const _Insights({required this.breakdown});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final debt = breakdown.debtToAssetPct;
    final liquid = breakdown.liquidRatio;
    final debtTone = debt <= 40 ? palette.success : (debt <= 60 ? palette.warning : palette.danger);
    final liquidTone = liquid >= 1 ? palette.success : (liquid >= 0.5 ? palette.warning : palette.danger);

    return Row(
      children: [
        Expanded(
          child: _InsightTile(
            label: 'Debt-to-asset',
            value: '${debt.toStringAsFixed(0)}%',
            hint: debt <= 40 ? 'Healthy' : (debt <= 60 ? 'Watch it' : 'High'),
            color: debtTone,
            icon: Icons.balance_rounded,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _InsightTile(
            label: 'Liquid ratio',
            value: liquid.toStringAsFixed(1),
            hint: liquid >= 1 ? 'Covers debt' : 'Below debt',
            color: liquidTone,
            icon: Icons.water_drop_outlined,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _InsightTile(
            label: 'Assets',
            value: '${breakdown.includedCount}',
            hint: 'in net worth',
            color: scheme.primary,
            icon: Icons.account_balance_wallet_outlined,
          ),
        ),
      ],
    );
  }
}

class _InsightTile extends StatelessWidget {
  final String label;
  final String value;
  final String hint;
  final Color color;
  final IconData icon;
  const _InsightTile({
    required this.label,
    required this.value,
    required this.hint,
    required this.color,
    required this.icon,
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
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurfaceVariant.withAlpha(160),
              fontSize: 9.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _AssetRow extends StatelessWidget {
  final NetWorthAsset asset;
  const _AssetRow({required this.asset});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          EntityBadge(
            emoji: asset.emoji,
            label: asset.label,
            colorValue: 0,
            seed: asset.label.hashCode,
            size: 36,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  asset.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _groupLabel(asset.group),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          AmountText(
            asset.valueMinor,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LiabilityRow extends StatelessWidget {
  final NetWorthLiability liability;
  const _LiabilityRow({required this.liability});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          EmojiIcon(
            liability.emoji,
            label: liability.label,
            size: 16,
            color: palette.danger,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              liability.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          AmountText(
            liability.valueMinor,
            style: TextStyle(
              color: palette.danger,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

String _groupLabel(AssetGroup g) => switch (g) {
      AssetGroup.goldSilver => 'Gold & Silver',
      AssetGroup.deposits => 'Deposits',
      AssetGroup.market => 'Market',
      AssetGroup.smallSavings => 'Small savings',
      AssetGroup.other => 'Other',
      AssetGroup.cashOther => 'Cash & bank',
    };

// ---------------- Trend ----------------

class _TrendCard extends StatefulWidget {
  final List<NetWorthSnapshot> snapshots;
  const _TrendCard({required this.snapshots});

  @override
  State<_TrendCard> createState() => _TrendCardState();
}

class _TrendCardState extends State<_TrendCard> {
  String _range = '6M';

  List<NetWorthSnapshot> _filtered() {
    final now = DateTime.now();
    final days = switch (_range) {
      '1M' => 31,
      '6M' => 183,
      '1Y' => 366,
      _ => 100000,
    };
    final cutoff = now.subtract(Duration(days: days));
    final rows = [
      for (final s in widget.snapshots)
        if (DateTime.tryParse(s.dateKey)?.isAfter(cutoff) ?? false) s,
    ];
    // One point per month (latest wins) keeps the chart readable.
    final byMonth = <String, NetWorthSnapshot>{};
    for (final s in rows) {
      final d = DateTime.tryParse(s.dateKey);
      if (d == null) continue;
      byMonth['${d.year}-${d.month.toString().padLeft(2, '0')}'] = s;
    }
    final out = byMonth.values.toList()
      ..sort((a, b) => a.dateKey.compareTo(b.dateKey));
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final points = _filtered();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Trend',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: '1M', label: Text('1M')),
                  ButtonSegment(value: '6M', label: Text('6M')),
                  ButtonSegment(value: '1Y', label: Text('1Y')),
                  ButtonSegment(value: 'All', label: Text('All')),
                ],
                selected: {_range},
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  textStyle: WidgetStatePropertyAll(
                    TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                onSelectionChanged: (s) => setState(() => _range = s.first),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (points.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Snapshots build up automatically each day.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
            )
          else
            _Bars(points: points),
        ],
      ),
    );
  }
}

class _Bars extends StatelessWidget {
  final List<NetWorthSnapshot> points;
  const _Bars({required this.points});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final values = [
      for (final p in points) p.assetsMinor - p.liabilitiesMinor,
    ];
    final maxV = values.fold<int>(1, (m, v) => math.max(m, v.abs()));
    final minV = values.fold<int>(0, (m, v) => math.min(m, v));
    final span = math.max(1, maxV - math.min(0, minV));

    return SizedBox(
      height: 140,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < points.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor:
                              (values[i].abs() / span).clamp(0.02, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: values[i] >= 0
                                  ? palette.success.withAlpha(180)
                                  : palette.danger.withAlpha(180),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _monthLabel(points[i].dateKey),
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 8.5,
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

String _monthLabel(String dateKey) {
  final d = DateTime.tryParse(dateKey);
  if (d == null) return '';
  const m = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];
  return m[d.month - 1];
}

// ---------------- Customise ----------------

void _openCustomise(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const _CustomiseSheet(),
  );
}

class _CustomiseSheet extends ConsumerWidget {
  const _CustomiseSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final selection = ref.watch(netWorthSelectionProvider);
    final controller = ref.read(netWorthSelectionProvider.notifier);
    final breakdown = ref.watch(netWorthBreakdownProvider).asData?.value;
    final assets = ref.watch(assetsStreamProvider).asData?.value ?? [];

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.92,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Customise net worth',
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
          const SizedBox(height: 4),
          Text(
            'Choose which assets count. Presets are quick starting points.',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(AppStrings.of(context).text('netWorthLiquid')),
                selected: selection.preset == 'liquid',
                onSelected: (_) => controller.setPreset('liquid'),
              ),
              ChoiceChip(
                label: Text(AppStrings.of(context).text('netWorthTotal')),
                selected: selection.preset == 'total',
                onSelected: (_) => controller.setPreset('total'),
              ),
              ChoiceChip(
                label: Text(AppStrings.of(context).text('netWorthCustom')),
                selected: selection.preset == 'custom',
                onSelected: (_) => controller.setPreset('custom'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Categories',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          for (final g in AssetGroup.values)
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(_groupLabel(g), style: const TextStyle(fontSize: 14)),
              value: selection.includes(g),
              onChanged: (_) => controller.toggleGroup(g),
            ),
          if (assets.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Individual items',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
            for (final a in assets)
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                secondary: EmojiIcon(a.type.emoji, label: a.name, size: 18),
                title: Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
                value: a.includeInNetWorth,
                onChanged: (v) async {
                  await ref
                      .read(assetRepoProvider)
                      .setIncludeInNetWorth(a.id, v);
                },
              ),
          ],
          const SizedBox(height: 8),
          if (breakdown != null)
            Text(
              'Currently including ${breakdown.includedCount} of '
              '${breakdown.totalCount} items.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
              ),
            ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(AppStrings.of(context).text('done')),
          ),
        ],
      ),
    );
  }
}
