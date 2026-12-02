import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/repositories/recurring_detection_service.dart';
import '../../domain/models/enums.dart';
import '../settings/theme_controller.dart';
import 'recurring_detection_providers.dart';

class RecurringDetectionScreen extends ConsumerWidget {
  const RecurringDetectionScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final palette = AppPalette.of(context);
    final patternsAsync = ref.watch(recurringPatternsProvider);
    final controller = ref.watch(recurringDetectionControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(t.recurringDetectionTitle),
        actions: [
          IconButton(
            tooltip: t.refresh,
            icon: const Icon(Icons.refresh),
            onPressed: () => controller.refresh(),
          ),
        ],
      ),
      body: patternsAsync.when(
        data: (patterns) {
          if (patterns.isEmpty) {
            return _EmptyState(onScan: () => controller.refresh());
          }
          return RefreshIndicator(
            onRefresh: () => controller.refresh(),
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: patterns.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final pattern = patterns[index];
                return _PatternCard(
                  pattern: pattern,
                  onCreateReminder: () =>
                      _createReminder(context, ref, controller, pattern),
                  onDismiss: () => controller.dismissPattern(pattern),
                );
              },
            ),
          );
        },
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
                  t.recurringDetectionError,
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
                  onPressed: () => controller.refresh(),
                  child: Text(t.retry),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _createReminder(
    BuildContext context,
    WidgetRef ref,
    RecurringDetectionController controller,
    RecurringPattern pattern,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await controller.createReminderFromPattern(pattern);
      if (context.mounted) {
        showSnack(messenger, snack('Reminder created — opens in Reminders'));
        // Optionally navigate to reminders screen
        // Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RemindersScreen()));
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(messenger, snack('Failed to create reminder: $e'));
      }
    }
  }
}

class _PatternCard extends ConsumerWidget {
  final RecurringPattern pattern;
  final VoidCallback onCreateReminder;
  final VoidCallback onDismiss;

  const _PatternCard({
    required this.pattern,
    required this.onCreateReminder,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final privacy = ref.read(
      themeControllerProvider.select((v) => v.privacyMode),
    );

    // Confidence color
    Color confidenceColor;
    if (pattern.confidence >= 0.8) {
      confidenceColor = palette.success;
    } else if (pattern.confidence >= 0.6) {
      confidenceColor = palette.warning;
    } else {
      confidenceColor = palette.danger;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header row
            Row(
              children: [
                // Category icon / Merchant initial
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
                // Confidence badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: confidenceColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: confidenceColor.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    '${(pattern.confidence * 100).round()}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: confidenceColor,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Details row
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                _DetailChip(
                  icon: Icons.currency_rupee,
                  label: privacy ? '••••' : Money.inr(pattern.amountMinor),
                ),
                _DetailChip(
                  icon: _frequencyIcon(pattern.frequency),
                  label: _frequencyLabel(pattern.frequency, pattern.interval),
                ),
                _DetailChip(
                  icon: Icons.calendar_today,
                  label:
                      '${pattern.occurrenceCount}x since ${_formatDate(pattern.firstDate)}',
                ),
              ],
            ),

            const SizedBox(height: 12),

            // Predicted dates
            if (pattern.predictedDates.isNotEmpty) ...[
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 8),
              Text(
                t.recurringDetectionNextOccurrences,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: pattern.predictedDates.take(4).map((date) {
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
                      _formatDate(date),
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

            const SizedBox(height: 12),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.add_alert_outlined, size: 18),
                    label: Text(t.recurringDetectionCreateReminder),
                    onPressed: onCreateReminder,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: t.dismiss,
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: onDismiss,
                  style: IconButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerHighest,
                    foregroundColor: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  IconData _frequencyIcon(Frequency freq) {
    return switch (freq) {
      Frequency.daily => Icons.calendar_view_day,
      Frequency.weekly => Icons.calendar_view_week,
      Frequency.monthly => Icons.calendar_view_month,
      Frequency.yearly => Icons.calendar_today,
    };
  }

  String _frequencyLabel(Frequency freq, int interval) {
    return switch (freq) {
      Frequency.daily => interval == 1 ? 'Daily' : 'Every $interval days',
      Frequency.weekly => interval == 1 ? 'Weekly' : 'Every $interval weeks',
      Frequency.monthly => interval == 1 ? 'Monthly' : 'Every $interval months',
      Frequency.yearly => interval == 1 ? 'Yearly' : 'Every $interval years',
    };
  }

  String _formatDate(DateTime date) {
    return DateFormat('MMM d, yyyy').format(date);
  }
}

class _DetailChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _DetailChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onScan;

  const _EmptyState({required this.onScan});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off,
              size: 64,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            Text(
              t.recurringDetectionEmptyTitle,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              t.recurringDetectionEmptySubtitle,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              icon: const Icon(Icons.refresh),
              label: Text(t.recurringDetectionScanNow),
              onPressed: onScan,
            ),
          ],
        ),
      ),
    );
  }
}
