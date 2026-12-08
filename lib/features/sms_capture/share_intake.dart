import 'dart:async';

import 'package:flutter/services.dart';

/// Receives text shared into the app from another Android app
/// (`ACTION_SEND` with `text/plain`).
///
/// This never touches the SMS inbox: the user deliberately shares one message
/// from their messaging app, so no restricted permission is involved. It works
/// identically in the Play and sideload flavors.
class ShareIntake {
  static const MethodChannel _channel =
      MethodChannel('com.dhandiary.app/share');

  static final StreamController<String> _incoming =
      StreamController<String>.broadcast();

  static bool _initialised = false;

  /// Text shared while the app was already running.
  static Stream<String> get incoming => _incoming.stream;

  /// Registers the native callback exactly once. Safe to call on every start.
  static void init() {
    if (_initialised) return;
    _initialised = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText') {
        final text = call.arguments;
        if (text is String && text.trim().isNotEmpty) {
          _incoming.add(text);
        }
      }
      return null;
    });
  }

  /// Text that launched the app via the share sheet, if any. Consumed once.
  static Future<String?> consumeInitial() async {
    if (!_initialised) init();
    try {
      final text = await _channel.invokeMethod<String>('getSharedText');
      final trimmed = text?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
