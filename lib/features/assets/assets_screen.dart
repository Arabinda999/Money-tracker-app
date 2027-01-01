/// Assets (Wealth Hub) screen - combines Gold Tracker + Net Worth.
library;

import 'dart:math' as math;

import 'package:dhan_diary/core/i18n/app_strings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/calc/calc.dart';
import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/calc_info.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart' hide GoldHolding;
import '../../domain/models/enums.dart';
import '../../domain/models/gold_holding.dart';
import '../../domain/services/net_worth_service.dart';
import '../../features/goals/goals_screen.dart';
import '../../features/gold/gold_editor_sheet.dart';
import '../../features/gold/gold_providers.dart';
import '../../features/gold/gold_rate_service.dart';
import '../../features/net_worth/net_worth_providers.dart';
import '../../features/net_worth/net_worth_screen.dart';
import 'asset_detail_screen.dart';
import 'asset_editor_sheet.dart';

/// Wealth Hub: Overview | Holdings | Net worth | Goals.
class AssetsScreen extends ConsumerWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.totalAssets),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: t.overviewTab),
              Tab(text: t.holdingsTab),
              Tab(text: t.netWorthTab),
              Tab(text: t.goalsTab),
            ],
          ),
          actions: [
            IconButton(
              tooltip: t.setGoldRate,
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _editGoldRate(context, ref),
            ),
          ],
        ),
        body: const TabBarView(
          children: [
            _OverviewTab(),
            _HoldingsTab(),
            _NetWorthTab(),
            _GoalsTab(),
          ],
        ),
        floatingActionButton: const _HubFab(),
      ),
    );
  }
}

/// Asks for the current 24K rate and stores it locally.
Future<void> _editGoldRate(BuildContext context, WidgetRef ref) async {
  final service = ref.read(goldRateServiceProvider);
  final int currentMinor = service.savedRate ?? ref.read(goldRateProvider);
  var input = (currentMinor / 100).toStringAsFixed(0);

  final saved = await showDialog<bool>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    builder: (context) => AlertDialog(
      title: const Text('Set 24K gold rate'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter the current 24K price per gram. The app is offline, so it '
              'cannot fetch live bullion rates — this value drives all gold '
              'valuations until you change it.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            TextFormField(
              initialValue: input,
              autofocus: true,
              onChanged: (v) => input = v,
              decoration: const InputDecoration(
                labelText: 'Price per gram (24K)',
                prefixText: '₹ ',
              ),
              keyboardType: TextInputType.number,
            ),
            if (service.isStale) ...[
              const SizedBox(height: 10),
              Text(
                service.savedAt == null
                    ? 'Using the fallback ₹6,500/g until you set a rate.'
                    : 'Your saved rate is over ${kGoldRateStaleAfterHours}h old.',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Save'),
        ),
      ],
    ),
  );

  if (saved != true) return;
  final rupees = double.tryParse(input.trim());
  if (rupees == null || rupees <= 0) {
    if (context.mounted) {
      showSnack(
        ScaffoldMessenger.of(context),
        snack('Enter a rate greater than zero'),
      );
    }
    return;
  }
  await service.setManualRate((rupees * 100).round());
  if (context.mounted) {
    showSnack(ScaffoldMessenger.of(context), snack('Gold rate updated'));
  }
}

/// Overview: total wealth, gold summary, allocation and top movers.
class _OverviewTab extends ConsumerWidget {
  const _OverviewTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final holdingsAsync = ref.watch(activeGoldHoldingsStreamProvider);
    final summary = ref.watch(goldPortfolioSummaryProvider);
    final rate = ref.watch(goldRateProvider);
    final assets = ref.watch(assetsStreamProvider).asData?.value ?? const [];
    final breakdown = ref.watch(netWorthBreakdownProvider).asData?.value;

    return RefreshIndicator(
      onRefresh: () async => ref.read(goldRateServiceProvider).reload(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _WealthHero(breakdown: breakdown, assets: assets),
          const SizedBox(height: 12),
          _PortfolioSummaryCard(summary: summary, rate: rate),
          const SizedBox(height: 16),
          if (breakdown != null) _AllocationCard(breakdown: breakdown),
          if (breakdown != null) const SizedBox(height: 16),
          _TopMovers(assets: assets, summary: summary),
          const SizedBox(height: 16),
          SectionHeader(
            t.goldHoldings,
            trailing: TextButton.icon(
              onPressed: () => GoldEditorSheet.show(context),
              icon: const Icon(Icons.add, size: 17),
              label: Text(
                t.add,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          holdingsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '${t.couldNotLoadHoldings}: $e',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
            data: (holdings) {
              if (holdings.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 24),
                  child: EmptyState(
                    icon: Icons.diamond_outlined,
                    title: t.noGoldHoldingsTitle,
                    message: t.noGoldHoldingsMessage,
                    action: FilledButton.icon(
                      onPressed: () => GoldEditorSheet.show(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(t.addHolding),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final holding in holdings.take(3))
                    _HoldingCard(holding: holding),
                ],
              );
            },
          ),
          _SoldHoldingsSection(),
        ],
      ),
    );
  }
}

/// Holdings: every asset grouped by category, gold first.
class _HoldingsTab extends ConsumerWidget {
  const _HoldingsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final assetsAsync = ref.watch(assetsStreamProvider);
    final gold = ref.watch(goldPortfolioSummaryProvider);

    return assetsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Could not load assets: $e')),
      data: (assets) {
        final grouped = <AssetGroup, List<Asset>>{};
        for (final a in assets) {
          grouped.putIfAbsent(a.type.group, () => []).add(a);
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${assets.length + gold.holdings.where((h) => !h.isSold).length} holdings',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => AssetEditorSheet.show(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add asset'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (gold.holdings.any((h) => !h.isSold)) ...[
              _GroupHeader(
                emoji: '🥇',
                label: 'Gold & Silver',
                totalMinor: gold.totalCurrentValueMinor,
              ),
              for (final h in gold.holdings.where((h) => !h.isSold))
                _GoldHoldingRow(holding: h, rate: gold.currentRatePerGramMinor),
              const SizedBox(height: 14),
            ],
            for (final entry in grouped.entries)
              if (entry.key != AssetGroup.goldSilver) ...[
                _GroupHeader(
                  emoji: _groupEmoji(entry.key),
                  label: _groupLabel(entry.key),
                  totalMinor: entry.value.fold(
                    0,
                    (s, a) => s + a.currentValueMinor,
                  ),
                ),
                for (final a in entry.value) _AssetRow(asset: a),
                const SizedBox(height: 14),
              ],
            if (assets.isEmpty && !gold.holdings.any((h) => !h.isSold))
              const EmptyState(
                emoji: '💼',
                title: 'Your wealth, in one place',
                message:
                    'Add fixed deposits, stocks, mutual funds, PPF, property — anything you own. Net worth updates automatically.',
              ),
          ],
        );
      },
    );
  }
}

class _GroupHeader extends StatelessWidget {
  final String emoji;
  final String label;
  final int totalMinor;
  const _GroupHeader({
    required this.emoji,
    required this.label,
    required this.totalMinor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
      child: Row(
        children: [
          EmojiIcon(emoji, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
            ),
          ),
          AmountText(
            totalMinor,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _GoldHoldingRow extends StatelessWidget {
  final GoldHolding holding;
  final int rate;
  const _GoldHoldingRow({required this.holding, required this.rate});

  @override
  Widget build(BuildContext context) {
    final v = GoldValuation(
      holding: holding,
      currentRatePerGramMinor: rate,
      asOf: DateTime.now(),
    );
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: CircleAvatar(
        backgroundColor:
            Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Text(_purityLabel(holding.purity)),
      ),
      title: Text(
        '${holding.grams.toStringAsFixed(1)} g · ${holding.vendor ?? 'Gold'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        '${AppDate.fmtDateShort(DateTime.tryParse(holding.dateKey) ?? DateTime.now())}'
        ' · ${_purityLabel(holding.purity)}',
        style: const TextStyle(fontSize: 11),
      ),
      trailing: AmountText(
        v.currentValueMinor,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      onTap: () => GoldEditorSheet.show(context, holding: holding),
    );
  }
}

class _AssetRow extends StatelessWidget {
  final Asset asset;
  const _AssetRow({required this.asset});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final gain = asset.currentValueMinor - asset.investedMinor;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: CircleAvatar(
        backgroundColor: scheme.surfaceContainerHighest,
        child: EmojiIcon(asset.type.emoji, size: 18, color: scheme.primary),
      ),
      title: Text(
        asset.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        asset.maturityDateKey == null
            ? asset.type.label
            : '${asset.type.label} · matures '
                '${AppDate.fmtDateShort(DateTime.tryParse(asset.maturityDateKey!) ?? DateTime.now())}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AmountText(
            asset.currentValueMinor,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
          if (asset.investedMinor > 0)
            Text(
              '${gain >= 0 ? '+' : ''}${(gain / 100).round()}',
              style: TextStyle(
                color: gain >= 0
                    ? AppPalette.of(context).success
                    : AppPalette.of(context).danger,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AssetDetailScreen(assetId: asset.id),
        ),
      ),
    );
  }
}

class _GoalsTab extends StatelessWidget {
  const _GoalsTab();

  @override
  Widget build(BuildContext context) => const GoalsScreen(embedded: true);
}

/// Net Worth tab content
class _NetWorthTab extends ConsumerWidget {
  const _NetWorthTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NetWorthScreen(embedded: true);
  }
}

/// Context-aware FAB: adds an asset on Overview/Holdings, a goal on Goals,
/// and hides on Net worth (that tab is read-only).
class _HubFab extends ConsumerWidget {
  const _HubFab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: tab,
      builder: (context, _) {
        if (tab.index == 2) return const SizedBox.shrink();
        final isGoals = tab.index == 3;
        return FloatingActionButton.extended(
          onPressed: () {
            if (isGoals) {
              openGoalWizard(context, ref);
            } else {
              AssetEditorSheet.show(context);
            }
          },
          icon: Icon(isGoals ? Icons.flag_outlined : Icons.add),
          label: Text(isGoals ? 'New goal' : 'Add asset'),
        );
      },
    );
  }
}

String _purityLabel(GoldPurity p) => '${p.name.substring(1)}K';

String _groupLabel(AssetGroup g) => switch (g) {
      AssetGroup.goldSilver => 'Gold & Silver',
      AssetGroup.deposits => 'Deposits',
      AssetGroup.market => 'Market',
      AssetGroup.smallSavings => 'Small savings',
      AssetGroup.other => 'Other',
      AssetGroup.cashOther => 'Cash & bank',
    };

String _groupEmoji(AssetGroup g) => switch (g) {
      AssetGroup.goldSilver => '🥇',
      AssetGroup.deposits => '🏦',
      AssetGroup.market => '📈',
      AssetGroup.smallSavings => '🛡️',
      AssetGroup.other => '🏠',
      AssetGroup.cashOther => '💵',
    };

/// Total wealth hero: assets, invested, gain and XIRR.
class _WealthHero extends ConsumerWidget {
  final NetWorthBreakdown? breakdown;
  final List<Asset> assets;
  const _WealthHero({required this.breakdown, required this.assets});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final gold = ref.watch(goldPortfolioSummaryProvider);
    final invested = gold.totalInvestedMinor +
        assets.fold<int>(0, (s, a) => s + a.investedMinor);
    final current = breakdown?.assetsMinor ??
        gold.totalCurrentValueMinor +
            assets.fold<int>(0, (s, a) => s + a.currentValueMinor);
    final gain = current - invested;
    final positive = gain >= 0;

    // XIRR from dated money-in and one money-out today. Falls back to 0 when
    // there is not enough history.
    final flows = <CashFlow>[];
    for (final a in assets) {
      if (a.investedMinor <= 0) continue;
      flows.add(
        CashFlow(DateTime.tryParse(a.startDateKey) ?? DateTime.now(), -a.investedMinor),
      );
    }
    for (final h in gold.holdings.where((h) => !h.isSold)) {
      flows.add(
        CashFlow(DateTime.tryParse(h.dateKey) ?? DateTime.now(), -h.investedMinor),
      );
    }
    if (current > 0) flows.add(CashFlow(DateTime.now(), current));
    final xirr = Returns.xirrPct(flows);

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
                  t.totalAssets,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer.withAlpha(200),
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              CalcInfoButton(
                title: t.howTotalAssetsCalculated,
                formula:
                    'Total assets = cash & bank balances + gold (grams × rate × '
                    'purity) + every holding marked "Include in net worth".\n\n'
                    'XIRR solves the dated cash-flow equation below for the '
                    'annual rate r:\n'
                    'Σ CFₜ / (1 + r)^(daysₜ/365) = 0',
                inputs: [
                  ('Holdings counted', '${breakdown?.includedCount ?? 0}'),
                  ('Invested', Money.inr(invested)),
                  ('Current value', Money.inr(current)),
                  ('Gain / loss', Money.inr(gain)),
                  ('XIRR', '${xirr.toStringAsFixed(1)}%'),
                ],
                note:
                    'Gold purity is applied as 22K = 91.6%, 18K = 75%, 24K = 99.9%.',
              ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AmountText(
              current,
              style: TextStyle(
                color: scheme.onPrimaryContainer,
                fontSize: 34,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              _HeroStat(
                label: t.totalInvested,
                value: Money.inr(invested),
              ),
              _HeroStat(
                label: t.gainLoss,
                value:
                    '${positive ? '+' : ''}${Money.inr(gain)}',
                color: positive ? palette.success : palette.danger,
              ),
              _HeroStat(
                label: t.xirr,
                value: '${xirr.toStringAsFixed(1)}%',
                color: xirr >= 0 ? palette.success : palette.danger,
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.tonalIcon(
            onPressed: () => AssetEditorSheet.show(context),
            icon: const Icon(Icons.add, size: 18),
            label: Text(t.addAsset),
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _HeroStat({required this.label, required this.value, this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: scheme.surface.withAlpha(110),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onPrimaryContainer.withAlpha(170),
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color ?? scheme.onPrimaryContainer,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

/// Allocation donut with a legend.
class _AllocationCard extends StatelessWidget {
  final NetWorthBreakdown breakdown;
  const _AllocationCard({required this.breakdown});

  static const _colors = [
    Color(0xFFE0A100),
    Color(0xFF2E9E6B),
    Color(0xFF5B63F3),
    Color(0xFF1B9AAA),
    Color(0xFFE4572E),
    Color(0xFF8E6BBF),
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totals = <AssetGroup, int>{};
    for (final a in breakdown.assets) {
      totals.update(a.group, (v) => v + a.valueMinor,
          ifAbsent: () => a.valueMinor);
    }
    final entries = totals.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (s, e) => s + e.value);
    if (total <= 0) return const SizedBox.shrink();

    // Build semantics label: top 5 groups with percentages
    final top5 = entries.take(5).toList();
    final topLabels = <String>[];
    for (final e in top5) {
      final pct = (e.value / total * 100).round();
      topLabels.add('${_groupLabel(e.key)} ₹${Money.inr(e.value)} $pct%');
    }
    final topStr = topLabels.isNotEmpty ? topLabels.join(', ') : 'No data';
    final semanticsLabel = 'Allocation breakdown: $topStr';

    return Semantics(
      label: semanticsLabel,
      child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Allocation',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 110,
                height: 110,
                child: CustomPaint(
                  painter: _DonutPainter(
                    values: [for (final e in entries) e.value],
                    colors: _colors,
                    background: scheme.surfaceContainerHighest,
                  ),
                  child: Center(
                    child: Text(
                      '${entries.length}\ngroups',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    for (var i = 0; i < entries.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: _colors[i % _colors.length],
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _groupLabel(entries[i].key),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                            Text(
                              '${(entries[i].value / total * 100).toStringAsFixed(0)}%',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 11,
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
        ],
      ),
    ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<int> values;
  final List<Color> colors;
  final Color background;
  _DonutPainter({
    required this.values,
    required this.colors,
    required this.background,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (s, v) => s + v);
    final rect = Offset.zero & size;
    final stroke = size.width * 0.18;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(
      rect.deflate(stroke / 2),
      0,
      math.pi * 2,
      false,
      paint..color = background,
    );
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(
        rect.deflate(stroke / 2),
        start,
        sweep,
        false,
        paint..color = colors[i % colors.length],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter old) =>
      old.values != values || old.colors != colors;
}

/// Best and worst performers.
class _TopMovers extends ConsumerWidget {
  final List<Asset> assets;
  final GoldPortfolioSummary summary;
  const _TopMovers({required this.assets, required this.summary});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final rows = <(String, String, int, int, double)>[];
    if (summary.totalInvestedMinor > 0) {
      rows.add((
        '🥇',
        'Gold & Silver',
        summary.totalInvestedMinor,
        summary.totalCurrentValueMinor,
        summary.totalPnlPct,
      ));
    }
    for (final a in assets) {
      if (a.investedMinor <= 0) continue;
      final gain = a.currentValueMinor - a.investedMinor;
      rows.add((
        a.type.emoji,
        a.name,
        a.investedMinor,
        a.currentValueMinor,
        gain / a.investedMinor * 100,
      ));
    }
    rows.sort((a, b) => b.$5.compareTo(a.$5));
    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top movers',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          for (final r in rows.take(3))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  EmojiIcon(r.$1, size: 18, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      r.$2,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${r.$5 >= 0 ? '+' : ''}${r.$5.toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: r.$5 >= 0 ? palette.success : palette.danger,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 74,
                    child: Text(
                      '${r.$4 - r.$3 >= 0 ? '+' : ''}${Money.inr(r.$4 - r.$3)}',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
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

/// Portfolio summary card with current value, P&L, etc. Only shown when
/// there are gold holdings.
class _PortfolioSummaryCard extends ConsumerWidget {
  final GoldPortfolioSummary summary;
  final int rate;

  const _PortfolioSummaryCard({required this.summary, required this.rate});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isPositive = summary.totalPnlMinor >= 0;
    final t = AppStrings.of(context);
    // The app has no live bullion feed, so every rate is user-entered. Show
    // that plainly plus when it was last updated.
    final rateUpdatedAt = ref.read(goldRateServiceProvider).savedAt;
    final hasHoldings = summary.holdings.any((h) => !h.isSold);
    final rateAge = rateUpdatedAt != null
        ? DateTime.now().difference(rateUpdatedAt).inHours
        : null;
    final isStale = rateAge != null && rateAge > kGoldRateStaleAfterHours;

    if (!hasHoldings) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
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
          // Rate indicator with age/staleness
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: scheme.surface.withAlpha(120),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bolt_outlined,
                      size: 13,
                      color: scheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '24K ${Money.inr(rate)}/g · manual',
                      style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  if (rateAge != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isStale
                            ? scheme.errorContainer
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        isStale
                            ? '${t.rateStaleHours(rateAge)}'
                            : '${t.rateFreshHours(rateAge)}',
                        style: TextStyle(
                          color: isStale
                              ? scheme.onErrorContainer
                              : scheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    rateUpdatedAt == null
                        ? t.rateNeverSet
                        : 'updated ${AppDate.fmtDateShort(rateUpdatedAt)}',
                    style: TextStyle(
                      color: scheme.onPrimaryContainer.withAlpha(180),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Total current value
          Text(
            t.portfolioValue,
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          AmountText(
            summary.totalCurrentValueMinor,
            style: TextStyle(
              color: scheme.onPrimaryContainer,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
            ),
          ),
          const SizedBox(height: 12),

          // Stats row
          Row(
            children: [
              Expanded(
                child: _StatChip(
                  label: t.totalInvested,
                  value: summary.totalInvestedMinor,
                  scheme: scheme,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatChip(
                  label: t.gainLoss,
                  value: summary.totalPnlMinor,
                  scheme: scheme,
                  isPositive: isPositive,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatChip(
                  label: t.returnLabel,
                  value: 0,
                  valueText:
                      summary.totalInvestedMinor > 0
                          ? '${summary.totalPnlPct.toStringAsFixed(1)}%'
                          : '—',
                  scheme: scheme,
                  isPositive: isPositive,
                  showAmount: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Purity breakdown
          if (summary.gramsByPurity.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: summary.gramsByPurity.entries.map((e) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface.withAlpha(120),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${e.key.name.toUpperCase().replaceFirst('K', '')}K'
                    ' - ${e.value.toStringAsFixed(1)} g',
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 12),
          // Set rate CTA
          FilledButton.tonalIcon(
            onPressed: () => _editGoldRate(context, ref),
            icon: const Icon(Icons.edit_outlined, size: 17),
            label: Text(t.setTodaysRate),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(36),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final int value;
  final ColorScheme scheme;
  final bool isPositive;
  final bool showAmount;

  /// Text rendered instead of an amount when [showAmount] is false
  /// (e.g. the percentage for the Return tile).
  final String? valueText;

  const _StatChip({
    required this.label,
    required this.value,
    required this.scheme,
    this.isPositive = true,
    this.showAmount = true,
    this.valueText,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surface.withAlpha(120),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: scheme.onPrimaryContainer.withAlpha(180),
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          if (showAmount)
            AmountText(
              value,
              style: TextStyle(
                color: isPositive ? palette.success : palette.danger,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            )
          else
            Text(
              valueText ?? label,
              style: TextStyle(
                color: isPositive ? palette.success : palette.danger,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}

/// Individual holding card
class _HoldingCard extends ConsumerWidget {
  final GoldHolding holding;

  const _HoldingCard({required this.holding});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final rate = ref.watch(goldRateProvider);
    final valuation = GoldValuation(
      holding: holding,
      currentRatePerGramMinor: rate,
      asOf: DateTime.now(),
    );
    final isPositive = valuation.pnlMinor >= 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => GoldEditorSheet.show(context, holding: holding),
        onLongPress: () => _showActions(context, ref, holding),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: _purityColor(
                        holding.purity,
                        scheme,
                        palette,
                      ).withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _purityIcon(holding.purity),
                      size: 19,
                      color: _purityColor(holding.purity, scheme, palette),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              holding.purityLabel,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: _purityColor(
                                  holding.purity,
                                  scheme,
                                  palette,
                                ).withAlpha(40),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                '${holding.grams}g',
                                style: TextStyle(
                                  color: _purityColor(
                                    holding.purity,
                                    scheme,
                                    palette,
                                  ),
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          holding.vendor != null
                              ? '${holding.vendor} · ${AppDate.fmtDateShort(AppDate.parseKey(holding.dateKey))}'
                              : AppDate.fmtDateShort(
                                  AppDate.parseKey(holding.dateKey),
                                ),
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  PopupMenuButton<String>(
                    icon: Icon(
                      Icons.more_vert,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                    onSelected: (value) =>
                        _handleAction(context, ref, holding, value),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Edit'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'sell',
                        child: Row(
                          children: [
                            Icon(Icons.sell_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Mark as sold'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline,
                              size: 18,
                              color: palette.danger,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Delete',
                              style: TextStyle(color: palette.danger),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Value row
              Row(
                children: [
                  Text(
                    'Current value ',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  AmountText(
                    valuation.currentValueMinor,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Invested ',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  AmountText(
                    holding.investedMinor,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // P&L bar
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isPositive ? palette.success : palette.danger,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'P&L ${isPositive ? '+' : ''}${(valuation.pnlPct).toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: isPositive ? palette.success : palette.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  AmountText(
                    valuation.pnlMinor,
                    style: TextStyle(
                      color: isPositive ? palette.success : palette.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),

              // Notes
              if (holding.notes != null && holding.notes!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  holding.notes!,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Color _purityColor(
    GoldPurity purity,
    ColorScheme scheme,
    AppPalette palette,
  ) {
    // Monochrome gold shades: deeper for lower purity, brightest for 24K.
    switch (purity) {
      case GoldPurity.k18:
        return Color.lerp(palette.gold, scheme.onSurface, 0.45)!;
      case GoldPurity.k22:
        return Color.lerp(palette.gold, scheme.onSurface, 0.2)!;
      case GoldPurity.k24:
        return palette.gold;
    }
  }

  IconData _purityIcon(GoldPurity purity) {
    switch (purity) {
      case GoldPurity.k18:
        return Icons.savings_outlined;
      case GoldPurity.k22:
        return Icons.workspace_premium_outlined;
      case GoldPurity.k24:
        return Icons.diamond_outlined;
    }
  }

  void _showActions(BuildContext context, WidgetRef ref, GoldHolding holding) {
    final palette = AppPalette.of(context);
    showModalBottomSheet(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit holding'),
              onTap: () {
                Navigator.pop(context);
                GoldEditorSheet.show(context, holding: holding);
              },
            ),
            ListTile(
              leading: const Icon(Icons.sell_outlined),
              title: const Text('Mark as sold'),
              onTap: () {
                Navigator.pop(context);
                _showSellDialog(context, ref, holding);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: palette.danger),
              title: Text('Delete', style: TextStyle(color: palette.danger)),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(context, ref, holding);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _handleAction(
    BuildContext context,
    WidgetRef ref,
    GoldHolding holding,
    String action,
  ) {
    switch (action) {
      case 'edit':
        GoldEditorSheet.show(context, holding: holding);
        break;
      case 'sell':
        _showSellDialog(context, ref, holding);
        break;
      case 'delete':
        _confirmDelete(context, ref, holding);
        break;
    }
  }

  Future<void> _showSellDialog(
    BuildContext context,
    WidgetRef ref,
    GoldHolding holding,
  ) async {
    final controller = TextEditingController();
    final rate = ref.read(goldRateProvider);
    controller.text = (rate / 100).toStringAsFixed(0);

    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('Mark as sold'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${holding.purityLabel} ${holding.grams}g'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Sale price per gram (₹)',
                prefixText: '₹ ',
              ),
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final price = double.tryParse(controller.text) ?? 0;
      final priceMinor = (price * 100).round();
      final dateKey = AppDate.dateKey(DateTime.now());

      await ref
          .read(goldControllerProvider)
          .markSold(
            id: holding.id,
            soldDateKey: dateKey,
            soldPricePerGramMinor: priceMinor,
          );
      if (context.mounted) {
        showSnack(ScaffoldMessenger.of(context), snack('Marked as sold'));
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    GoldHolding holding,
  ) async {
    final palette = AppPalette.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('Delete holding?'),
        content: Text('Delete ${holding.purityLabel} ${holding.grams}g?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: palette.danger),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await ref.read(goldControllerProvider).deleteHolding(holding.id);
      if (context.mounted) {
        showSnack(ScaffoldMessenger.of(context), snack('Holding deleted'));
      }
    }
  }
}

/// Sold holdings collapsible section
class _SoldHoldingsSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final soldAsync = ref.watch(soldGoldHoldingsStreamProvider);

    return soldAsync.when(
      data: (sold) {
        if (sold.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            SectionHeader(
              'Sold Holdings',
              trailing: Text(
                '${sold.length} item${sold.length == 1 ? '' : 's'}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
            ),
            for (final holding in sold) _SoldHoldingCard(holding: holding),
          ],
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, _) => const SizedBox.shrink(),
    );
  }
}

class _SoldHoldingCard extends ConsumerWidget {
  final GoldHolding holding;

  const _SoldHoldingCard({required this.holding});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final soldPrice = holding.soldPricePerGramMinor ?? 0;
    final soldValue = (soldPrice * holding.gramsMilli + 500) ~/ 1000;
    final realizedPnl = soldValue - holding.investedMinor;
    final isPositive = realizedPnl >= 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow.withAlpha(80),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withAlpha(80)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(
                _purityIcon(holding.purity),
                size: 17,
                color: _purityColor(holding.purity, scheme, palette),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${holding.purityLabel} ${holding.grams}g',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    'Sold ${holding.soldDateKey != null ? AppDate.fmtDateShort(AppDate.parseKey(holding.soldDateKey!)) : ''}',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'Sold for',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
                AmountText(
                  soldValue,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${isPositive ? '+' : ''}${(realizedPnl / holding.investedMinor * 100).toStringAsFixed(1)}%',
                  style: TextStyle(
                    color: isPositive ? palette.success : palette.danger,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                AmountText(
                  realizedPnl,
                  style: TextStyle(
                    color: isPositive ? palette.success : palette.danger,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _purityIcon(GoldPurity purity) {
    switch (purity) {
      case GoldPurity.k18:
        return Icons.savings_outlined;
      case GoldPurity.k22:
        return Icons.workspace_premium_outlined;
      case GoldPurity.k24:
        return Icons.diamond_outlined;
    }
  }

  Color _purityColor(
    GoldPurity purity,
    ColorScheme scheme,
    AppPalette palette,
  ) {
    switch (purity) {
      case GoldPurity.k18:
        return Color.lerp(palette.gold, scheme.onSurface, 0.45)!;
      case GoldPurity.k22:
        return Color.lerp(palette.gold, scheme.onSurface, 0.2)!;
      case GoldPurity.k24:
        return palette.gold;
    }
  }
}
