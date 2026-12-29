import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import 'voice_entry_providers.dart';
import 'voice_entry_service.dart';
import '../quick_entry/quick_entry_sheet.dart';

/// Shows the voice entry bottom sheet.
Future<void> showVoiceEntrySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const VoiceEntrySheet(),
  );
}

class VoiceEntrySheet extends ConsumerStatefulWidget {
  const VoiceEntrySheet({super.key});

  @override
  ConsumerState<VoiceEntrySheet> createState() => _VoiceEntrySheetState();
}

class _VoiceEntrySheetState extends ConsumerState<VoiceEntrySheet>
    with TickerProviderStateMixin {
  late final AnimationController _pulseController;
  static const _pulseAnimationDuration = Duration(milliseconds: 1200);
  late final Animation<double> _pulseAnimation;
  bool _reduceMotion = false;
  bool _pulseListening = false;
  late final VoiceEntryController _voiceController;

  @override
  void initState() {
    super.initState();
    _voiceController = ref.read(voiceEntryControllerProvider.notifier);
    _pulseController = AnimationController(
      duration: _pulseAnimationDuration,
      vsync: this,
    );

    _pulseAnimation = Tween<double>(begin: 0.85, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Initialize speech recognition, then begin listening once ready.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final available = await ref.read(speechAvailableProvider.future);
      if (!mounted || !available) return;
      ref.read(voiceEntryControllerProvider.notifier).start();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The listening pulse is the only looping animation in the app. Only run
    // it while the mic is actually listening, and freeze it when the OS asks
    // for reduced motion.
    final reduce = MediaQuery.of(context).disableAnimations;
    if (reduce != _reduceMotion) {
      _reduceMotion = reduce;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _syncPulse(_pulseListening);
      });
    }
  }

  void _syncPulse(bool listening) {
    _pulseListening = listening;
    if (listening && !_reduceMotion) {
      if (!_pulseController.isAnimating) {
        _pulseController.repeat(reverse: true);
      }
      return;
    }
    if (_pulseController.isAnimating) _pulseController.stop();
    _pulseController.value = 0.5;
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _voiceController.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(voiceEntryControllerProvider);
    final available = ref.watch(speechAvailableProvider).value ?? false;

    // Sync the pulse animation with the listening state.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncPulse(state.isListening);
    });

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Header(
              isListening: state.isListening,
              onClose: () => Navigator.of(context).pop(),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    _MicVisualizer(
                      isListening: state.isListening,
                      pulseAnimation: _pulseAnimation,
                    ),
                    const SizedBox(height: 16),
                    _RecognizedText(
                      text: state.recognizedText,
                      isFinal: state.isFinal,
                      isListening: state.isListening,
                    ),
                    const SizedBox(height: 16),
                    if (state.parsed != null) ...[
                      _ParsedPreview(parsed: state.parsed!),
                      const SizedBox(height: 16),
                    ],
                    _Hints(
                      isListening: state.isListening,
                      available: available,
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            _BottomActions(
              isListening: state.isListening,
              canSave: state.parsed != null,
              recognizedText: state.recognizedText,
              parsed: state.parsed,
              onTapMic: () {
                if (state.isListening) {
                  ref.read(voiceEntryControllerProvider.notifier).stop();
                } else {
                  ref.read(voiceEntryControllerProvider.notifier).start();
                }
              },
              onSave: () {
                final parsed = state.parsed;
                if (parsed != null) _saveTransaction(context, parsed);
              },
              onEdit: () {
                final parsed = state.parsed;
                if (parsed != null) _openQuickEntry(context, parsed);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveTransaction(
    BuildContext context,
    VoiceParsedTransaction parsed,
  ) async {
    final repo = ref.read(transactionRepoProvider);
    final now = DateTime.now();
    final d = DateTime(now.year, now.month, now.day, now.hour, now.minute);
    final s = AppStrings.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    // Fetch categories and accounts using one-shot providers (async-safe).
    final categories = await ref.read(categoriesOnceProvider.future);
    final accounts = await ref.read(accountsOnceProvider.future);
    if (accounts.isEmpty) {
      showSnack(messenger, snack(s.voiceNoAccount));
      return;
    }

    // Try to find category by name
    int? categoryId;
    if (parsed.category != null) {
      final match = categories.where((c) =>
          c.name.toLowerCase() == parsed.category!.toLowerCase() &&
          ((parsed.kind == TxKind.income) ? c.kind == CategoryKind.income : c.kind == CategoryKind.expense)
      ).firstOrNull;
      categoryId = match?.id;
    }

    // Try to find account by name
    int? accountId;
    if (parsed.account != null) {
      final match = accounts.where((a) =>
          a.name.toLowerCase() == parsed.account!.toLowerCase()
      ).firstOrNull;
      accountId = match?.id;
    }

    // Fallback to defaults for account
    accountId ??= accounts.first.id;

    if (parsed.kind == TxKind.transfer) {
      // For transfer: parsed.account is the DESTINATION ("to Savings").
      // We need: accountId = FROM (source), toAccountId = TO (destination).
      if (accounts.length < 2) {
        showSnack(messenger, snack(s.voiceSecondAccount));
        return;
      }
      final toId = accountId; // destination account
      final fromId = accounts.where((a) => a.id != toId).first.id; // source
      await repo.insert(
        TransactionsCompanion.insert(
          kind: TxKind.transfer,
          amountMinor: parsed.amountMinor,
          categoryId: const Value.absent(),
          accountId: fromId,        // money leaves FROM here
          toAccountId: Value(toId), // money arrives TO here
          dateKey: AppDate.dateKey(d),
          occurredAt: d.millisecondsSinceEpoch,
          note: Value(parsed.note),
          currency: 'INR',
          source: const Value(DataSource.voice),
          createdAt: now.millisecondsSinceEpoch,
          updatedAt: now.millisecondsSinceEpoch,
        ),
      );
    } else {
      if (categoryId == null) {
        // Need a category for expense/income — use the first matching kind.
        final fallback = categories.where((c) =>
            (parsed.kind == TxKind.income) ? c.kind == CategoryKind.income : c.kind == CategoryKind.expense
        ).firstOrNull;
        if (fallback != null) categoryId = fallback.id;
      }

      if (categoryId == null) {
        showSnack(messenger, snack(s.voicePickCategory));
        return;
      }

      await repo.insert(
        TransactionsCompanion.insert(
          kind: parsed.kind,
          amountMinor: parsed.amountMinor,
          categoryId: Value(categoryId),
          accountId: accountId,
          toAccountId: const Value.absent(),
          dateKey: AppDate.dateKey(d),
          occurredAt: d.millisecondsSinceEpoch,
          note: Value(parsed.note),
          currency: 'INR',
          source: const Value(DataSource.voice),
          createdAt: now.millisecondsSinceEpoch,
          updatedAt: now.millisecondsSinceEpoch,
        ),
      );
    }

    nav.pop();
    final amt = Money.inr(parsed.amountMinor);
    final isEnglish = AppStrings.currentLanguageCode == 'en';
    final kindWord = isEnglish
        ? parsed.kind.name
        : switch (parsed.kind) {
            TxKind.expense => s.voiceKindExpense,
            TxKind.income => s.voiceKindIncome,
            TxKind.transfer => s.voiceKindTransfer,
          };
    showSnack(
      messenger,
      snack(s.format('voiceSaved', {'kind': kindWord, 'amount': amt})),
    );
  }

  Future<void> _openQuickEntry(
    BuildContext context,
    VoiceParsedTransaction parsed,
  ) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final navigatorContext = navigator.context;

    // Convert to QuickEntryPrefill
    final prefill = QuickEntryPrefill(
      amountMinor: parsed.amountMinor,
      kind: parsed.kind,
      note: parsed.note,
      source: DataSource.voice,
    );

    // Close the voice sheet, then open Quick Entry from the still-mounted
    // navigator context so the prefill lands in the editable form.
    navigator.pop();
    await QuickEntrySheet.show(navigatorContext, prefill: prefill);
  }
}

// ============================= Header =============================

class _Header extends StatelessWidget {
  final bool isListening;
  final VoidCallback onClose;

  const _Header({required this.isListening, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              s.voiceTitle,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          if (isListening)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.mic_rounded, size: 14, color: AppColors.danger),
                  const SizedBox(width: 4),
                  Text(
                    s.voiceListening,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ),
            ),
          IconButton(
            tooltip: s.close,
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

// ============================= Mic Visualizer =============================

class _MicVisualizer extends StatelessWidget {
  final bool isListening;
  final Animation<double> pulseAnimation;

  const _MicVisualizer({
    required this.isListening,
    required this.pulseAnimation,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: pulseAnimation,
      builder: (context, child) {
        return Center(
          child: Transform.scale(
            scale: isListening ? pulseAnimation.value : 1.0,
            child: Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isListening
                    ? AppColors.danger.withValues(alpha: 0.2)
                    : scheme.primaryContainer,
                border: Border.all(
                  color: isListening
                      ? AppColors.danger
                      : scheme.primary.withValues(alpha: 0.5),
                  width: 3,
                ),
                boxShadow: isListening
                    ? [
                        BoxShadow(
                          color: AppColors.danger.withValues(alpha: 0.3),
                          blurRadius: 20,
                          spreadRadius: 5,
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                size: 48,
                color: isListening ? AppColors.danger : scheme.onPrimaryContainer,
              ),
            ),
          ),
        );
      },
    );
  }
}

// ============================= Recognized Text =============================

class _RecognizedText extends StatelessWidget {
  final String text;
  final bool isFinal;
  final bool isListening;

  const _RecognizedText({
    required this.text,
    required this.isFinal,
    required this.isListening,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    if (text.isEmpty && isListening) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          s.voiceSpeakNow,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            color: scheme.onSurfaceVariant,
          ),
        ),
      );
    }

    if (text.isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isFinal
            ? scheme.primaryContainer.withValues(alpha: 0.3)
            : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isFinal
              ? scheme.primary.withValues(alpha: 0.5)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isFinal ? Icons.check_circle_rounded : Icons.mic_rounded,
                size: 16,
                color: isFinal ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                isFinal ? s.voiceFinalResult : s.voiceListening,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isFinal ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            text,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================= Parsed Preview =============================

class _ParsedPreview extends StatelessWidget {
  final VoiceParsedTransaction parsed;

  const _ParsedPreview({required this.parsed});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final kindColor = switch (parsed.kind) {
      TxKind.expense => AppColors.danger,
      TxKind.income => AppColors.success,
      TxKind.transfer => scheme.primary,
    };
    final kindLabel = switch (parsed.kind) {
      TxKind.expense => s.voiceKindExpense,
      TxKind.income => s.voiceKindIncome,
      TxKind.transfer => s.voiceKindTransfer,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: kindColor.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kindColor.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: kindColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  kindLabel,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                Money.inr(parsed.amountMinor),
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: kindColor,
                ),
              ),
            ],
          ),
          if (parsed.category != null) ...[
            const SizedBox(height: 8),
            _PreviewRow(
              icon: Icons.category_rounded,
              label: s.voiceCategoryLabel,
              value: parsed.category!,
            ),
          ],
          if (parsed.account != null) ...[
            const SizedBox(height: 6),
            _PreviewRow(
              icon: parsed.kind == TxKind.transfer
                  ? Icons.account_balance_rounded
                  : Icons.account_circle_rounded,
              label: parsed.kind == TxKind.transfer
                  ? s.voiceToAccountLabel
                  : s.account,
              value: parsed.account!,
            ),
          ],
          if (parsed.note != null && parsed.note!.isNotEmpty) ...[
            const SizedBox(height: 6),
            _PreviewRow(
              icon: Icons.notes_rounded,
              label: s.voiceNoteLabel,
              value: parsed.note!,
              maxLines: 2,
            ),
          ],
        ],
      ),
    );
  }
}

class _PreviewRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final int maxLines;

  const _PreviewRow({
    required this.icon,
    required this.label,
    required this.value,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: scheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

// ============================= Hints =============================

class _Hints extends StatelessWidget {
  final bool isListening;
  final bool available;

  const _Hints({required this.isListening, required this.available});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    if (!available) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.warning.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.warning.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, size: 18, color: AppColors.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                s.voiceSpeechUnavailable,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isListening ? s.voiceTrySaying : s.voiceTapMicSay,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _HintChip('"Spent 250 on groceries via UPI"'),
            _HintChip('"Received 5000 salary"'),
            _HintChip('"Paid 1200 rent via HDFC"'),
            _HintChip('"Transfer 2000 to savings"'),
          ],
        ),
      ],
    );
  }
}

class _HintChip extends StatelessWidget {
  final String text;

  const _HintChip(this.text);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// ============================= Bottom Actions =============================

class _BottomActions extends StatelessWidget {
  final bool isListening;
  final bool canSave;
  final String recognizedText;
  final VoiceParsedTransaction? parsed;
  final VoidCallback onTapMic;
  final VoidCallback onSave;
  final VoidCallback onEdit;

  const _BottomActions({
    required this.isListening,
    required this.canSave,
    required this.recognizedText,
    required this.parsed,
    required this.onTapMic,
    required this.onSave,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Column(
        children: [
          // Mic button
          GestureDetector(
            onTap: onTapMic,
            child: AnimatedContainer(
              duration: AppMotion.maybe(context, AppMotion.standard),
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isListening ? AppColors.danger : scheme.primaryContainer,
                boxShadow: isListening
                    ? [
                        BoxShadow(
                          color: AppColors.danger.withValues(alpha: 0.4),
                          blurRadius: 16,
                          spreadRadius: 2,
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                size: 28,
                color: isListening ? Colors.white : scheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isListening ? s.voiceTapToStop : s.voiceTapToSpeak,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          // Action buttons
          if (canSave) ...[
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: Text(s.voiceEdit),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onSave,
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(
                      s.format('voiceSaveAmount', {
                        'amount': parsed != null
                            ? Money.inr(parsed!.amountMinor)
                            : '',
                      }),
                    ),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (recognizedText.isNotEmpty) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_rounded, size: 18),
                label: Text(s.voiceOpenQuickEntry),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
