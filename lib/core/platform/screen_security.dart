import 'package:flutter/services.dart';

/// Native FLAG_SECURE bridge. Prevents screenshots and hides app content from
/// the Android recents thumbnail when enabled.
class ScreenSecurityService {
  static const _channel = MethodChannel('com.dhandiary.app/screen_security');

  Future<void> setSecure(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setSecure', enabled);
    } on MissingPluginException {
      // Desktop/tests: nothing to protect.
    } on PlatformException {
      // Never let a cosmetic setting break the app.
    }
  }
}
