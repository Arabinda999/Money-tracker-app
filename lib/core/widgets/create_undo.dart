import 'package:flutter/material.dart';

import 'snack.dart';

/// Shared confirmation for creating an entity (loan, credit card, ...) from
/// an editor sheet.
///
/// Every create flow announces success with the same 8-second Undo window.
/// Tapping Undo runs [undo] (which removes exactly what was just created),
/// then calls [onUndone] so the caller can refresh its providers. Failures
/// are reported in a follow-up snackbar instead of failing silently.
void showCreatedWithUndo({
  required ScaffoldMessengerState messenger,
  required String createdMessage,
  required String undoneMessage,
  required Future<bool> Function() undo,
  required VoidCallback onUndone,
}) {
  messenger.removeCurrentSnackBar();
  messenger.showSnackBar(
    snack(
      createdMessage,
      duration: const Duration(seconds: 8),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          try {
            final removed = await undo();
            if (removed) {
              onUndone();
              showSnack(messenger, snack(undoneMessage));
            }
          } catch (e) {
            showSnack(messenger, snack('Could not undo: $e'));
          }
        },
      ),
    ),
  );
}
