import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../net_worth/net_worth_providers.dart';
import 'asset_editor_sheet.dart';

/// One asset: value, gain, dates, notes and the two switches that matter
/// (include in net worth, maturity reminder).
class AssetDetailScreen extends ConsumerWidget {
  final int assetId;
  const AssetDetailScreen({super.key, required this.assetId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assets = ref.watch(assetsStreamProvider).asData?.value ?? const [];
    final asset = assets.where((a) => a.id == assetId).firstOrNull;
    if (asset == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Asset')),
        body: const Center(child: Text('This asset was removed.')),
      );
    }
    return _Body(asset: asset);
  }
}

class _Body extends ConsumerWidget {
  final Asset asset;
  const _Body({required this.asset});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final gain = asset.currentValueMinor - asset.investedMinor;
    final gainPct =
        asset.investedMinor == 0 ? 0.0 : gain / asset.investedMinor * 100;
    final positive = gain >= 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(asset.name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => AssetEditorSheet.show(context, editing: asset),
          ),
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'delete') {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: Text('Delete ${asset.name}?'),
                    content: const Text(
                      'This removes the asset and its history. This cannot be '
                      'undone.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Delete'),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await ref.read(assetRepoProvider).deleteById(asset.id);
                  if (context.mounted) Navigator.of(context).pop();
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'delete', child: Text('Delete asset')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Container(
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
                    EmojiIcon(asset.type.emoji, size: 26, color: scheme.onPrimaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        asset.type.label,
                        style: TextStyle(
                          color: scheme.onPrimaryContainer.withAlpha(210),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AmountText(
                  asset.currentValueMinor,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      positive
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 16,
                      color: positive ? palette.success : palette.danger,
                    ),
                    const SizedBox(width: 4),
                    AmountText(
                      gain,
                      withSign: true,
                      style: TextStyle(
                        color: positive ? palette.success : palette.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '  ${positive ? '+' : ''}${gainPct.toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: scheme.onPrimaryContainer.withAlpha(190),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _InfoRow(label: 'Invested', minor: asset.investedMinor),
          _InfoRow(label: 'Current value', minor: asset.currentValueMinor),
          if (asset.monthlyInstallmentMinor > 0)
            _InfoRow(
              label: 'Monthly instalment',
              minor: asset.monthlyInstallmentMinor,
            ),
          if (asset.annualRatePct > 0)
            _TextRow(
              label: 'Return',
              value: '${asset.annualRatePct.toStringAsFixed(2)}% p.a.',
            ),
          _TextRow(
            label: 'Started',
            value: AppDate.fmtDate(DateTime.tryParse(asset.startDateKey) ??
                DateTime.now()),
          ),
          if (asset.maturityDateKey != null)
            _TextRow(
              label: 'Matures',
              value: AppDate.fmtDate(
                DateTime.tryParse(asset.maturityDateKey!) ?? DateTime.now(),
              ),
            ),
          if (asset.units != null)
            _TextRow(label: 'Units', value: '${asset.units}'),
          if (asset.notes?.isNotEmpty == true)
            _TextRow(label: 'Notes', value: asset.notes!),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.account_balance_wallet_outlined),
            title: const Text('Include in net worth'),
            value: asset.includeInNetWorth,
            onChanged: (v) =>
                ref.read(assetRepoProvider).setIncludeInNetWorth(asset.id, v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.notifications_outlined),
            title: const Text('Maturity / renewal reminder'),
            value: asset.reminderEnabled,
            onChanged: (v) async {
              await ref.read(assetRepoProvider).update(
                    asset.copyWith(reminderEnabled: v),
                  );
            },
          ),
          const SizedBox(height: 16),
          SectionHeader('How is this calculated?'),
          Text(
            asset.type.label == 'Fixed Deposit'
                ? 'Maturity uses P × (1 + r/4)^(4t) with quarterly compounding, '
                    'rounded to the nearest rupee. Current value is what you '
                    'enter (or the calculator suggestion).'
                : 'Current value is what you entered. Gain = current value − '
                    'invested. Update it whenever the value changes.',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final int minor;
  const _InfoRow({required this.label, required this.minor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5))),
          AmountText(
            minor,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _TextRow extends StatelessWidget {
  final String label;
  final String value;
  const _TextRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 13.5))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
