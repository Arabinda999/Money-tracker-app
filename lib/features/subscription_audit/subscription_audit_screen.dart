import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/repositories/recurring_detection_service.dart';
import '../../domain/models/enums.dart';
import '../../domain/services/subscription_auditor.dart';
import 'subscription_audit_providers.dart';

class SubscriptionAuditScreen extends ConsumerWidget {
  const SubscriptionAuditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final palette = AppPalette.of(context);
    final auditAsync = ref.watch(subscriptionAuditProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.subscriptionAuditTitle),
        actions: [
          IconButton(
            tooltip: t.refresh,
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(subscriptionAuditProvider),
          ),
        ],
      ),
      body: auditAsync.when(
        data: (audit) => audit.subscriptions.isEmpty
            ? _buildEmptyState(context, ref)
            : _buildContent(context, audit, ref),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: palette.danger),
                const SizedBox(height: 12),
                Text(
                  t.subscriptionAuditError,
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  e.toString(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => ref.invalidate(subscriptionAuditProvider),
                  child: Text(t.retry),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, SubscriptionAudit audit, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    if (audit.subscriptions.isEmpty) {
      return _buildEmptyState(context, ref);
    }

    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(subscriptionAuditProvider),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Summary card
          _SummaryCard(
            totalMonthly: audit.totalMonthlyMinor,
            count: audit.count,
            hasAlerts: audit.hasAlerts,
            alertCount: audit.alerts.length,
          ),

          const SizedBox(height: 16),

          // Price hike alerts section
          if (audit.hasAlerts) ...[
            _AlertsHeader(alertCount: audit.alerts.length),
            const SizedBox(height: 8),
            ...audit.alerts.map((alert) => _AlertCard(alert: alert)),
            const SizedBox(height: 16),
          ],

          // Subscriptions list
          _SubscriptionsHeader(count: audit.subscriptions.length),
          const SizedBox(height: 8),
          ...audit.subscriptions.map((sub) => _SubscriptionCard(pattern: sub)),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.subscriptions_outlined,
              size: 64,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              t.subscriptionAuditEmptyTitle,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              t.subscriptionAuditEmptySubtitle,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.refresh),
              label: Text(t.subscriptionAuditScanNow),
              onPressed: () => ref.invalidate(subscriptionAuditProvider),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final int totalMonthly;
  final int count;
  final bool hasAlerts;
  final int alertCount;

  const _SummaryCard({
    required this.totalMonthly,
    required this.count,
    required this.hasAlerts,
    required this.alertCount,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.subscriptions_outlined,
                    size: 24,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.subscriptionAuditSummaryTitle,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.subscriptionAuditSummarySubtitle(count),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(height: 1, color: scheme.outlineVariant),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _SummaryMetric(
                    label: t.subscriptionAuditMonthlyTotal,
                    value: Money.inr(totalMonthly),
                    icon: Icons.currency_rupee,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryMetric(
                    label: t.subscriptionAuditActiveCount,
                    value: count.toString(),
                    icon: Icons.check_circle_outline,
                  ),
                ),
              ],
            ),
            if (hasAlerts) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: palette.warning.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: palette.warning, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        t.subscriptionAuditAlertsFound(alertCount),
                        style: TextStyle(
                          color: palette.warning,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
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

class _SummaryMetric extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _SummaryMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _AlertsHeader extends StatelessWidget {
  final int alertCount;

  const _AlertsHeader({required this.alertCount});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Icon(Icons.trending_up, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        Text(
          t.subscriptionAuditPriceHikes(alertCount),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

class _AlertCard extends StatelessWidget {
  final PriceHikeAlert alert;

  const _AlertCard({required this.alert});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    final isCritical = alert.severity == 'critical';
    final alertColor = isCritical ? palette.danger : palette.warning;
    final severityIcon = isCritical ? Icons.error : Icons.warning_amber_rounded;
    final severityLabel = isCritical ? t.subscriptionAuditCritical : t.subscriptionAuditWarning;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: alertColor.withValues(alpha: 0.3)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: alertColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(severityIcon, size: 12, color: alertColor),
                        const SizedBox(width: 4),
                        Text(
                          severityLabel,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: alertColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${(alert.percentIncrease * 100).round()}% increase',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: alertColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                alert.pattern.merchant,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                alert.description,
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                t.subscriptionAuditDetectedOn(DateFormat('MMM d, yyyy').format(alert.periodDate)),
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubscriptionsHeader extends StatelessWidget {
  final int count;

  const _SubscriptionsHeader({required this.count});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Icon(Icons.list_alt, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        Text(
          t.subscriptionAuditAllSubscriptions(count),
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  final RecurringPattern pattern;

  const _SubscriptionCard({required this.pattern});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    pattern.merchant.isNotEmpty
                        ? pattern.merchant[0].toUpperCase()
                        : '?',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pattern.merchant,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pattern.description,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      Money.inr(pattern.amountMinor),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      _frequencyLabel(pattern.frequency, pattern.interval),
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (pattern.predictedDates.isNotEmpty) ...[
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 8),
              Text(
                t.subscriptionAuditNextCharge,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: pattern.predictedDates.take(3).map((date) {
                  final isPast = date.isBefore(DateTime.now());
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isPast
                          ? scheme.surfaceContainerHighest
                          : scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      DateFormat('MMM d, yyyy').format(date),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isPast
                            ? scheme.onSurfaceVariant
                            : scheme.onPrimaryContainer,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _frequencyLabel(Frequency freq, int interval) {
    return switch (freq) {
      Frequency.daily => interval == 1 ? 'Daily' : 'Every $interval days',
      Frequency.weekly => interval == 1 ? 'Weekly' : 'Every $interval weeks',
      Frequency.monthly => interval == 1 ? 'Monthly' : 'Every $interval months',
      Frequency.yearly => interval == 1 ? 'Yearly' : 'Every $interval years',
    };
  }
}