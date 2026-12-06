/// Assets (Wealth Hub) screen - combines Gold Tracker + Net Worth.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/gold_holding.dart';
import '../../features/gold/gold_editor_sheet.dart';
import '../../features/gold/gold_providers.dart';
import '../../features/gold/gold_rate_service.dart';
import '../../features/net_worth/net_worth_screen.dart';

/// Main Assets (Wealth Hub) screen
class AssetsScreen extends ConsumerWidget {
  const AssetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Assets'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Gold'),
              Tab(text: 'Net Worth'),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Set gold rate',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _editGoldRate(context, ref),
            ),
          ],
        ),
        body: const TabBarView(
          children: [
            _GoldTab(),
            _NetWorthTab(),
          ],
        ),
        floatingActionButton: _GoldTabFAB(),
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

/// Gold tab content
class _GoldTab extends ConsumerWidget {
  const _GoldTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final holdingsAsync = ref.watch(activeGoldHoldingsStreamProvider);
    final summary = ref.watch(goldPortfolioSummaryProvider);
    final rate = ref.watch(goldRateProvider);

    return RefreshIndicator(
      onRefresh: () async => ref.read(goldRateServiceProvider).reload(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          // Portfolio summary header
          _PortfolioSummaryCard(summary: summary, rate: rate),
          const SizedBox(height: 16),

          // Holdings list
          SectionHeader(
            'Holdings',
            trailing: TextButton.icon(
              onPressed: () => GoldEditorSheet.show(context),
              icon: const Icon(Icons.add, size: 17),
              label: const Text(
                'Add',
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
                  'Could not load holdings: $e',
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
                    title: 'No gold holdings yet',
                    message:
                        'Track your gold jewellery, coins, and bars. Value is computed from the 24K rate you set — the app works fully offline.',
                    action: FilledButton.icon(
                      onPressed: () => GoldEditorSheet.show(context),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add holding'),
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final holding in holdings) _HoldingCard(holding: holding),
                ],
              );
            },
          ),

          // Sold holdings section (collapsible)
          _SoldHoldingsSection(),
        ],
      ),
    );
  }
}

/// Net Worth tab content
class _NetWorthTab extends ConsumerWidget {
  const _NetWorthTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NetWorthScreen(embedded: true);
  }
}

/// FAB for Gold tab only
class _GoldTabFAB extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabController = DefaultTabController.of(context);
    if (tabController.index != 0) return const SizedBox.shrink();

    return FloatingActionButton(
      onPressed: () => GoldEditorSheet.show(context),
      tooltip: 'Add gold holding',
      child: const Icon(Icons.add, size: 30),
    );
  }
}

/// Portfolio summary card with current value, P&L, etc.
class _PortfolioSummaryCard extends ConsumerWidget {
  final GoldPortfolioSummary summary;
  final int rate;

  const _PortfolioSummaryCard({required this.summary, required this.rate});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isPositive = summary.totalPnlMinor >= 0;
    // The app has no live bullion feed, so every rate is user-entered. Show
    // that plainly plus when it was last updated.
    final rateUpdatedAt = ref.read(goldRateServiceProvider).savedAt;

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
          // Rate indicator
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
              Text(
                rateUpdatedAt == null
                    ? 'not updated'
                    : 'updated ${AppDate.fmtDateShort(rateUpdatedAt)}',
                style: TextStyle(
                  color: scheme.onPrimaryContainer.withAlpha(180),
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Total current value
          Text(
            'Portfolio Value',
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
                  label: 'Invested',
                  value: summary.totalInvestedMinor,
                  scheme: scheme,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatChip(
                  label: 'P&L',
                  value: summary.totalPnlMinor,
                  scheme: scheme,
                  isPositive: isPositive,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StatChip(
                  label: 'Return',
                  value: 0,
                  valueText: '${summary.totalPnlPct.toStringAsFixed(1)}%',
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