import 'package:flutter/services.dart';

/// Public privacy policy. Kept here so the app, docs and store listing cannot
/// drift apart.
const privacyPolicyUrl =
    'https://arabinda999.github.io/Money-tracker-app/privacy-policy.html';

/// Latest GitHub release page (used by the sideload "Check for updates" link).
/// Opens in the browser; the app never downloads or installs APKs itself.
const latestReleaseUrl =
    'https://github.com/Arabinda999/Money-tracker-app/releases/latest';

/// Opens an http(s) URL in the user's browser.
///
/// A tiny native channel is used instead of adding a plugin: the app only
/// needs this one intent, and a plugin would grow the APK for no other benefit.
/// On desktop/tests the channel is absent, so this fails closed.
class AppLinks {
  static const _channel = MethodChannel('com.dhandiary.app/links');

  static Future<bool> openExternal(String url) async {
    if (!url.startsWith('https://') && !url.startsWith('http://')) return false;
    try {
      final opened = await _channel.invokeMethod<bool>('openUrl', url);
      return opened ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
