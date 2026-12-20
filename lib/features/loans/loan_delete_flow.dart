import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/widgets/snack.dart';
import '../home/home_providers.dart';
import '../net_worth/net_worth_providers.dart';
import '../reports/reports_providers.dart';
import 'loan_delete_service.dart';
import 'loans_providers.dart';

/// Shared delete entry point for every surface (card trash button, swipe,
/// detail overflow menu, long-press). Never fails silently:
///
/// 1. Previews exactly what will be removed in a confirmation dialog.
/// 2. Lets the user keep (default) or delete linked EMI expenses.
/// 3. Deletes in one transaction, cancels alarms and deletes attachment files.
/// 4. Shows an 8-second Undo snackbar; purges the tombstone when it closes.
/// 5. Surfaces any failure with a specific message + "Copy diagnostics".
Future<void> confirmAndDeleteLoan(
  BuildContext context,
  WidgetRef ref, {
  required int loanId,
  String? loanName,
  VoidCallback? onDeleted,
  bool skipConfirmation = false,
}) async {
  final s = AppStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  // Captured up front: the Undo action outlives the card/detail widget that
  // opened this flow, so a disposed WidgetRef/context must not be reused.
  final container = ProviderScope.containerOf(context, listen: false);
  final service = ref.read(loanDeleteServiceProvider);

  Future<void> showFailure(String heading, Object error, StackTrace st) async {
    final diagnostics = 'Dhan Diary - loan delete diagnostics\n'
        'time: ${DateTime.now().toIso8601String()}\n'
        'loanId: $loanId\n'
        'action: $heading\n'
        'error: $error\n'
        'stack:\n$st';
    showSnack(
      messenger,
      SnackBar(
        duration: const Duration(seconds: 8),
        persist: false,
        content: Text('$heading: $error'),
        action: SnackBarAction(
          label: s.text('loanDeleteCopyDiagnostics'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: diagnostics));
            showSnack(
              messenger,
              snack(s.text('loanDeleteErrorCopied')),
            );
          },
        ),
      ),
    );
  }

  LoanDeletePreview? preview;
  try {
    preview = await service.preview(loanId);
  } catch (e, st) {
    await showFailure(s.text('loanDeleteFailed'), e, st);
    return;
  }
  if (preview == null) {
    showSnack(messenger, snack(s.text('loanAlreadyDeleted')));
    return;
  }

  var keepEmi = true;
  if (!skipConfirmation) {
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final p = preview!;
            final name = p.loan.name;
            String fill(String key, Map<String, String> values) {
              var out = s.text(key);
              values.forEach((k, v) => out = out.replaceAll('{$k}', v));
              return out;
            }

            Widget bullet(String text) => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('•  '),
                      Expanded(child: Text(text)),
                    ],
                  ),
                );

            return AlertDialog(
              title: Text(fill('loanDeleteTitle', {'name': name})),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.text('loanDeleteIntro'),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    bullet(p.incomplete
                        ? s.text('loanDeleteItemScheduleIncomplete')
                        : s.text('loanDeleteItemSchedule')),
                    if (p.chargeRecordCount > 0)
                      bullet(fill('loanDeleteItemCharges',
                          {'count': '${p.chargeRecordCount}'})),
                    if (p.attachmentCount > 0)
                      bullet(fill('loanDeleteItemAttachments',
                          {'count': '${p.attachmentCount}'})),
                    if (p.reminderCount > 0)
                      bullet(fill('loanDeleteItemReminders',
                          {'count': '${p.reminderCount}'})),
                    const SizedBox(height: 8),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        keepEmi
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: keepEmi
                            ? Theme.of(dialogContext).colorScheme.primary
                            : null,
                      ),
                      onTap: () => setDialogState(() => keepEmi = true),
                      title: Text(s.text('loanDeleteKeepEmi'),
                          style: const TextStyle(fontSize: 14)),
                      subtitle: Text(s.text('loanDeleteKeepEmiHint'),
                          style: const TextStyle(fontSize: 12)),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        !keepEmi
                            ? Icons.radio_button_checked
                            : Icons.radio_button_off,
                        color: !keepEmi
                            ? Theme.of(dialogContext).colorScheme.primary
                            : null,
                      ),
                      onTap: () => setDialogState(() => keepEmi = false),
                      title: Text(s.text('loanDeleteRemoveEmi'),
                          style: const TextStyle(fontSize: 14)),
                      subtitle: Text(
                        fill('loanDeleteRemoveEmiHint',
                            {'count': '${p.transactionCount}'}),
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: Text(s.text('cancel')),
                ),
                FilledButton(
                  key: const Key('loan-delete-confirm'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(dialogContext).colorScheme.error,
                    foregroundColor:
                        Theme.of(dialogContext).colorScheme.onError,
                  ),
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: Text(s.text('loanDeleteConfirm')),
                ),
              ],
            );
          },
        );
      },
    );
    if (confirmed != true) return;
  }

  if (!context.mounted) return;
  try {
    final payload = await service.delete(
      loanId,
      deleteLinkedTransactions: !keepEmi,
    );
    if (payload == null) {
      showSnack(messenger, snack(s.text('loanAlreadyDeleted')));
      return;
    }
    _invalidateLoanDependents(container, loanId);
    onDeleted?.call();
    HapticFeedback.mediumImpact();

    final name = payload.loan.name;
    final undoMessage = s
        .text('loanDeleted')
        .replaceAll('{name}', name);
    final restoredMessage = s
        .text('loanRestored')
        .replaceAll('{name}', name);
    messenger.removeCurrentSnackBar();
    final controller = messenger.showSnackBar(
      snack(
        undoMessage,
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: s.text('undo'),
          onPressed: () async {
            try {
              await service.undo(payload);
              _invalidateLoanDependents(container, payload.loan.id);
              showSnack(messenger, snack(restoredMessage));
            } catch (e, st) {
              await showFailure(s.text('loanRestoreFailed'), e, st);
            }
          },
        ),
      ),
    );
    // When the undo window closes without tapping Undo, purge the tombstone.
    // If Undo ran, `restoreLoan` already cleared the tombstone and purge is a
    // harmless no-op (but we skip it on the explicit action reason).
    controller.closed.then((reason) {
      if (reason == SnackBarClosedReason.action) return;
      service.purge(payload.loan.id).catchError((_) => false);
    });
  } catch (e, st) {
    // A failed delete must leave the loan untouched and tell the user why.
    await showFailure(s.text('loanDeleteFailed'), e, st);
  }
}

void _invalidateLoanDependents(ProviderContainer container, int loanId) {
  container.invalidate(loansViewProvider);
  container.invalidate(loanDetailProvider(loanId));
  container.invalidate(homeSummaryProvider);
  container.invalidate(recentTxProvider);
  container.invalidate(netWorthBreakdownProvider);
  container.invalidate(reportsViewProvider);
  container.invalidate(monthReportProvider);
  container.invalidate(yearReportProvider);
  container.invalidate(goalsWithSavedProvider);
}
