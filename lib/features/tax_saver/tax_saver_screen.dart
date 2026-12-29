import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/repositories/tax_saver_service.dart';
import '../settings/theme_controller.dart';
import '../tax_pack/tax_pack_models.dart';
import '../tax_pack/tax_pack_providers.dart';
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
    final t = AppStrings.of(context);
    final async = ref.watch(taxSaverSummaryProvider);
    final fy = ref.watch(selectedTaxFyProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.text('taxSaverTitle')),
        actions: [
          if (async.value != null)
            _TaxPackExportButton(summary: async.value!),
          PopupMenuButton<int>(
            tooltip: t.text('taxFyTooltip'),
            initialValue: fy,
            onSelected: (year) =>
                ref.read(selectedTaxFyProvider.notifier).select(year),
            itemBuilder: (context) => [
              for (final year in ref.watch(taxFyOptionsProvider))
                PopupMenuItem<int>(
                  value: year,
                  child: Text(
                    t.format('taxFyLabel', {'fy': TaxSaverService.fyLabel(year)}),
                  ),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Icon(Icons.calendar_month_outlined, size: 18),
                  const SizedBox(width: 6),
                  Text(
                    t.format('taxFyLabel', {'fy': TaxSaverService.fyLabel(fy)}),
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
            child: Text(t.format('taxLoadError', {'error': '$e'})),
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
              SectionHeader(t.text('taxYourDeductions')),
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

/// Exports the current FY rollup as a shareable PDF or CSV tax pack.
class _TaxPackExportButton extends ConsumerStatefulWidget {
  final TaxSaverSummary summary;
  const _TaxPackExportButton({required this.summary});

  @override
  ConsumerState<_TaxPackExportButton> createState() =>
      _TaxPackExportButtonState();
}

class _TaxPackExportButtonState extends ConsumerState<_TaxPackExportButton> {
  bool _busy = false;

  Future<void> _pickFormat() async {
    if (_busy) return;
    final t = AppStrings.of(context);
    final format = await showModalBottomSheet<TaxPackFormat>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${t.taxPackExport} · FY ${widget.summary.fyLabel}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
              title: const Text('Share PDF'),
              subtitle: const Text('Formatted summary for your CA'),
              onTap: () => Navigator.of(ctx).pop(TaxPackFormat.pdf),
            ),
            ListTile(
              leading: const Icon(Icons.table_chart_outlined),
              title: const Text('Share CSV'),
              subtitle: const Text('Spreadsheet of every item, for your CA'),
              onTap: () => Navigator.of(ctx).pop(TaxPackFormat.csv),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (format == null || !mounted) return;
    await _export(format);
  }

  Future<void> _export(TaxPackFormat format) async {
    if (_busy) return;
    setState(() => _busy = true);
    final t = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await ref
          .read(taxPackExportServiceProvider)
          .export(widget.summary, format: format);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(result.path, mimeType: result.mimeType)],
          subject: 'Dhan Diary — ${result.title}',
          text: '${result.title} · ${result.rangeLabel}\n'
              '${result.entryCount} '
              '${result.entryCount == 1 ? 'entry' : 'entries'} · '
              'informational only, confirm with your CA',
        ),
      );
      if (!mounted) return;
      showSnack(
        messenger,
        snack(
          '${result.title} · ${result.entryCount} '
          '${result.entryCount == 1 ? 'entry' : 'entries'} · '
          '${result.fileName}',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showSnack(
        messenger,
        snack(
          '${t.text('taxPackError')}: $e',
          duration: const Duration(seconds: 6),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return IconButton(
      tooltip: t.text('taxPackExport'),
      onPressed: _busy ? null : _pickFormat,
      icon: _busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            )
          : const Icon(Icons.picture_as_pdf_outlined),
    );
  }
}

class _SummaryCard extends ConsumerWidget {
  final TaxSaverSummary summary;
  const _SummaryCard({required this.summary});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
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
              t.text('taxTotalDeduction'),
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
            Text(
              t.format('taxSummaryOfTotal', {
                'limit': privacy ? '₹••••' : Money.inr(summary.totalLimitMinor),
              }),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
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
                  ? t.format('taxHeadroomUsed', {
                      'percent': '${(ratio * 100).clamp(0, 100).round()}',
                    })
                  : t.text('taxAddEntriesHint'),
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

String _sectionTitle(AppStrings t, TaxSection section) => switch (section) {
      TaxSection.sec80c => t.text('taxSection80cTitle'),
      TaxSection.sec80d => t.text('taxSection80dTitle'),
      TaxSection.sec24b => t.text('taxSection24bTitle'),
    };

class _SectionCard extends ConsumerWidget {
  final TaxSectionResult result;
  const _SectionCard({required this.result});

  Color _accent(ColorScheme scheme) {
    if (result.isOverLimit) return AppColors.danger;
    if (result.utilization >= 0.8) return AppColors.warning;
    if (result.utilization > 0) return scheme.primary;
    return scheme.onSurfaceVariant;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final privacy = ref.watch(themeControllerProvider).privacyMode;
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
                    _sectionTitle(t, result.section),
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
                Flexible(
                  child: Text(
                    t.format('taxOfLimit', {
                      'limit': privacy
                          ? '₹••••'
                          : Money.inr(result.limitMinor),
                    }),
                    style: TextStyle(
                        color: scheme.onSurfaceVariant, fontSize: 12.5),
                  ),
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
                t.format('taxOverCap', {'section': result.section.label}),
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.danger,
                ),
              )
            else
              Row(
                children: [
                  Text(
                    t.text('taxRemainingHeadroom'),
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
                          c.label == 'Other'
                              ? t.text('taxContributionOther')
                              : c.label,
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
    final t = AppStrings.of(context);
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
                  Text(
                    t.text('taxEmptyTitle'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.text('taxEmptyBody'),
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
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            t.text('taxDisclaimer'),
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
