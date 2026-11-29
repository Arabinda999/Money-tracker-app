import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/screen_security.dart';
import '../../data/prefs/settings_store.dart';
import '../settings/theme_controller.dart';

final screenSecurityServiceProvider =
    Provider<ScreenSecurityService>((ref) => ScreenSecurityService());

/// "Block screenshots" toggle: persisted in SharedPreferences and applied to
/// the Android window immediately (no restart needed).
final blockScreenshotsProvider =
    NotifierProvider<BlockScreenshotsController, bool>(
  BlockScreenshotsController.new,
);

class BlockScreenshotsController extends Notifier<bool> {
  @override
  bool build() => ref.watch(settingsStoreProvider).blockScreenshots;

  SettingsStore get _store => ref.read(settingsStoreProvider);
  ScreenSecurityService get _service => ref.read(screenSecurityServiceProvider);

  Future<void> setEnabled(bool value) async {
    state = value;
    await _store.setBlockScreenshots(value);
    await _service.setSecure(value);
  }

  /// Re-applies the saved preference after a cold start.
  Future<void> apply() async {
    await _service.setSecure(state);
  }
}
