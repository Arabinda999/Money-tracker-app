import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/db/app_database.dart';
import '../../data/db/db.dart';

/// How many pre-import snapshots to keep on the device.
const int kImportSnapshotsToKeep = 3;

/// Writes a database snapshot just before an import runs, so a bad statement
/// can be undone even if the import batch itself is wrong.
class ImportSafetyService {
  final AppDatabase db;
  final Future<Directory> Function() supportDirectory;

  ImportSafetyService(this.db, {Future<Directory> Function()? supportDirectory})
    : supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  /// Best-effort: a full disk or platform failure must never block the import.
  Future<void> capture() async {
    try {
      final root = await supportDirectory();
      final dir = Directory('${root.path}/safety');
      if (!await dir.exists()) await dir.create(recursive: true);
      final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
        RegExp(r'[:.]'),
        '-',
      );
      final path = '${dir.path}/pre-import-$stamp.sqlite';
      await db.customStatement('VACUUM INTO ?', [path]);
      await _prune(dir);
    } catch (_) {
      // The import still proceeds; undo and duplicate detection remain.
    }
  }

  static Future<void> _prune(Directory dir) async {
    try {
      final files = await dir
          .list()
          .where(
            (e) =>
                e is File &&
                e.path.endsWith('.sqlite') &&
                e.uri.pathSegments.last.startsWith('pre-import-'),
          )
          .cast<File>()
          .toList();
      files.sort((a, b) => b.path.compareTo(a.path));
      for (var i = kImportSnapshotsToKeep; i < files.length; i++) {
        try {
          await files[i].delete();
        } catch (_) {
          // Ignore one locked file.
        }
      }
    } catch (_) {
      // Pruning is cosmetic.
    }
  }
}

final importSafetyServiceProvider = Provider<ImportSafetyService>((ref) {
  return ImportSafetyService(ref.watch(dbProvider));
});
