import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../data/repositories/tax_saver_service.dart';
import 'tax_saver_providers.dart';

/// India-first tax-saver dashboard: rolls up existing transactions into the
/// 80C / 80D / 24(b) baskets and shows them against the statutory limits.
///
/// Everything is computed on-device from transactions already in the database —
/// no new tables, no network, no export.
class TaxSaverScreen extends ConsumerWidget {
  const TaxSaverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(taxSaverSummaryProvider);
    final fy = ref.watch(selectedTaxFyProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tax saver'),
        actions: [
          PopupMenuButton<int>(
            tooltip: 'Financial year',
            initialValue: fy,
            onSelected: (year) =>
                ref.read(selectedTaxFyProvider.notifier).select(year),
            itemBuilder: (context) => [
              for (final year in ref.watch(taxFyOptionsProvider))
                PopupMenuItem<int>(
                  value: year,
                  child: Text('FY ${TaxSaverService.fyLabel(year)}'),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month_outlined, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    'FY ${TaxSaverService.fyLabel(fy)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not compute tax estimates: $e'),
          ),
        ),
        data: (summary) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(taxSaverSummaryProvider);
            await ref.read(taxSaverSummaryProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              if (!summary.hasAnyContribution) const _EmptyHint(),
              _SummaryCard(summary: summary),
              const SizedBox(height: 18),
              const SectionHeader('Your deductions'),
              for (final section in summary.sections) ...[
                _SectionCard(result: section),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 8),
              const _Disclaimer(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final TaxSaverSummary summary;
  const _SummaryCard({required this.summary});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ratio = summary.totalLimitMinor == 0
        ? 0.0
        : summary.totalClaimedMinor / summary.totalLimitMinor;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Total deduction',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            AmountText(
              summary.totalClaimedMinor,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Text(
                  'of ',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                ),
                AmountText(
                  summary.totalLimitMinor,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                ),
                const SizedBox(width: 8),
                Text(
                  'across 80C, 80D & 24(b)',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: ratio.clamp(0.0, 1.0),
                minHeight: 10,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(
                  ratio >= 1 ? AppColors.success : scheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              summary.hasAnyContribution
                  ? '${(ratio * 100).clamp(0, 100).round()}% of your total head-room used'
                  : 'Add tax-saving entries to see them counted here',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final TaxSectionResult result;
  const _SectionCard({required this.result});

  Color _accent(ColorScheme scheme) {
    if (result.isOverLimit) return AppColors.danger;
    if (result.utilization >= 0.8) return AppColors.warning;
    if (result.utilization > 0) return scheme.primary;
    return scheme.onSurfaceVariant;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = _accent(scheme);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    result.section.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    result.section.title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${(result.utilization * 100).round()}%',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                AmountText(
                  result.claimedMinor,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'of ',
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
                ),
                AmountText(
                  result.limitMinor,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: result.utilization.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(accent),
              ),
            ),
            const SizedBox(height: 10),
            if (result.isOverLimit)
              Text(
                'Over the ${result.section.label} cap — the extra does not add to your deduction',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.danger,
                ),
              )
            else
              Row(
                children: [
                  Text(
                    'Remaining head-room: ',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  AmountText(
                    result.remainingMinor,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            if (result.contributions.isNotEmpty) ...[
              const SizedBox(height: 12),
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 8),
              for (final c in result.contributions.take(6))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          c.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                      Text(
                        '${c.count}×',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 10),
                      AmountText(
                        c.amountMinor,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.lightbulb_outline, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No tax-relevant entries yet',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Add investments or premiums with categories like PPF, '
                    'LIC, ELSS, or Health insurance and they will appear here.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Disclaimer extends StatelessWidget {
  const _Disclaimer();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Estimates are derived from your transactions and the standard '
            '80C / 80D / 24(b) limits. Verify figures with your CA before filing.',
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
