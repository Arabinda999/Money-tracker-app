import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/platform/build_identity.dart';
import '../../data/providers.dart';
import '../backup/backup_sheet.dart';

/// SharedPreferences key: the Sideload first-run update notice was shown.
const sideloadUpdateNoticeSeenKey = 'sideload_update_notice_seen_v1';

/// Shows the one-time "how updates work" notice on the Sideload flavor.
///
/// Only runs for the sideload package and only once; the Play flavor updates
/// through the Play Store and never sees this dialog.
Future<void> maybeShowSideloadUpdateNotice(
  BuildContext context,
  WidgetRef ref,
) async {
  final SharedPreferences prefs;
  try {
    prefs = ref.read(prefsProvider);
  } catch (_) {
    return;
  }
  if (prefs.getBool(sideloadUpdateNoticeSeenKey) ?? false) return;

  final id = await BuildIdentity.load();
  if (id.flavor != 'sideload') return;
  if (!context.mounted) return;

  // Mark as seen before showing so a back-press or hot reload cannot loop it.
  await prefs.setBool(sideloadUpdateNoticeSeenKey, true);
  if (!context.mounted) return;

  final backupNow = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('How updates work'),
      content: const SingleChildScrollView(
        child: Text(
          'New versions of Dhan Diary Sideload come from the same GitHub '
          'release page as this build. They install over this app and keep '
          'your data.\n\n'
          'Android only accepts an update signed with the same developer key. '
          'Download the complete APK, check its SHA-256 if you can, and open '
          'it from your file manager. If Android says "App not installed", '
          'the download is usually incomplete — delete it and download it '
          'again.\n\n'
          'Keep an encrypted backup before updating. You need it if you ever '
          'move to a build with a different package name or signing key.\n\n'
          'You can always find the package and signing certificate under '
          'Settings → About.',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Got it'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.backup_outlined, size: 18),
          label: const Text('Back up before updating'),
        ),
      ],
    ),
  );
  if (backupNow == true && context.mounted) {
    await showBackupSheet(context);
  }
}
