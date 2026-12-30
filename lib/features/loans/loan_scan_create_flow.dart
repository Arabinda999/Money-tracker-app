import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/snack.dart';
import '../doc_import/doc_scan_sheet.dart';
import '../doc_import/doc_use_cases.dart';
import 'loan_editor_sheet.dart';
import 'loans_providers.dart';

/// Completes the scan-to-create loan flow:
///
/// * "Edit in form" opens the prefilled loan editor and still requires Save.
/// * "Confirm & Save" creates the loan (plus schedule and optional scanned
///   attachment) in one transaction, then shows an 8-second Undo snackbar that
///   removes everything it just created.
///
/// Validation and duplicate failures are shown as plain snackbars and write
/// nothing.
Future<void> handleLoanScanOutcome(
  BuildContext context,
  DocumentImportOutcome outcome,
) async {
  final draft = outcome.loan;
  if (draft == null || !context.mounted) return;

  if (outcome.editInForm) {
    await LoanEditorSheet.show(
      context,
      draft: draft,
      pendingAttachment: outcome.attachment,
    );
    return;
  }

  final messenger = ScaffoldMessenger.of(context);
  // The Undo action outlives this screen, so never hold a disposed WidgetRef.
  final container = ProviderScope.containerOf(context, listen: false);
  final useCase = container.read(createLoanFromScanUseCaseProvider);
  try {
    final loanId = await useCase.execute(draft, attachment: outcome.attachment);
    HapticFeedback.mediumImpact();
    _invalidateLoanViews(container, loanId);
    messenger.removeCurrentSnackBar();
    messenger.showSnackBar(
      snack(
        'Loan added',
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            try {
              final removed = await useCase.undo(loanId);
              if (removed) {
                _invalidateLoanViews(container, loanId);
                showSnack(messenger, snack('Loan removed'));
              }
            } catch (e) {
              showSnack(messenger, snack('Could not undo: $e'));
            }
          },
        ),
      ),
    );
  } on LoanScanException catch (e) {
    showSnack(messenger, snack(e.message));
  } catch (e) {
    showSnack(messenger, snack('Could not add loan: $e'));
  }
}

void _invalidateLoanViews(ProviderContainer container, int loanId) {
  container.invalidate(loansViewProvider);
  container.invalidate(loanDetailProvider(loanId));
}
