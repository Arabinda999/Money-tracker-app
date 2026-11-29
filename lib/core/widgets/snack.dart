import 'package:flutter/material.dart';

/// Snackbars for quick, rapid-fire feedback.
///
/// Since Flutter 3.4x, a [SnackBar] **with an action persists until tapped**
/// (`SnackBar.persist` defaults to `action != null`). That jams the
/// messenger queue: the next confirmation never shows until the user taps
/// Undo. For quick entry — where saves happen seconds apart — every message
/// must auto-dismiss after its duration, and a new message must replace a
/// visible one immediately.
///
/// Use [snack] to build and [showSnack] to present.
SnackBar snack(
  String message, {
  SnackBarAction? action,
  Duration duration = const Duration(seconds: 4),
}) {
  return SnackBar(
    content: Text(message),
    action: action,
    duration: duration,
    persist: false, // auto-dismiss even with an action (Undo stays tappable)
  );
}

/// Replaces whatever is on screen instead of queueing behind it.
void showSnack(ScaffoldMessengerState messenger, SnackBar snackBar) {
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(snackBar);
}
