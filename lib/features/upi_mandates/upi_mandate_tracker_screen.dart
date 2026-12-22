import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../../domain/models/upi_mandate.dart';
import '../settings/theme_controller.dart';
import 'upi_mandate_editor_sheet.dart';
import 'upi_mandate_providers.dart';
import 'upi_mandate_ui.dart';

/// UPI autopay / mandate tracker (roadmap B6).
///
/// Lists tracked mandates (active sorted by next debit, then paused), shows
/// explicit-marker suggestions from imported statements for review, and lets
/// the user add, edit, pause, resume or delete a mandate. Amounts honor the
/// privacy toggle in both visible text and TalkBack labels.
class UpiMandateTrackerScreen extends ConsumerWidget {
  const UpiMandateTrackerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final mandatesAsync = ref.watch(upiMandatesProvider);
    final suggestionsAsync = ref.watch(mandateSuggestionsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(t.upiMandatesTitle)),
      body: mandatesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t.upiMandatesLoadFailed, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => ref.invalidate(upiMandatesProvider),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(t.retry),
                ),
              ],
            ),
          ),
        ),
        data: (rows) {
          final overview = UpiMandateOverview.from(
            scheduleMandates(rows, DateTime.now()),
          );
          final suggestions =
              suggestionsAsync.asData?.value ?? const <UpiMandateSuggestion>[];
          final loadingSuggestions =
              suggestionsAsync.isLoading && !suggestionsAsync.hasValue;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Text(
                t.upiMandatesIntro,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    UpiMandateEditorSheet.show(context);
                  },
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: Text(t.upiMandatesAdd),
                ),
              ),
              const SizedBox(height: 14),
              if (overview.isEmpty &&
                  suggestions.isEmpty &&
                  !loadingSuggestions)
                EmptyState(
                  icon: Icons.autorenew_rounded,
                  title: t.upiMandatesEmptyTitle,
                  message: t.upiMandatesEmptyMessage,
                )
              else ...[
                if (!overview.isEmpty)
                  _SummaryCard(overview: overview, privacy: privacy),
                if (suggestions.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SectionHeader(
                    t.upiMandatesSuggestionsTitle(suggestions.length),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t.upiMandatesSuggestionsHint,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final suggestion in suggestions)
                    _SuggestionCard(suggestion: suggestion),
                ],
                if (overview.active.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SectionHeader(t.upiMandatesActiveSection),
                  const SizedBox(height: 2),
                  for (final mandate in overview.active)
                    _MandateCard(schedule: mandate, privacy: privacy),
                ],
                if (overview.paused.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SectionHeader(t.upiMandatesPausedSection),
                  const SizedBox(height: 2),
                  for (final mandate in overview.paused)
                    _MandateCard(schedule: mandate, privacy: privacy),
                ],
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final UpiMandateOverview overview;
  final bool privacy;

  const _SummaryCard({required this.overview, required this.privacy});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final monthly = privacy
        ? '₹••••'
        : Money.inr(overview.monthlyEquivalentMinor);
    final next = overview.nextDebit;
    final nextText = next == null
        ? t.upiMandatesNoneScheduled
        : '${next.merchant} · ${AppDate.fmtDate(next.nextDebit)}';
    final semantic = [
      '${t.upiMandatesSummaryActive}: ${overview.activeCount}',
      '${t.upiMandatesSummaryMonthly}: $monthly',
      '${t.upiMandatesSummaryNext}: $nextText',
    ].join(', ');

    return Semantics(
      container: true,
      label: semantic,
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SummaryTile(
              label: t.upiMandatesSummaryActive,
              value: '${overview.activeCount}',
            ),
            const SizedBox(height: 10),
            _SummaryTile(label: t.upiMandatesSummaryMonthly, value: monthly),
            const SizedBox(height: 10),
            _SummaryTile(label: t.upiMandatesSummaryNext, value: nextText),
          ],
        ),
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryTile({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
        ),
      ],
    );
  }
}

class _SuggestionCard extends ConsumerWidget {
  final UpiMandateSuggestion suggestion;

  const _SuggestionCard({required this.suggestion});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final amount = mandateAmountText(suggestion.amountMinor, privacy: privacy);
    final dateText = AppDate.fmtDate(
      AppDate.parseKey(suggestion.lastSeenDateKey),
    );
    final details = [?amount, t.upiFromStatement, dateText].join(' · ');
    final semantic = [
      suggestion.merchant,
      ?amount,
      t.upiFromStatement,
      dateText,
    ].join(', ');

    void track() {
      HapticFeedback.selectionClick();
      UpiMandateEditorSheet.show(
        context,
        initialMerchant: suggestion.merchant,
        initialAmountMinor: suggestion.amountMinor,
        isFromStatement: true,
      );
    }

    Future<void> dismiss() async {
      HapticFeedback.selectionClick();
      final messenger = ScaffoldMessenger.of(context);
      await ref
          .read(dismissedMandateSuggestionsProvider.notifier)
          .dismiss(suggestion.merchant);
      if (!context.mounted) return;
      showSnack(messenger, snack(t.upiSuggestionDismissed));
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: semantic,
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  suggestion.merchant,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  details,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              _LabeledAction(
                label: '${t.upiTrack} ${suggestion.merchant}',
                onPressed: track,
                child: FilledButton.tonal(
                  onPressed: track,
                  child: Text(t.upiTrack),
                ),
              ),
              _LabeledAction(
                label: '${t.dismiss} ${suggestion.merchant}',
                onPressed: dismiss,
                child: TextButton(onPressed: dismiss, child: Text(t.dismiss)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MandateCard extends ConsumerWidget {
  final UpiMandateSchedule schedule;
  final bool privacy;

  const _MandateCard({required this.schedule, required this.privacy});

  Future<void> _toggleActive(BuildContext context, WidgetRef ref) async {
    final t = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(upiMandateRepoProvider)
          .setActive(schedule.id, !schedule.isActive);
    } catch (_) {
      if (!context.mounted) return;
      showSnack(messenger, snack(t.upiMandatesSaveFailed));
      return;
    }
    if (!context.mounted) return;
    showSnack(
      messenger,
      snack(
        schedule.isActive
            ? t.upiMandatesPausedToast
            : t.upiMandatesResumedToast,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final amount = mandateAmountText(schedule.amountMinor, privacy: privacy);
    final rawNote = schedule.note?.trim();
    final note = (rawNote == null || rawNote.isEmpty) ? null : rawNote;
    final frequency = schedule.frequency.label(t);
    final nextLine = schedule.isActive
        ? t.upiMandatesNextOn(AppDate.fmtDate(schedule.nextDebit))
        : t.upiMandatesPausedLabel;
    final badge = schedule.isFromStatement ? t.upiFromStatement : null;
    final semantic = [
      schedule.merchant,
      ?amount,
      frequency,
      nextLine,
      ?badge,
      ?note,
    ].join(', ');
    final accent = schedule.isActive ? scheme.primary : scheme.onSurfaceVariant;
    final pauseLabel = schedule.isActive
        ? t.upiMandatesPause
        : t.upiMandatesResume;

    void edit() {
      HapticFeedback.selectionClick();
      UpiMandateEditorSheet.show(context, editing: schedule);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.13),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.autorenew_rounded, size: 18, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  container: true,
                  label: semantic,
                  excludeSemantics: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        schedule.merchant,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [?amount, frequency].join(' · ').trim(),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: schedule.isActive
                              ? scheme.onSurface
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        nextLine,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: schedule.isActive
                              ? scheme.onSurfaceVariant
                              : scheme.onSurfaceVariant,
                          height: 1.3,
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                      if (note != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          note,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Wrap(
            spacing: 4,
            runSpacing: 0,
            children: [
              _LabeledAction(
                label: '${t.upiMandatesEdit} ${schedule.merchant}',
                onPressed: edit,
                child: TextButton.icon(
                  onPressed: edit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(t.upiMandatesEdit),
                ),
              ),
              _LabeledAction(
                label: '$pauseLabel ${schedule.merchant}',
                onPressed: () => _toggleActive(context, ref),
                child: OutlinedButton.icon(
                  onPressed: () => _toggleActive(context, ref),
                  icon: Icon(
                    schedule.isActive
                        ? Icons.pause_circle_outline
                        : Icons.play_circle_outline,
                    size: 18,
                  ),
                  label: Text(pauseLabel),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Exposes one clean TalkBack button label (including the merchant name) while
/// keeping the visible Material button unchanged.
class _LabeledAction extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;
  final Widget child;

  const _LabeledAction({
    required this.label,
    required this.onPressed,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: child,
    );
  }
}
