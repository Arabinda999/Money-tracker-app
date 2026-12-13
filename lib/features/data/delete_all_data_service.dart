import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../data/prefs/settings_store.dart';
import '../doc_import/attachment_store.dart';
import '../security/security_store.dart';
import '../settings/theme_controller.dart' show settingsStoreProvider;

/// Erases every trace of the user's data from this phone.
///
/// Database rows are only part of the story: receipts and scanned documents
/// live as encrypted files, the avatar is a plain image in documents, and the
/// app-lock / sync / attachment keys live in secure storage. This service
/// clears all of them so "Delete all data" is honest.
class DeleteAllDataService {
  final AppDatabase db;
  final AttachmentStore attachments;
  final SettingsStore settings;
  final SecretStore secrets;
  final Future<Directory> Function() documentsDirectory;

  /// Where the backup/import safety snapshots are kept.
  final Future<Directory> Function() supportDirectory;

  DeleteAllDataService({
    required this.db,
    required this.attachments,
    required this.settings,
    required this.secrets,
    Future<Directory> Function()? documentsDirectory,
    Future<Directory> Function()? supportDirectory,
  }) : documentsDirectory =
           documentsDirectory ?? getApplicationDocumentsDirectory,
       supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  /// Secrets created by the security, sync and attachment features.
  static const _secretKeys = [
    // App lock
    'app_lock_pin_hash',
    'app_lock_pin_salt',
    'app_lock_failed_attempts',
    'app_lock_lockout_until',
    'app_lock_lockout_level',
    // Sync vault
    'amb_sync_dek_v1',
    // Encrypted attachments (also cleared by AttachmentStore.clearKey, kept
    // here so a future store implementation cannot leave the key behind).
    'doc_attachment_key_v1',
  ];

  Future<void> deleteEverything() async {
    // Rows first: this stops every stream and frees the encrypted blobs.
    await db.wipeAllData();

    // Encrypted attachments + their key.
    await attachments.deleteAll();
    await attachments.clearKey();

    // Device-local settings (onboarding flag, lock toggle, language, …).
    await settings.resetAll();

    // Avatar images written by the profile page.
    await _deleteAvatarFiles();

    // Unencrypted pre-restore / pre-import snapshots are data too.
    await _deleteQuietly(Directory('${(await _supportDir()).path}/safety'));

    // App-lock PIN, sync vault key, throttle counters.
    for (final key in _secretKeys) {
      try {
        await secrets.delete(key);
      } catch (_) {
        // Secure storage may be unavailable on some devices; the data is gone
        // either way, so never fail the whole operation for one key.
      }
    }
  }

  Future<Directory> _supportDir() async {
    try {
      return await supportDirectory();
    } catch (_) {
      return Directory.systemTemp;
    }
  }

  static Future<void> _deleteQuietly(Directory dir) async {
    try {
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // A locked file must not stop the rest of the wipe.
    }
  }

  Future<void> _deleteAvatarFiles() async {
    try {
      final dir = await documentsDirectory();
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isEmpty
            ? ''
            : entity.uri.pathSegments.last;
        if (name.startsWith('avatar_')) {
          try {
            await entity.delete();
          } catch (_) {
            // Ignore a single locked file.
          }
        }
      }
    } catch (_) {
      // Documents directory missing is fine — there is nothing to delete.
    }
  }
}

final deleteAllDataServiceProvider = Provider<DeleteAllDataService>((ref) {
  return DeleteAllDataService(
    db: ref.watch(dbProvider),
    attachments: ref.watch(attachmentStoreProvider),
    settings: ref.watch(settingsStoreProvider),
    secrets: ref.watch(secretStoreProvider),
  );
});
