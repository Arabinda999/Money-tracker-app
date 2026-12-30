import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../doc_import/attachment_store.dart';
import 'backup_service.dart';

class BackupImportSheet extends ConsumerStatefulWidget {
  Future<void> Function(String message) onSuccess;

  const BackupImportSheet({super.key, required this.onSuccess});

  static Future<void> show(
    BuildContext context, {
      required Future<void> Function(String message) onSuccess,
    }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => BackupImportSheet(onSuccess: onSuccess),
    );
  }

  @override
  ConsumerState<BackupImportSheet> createState() => _BackupImportSheetState();
}

class _BackupImportSheetState extends ConsumerState<BackupImportSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _importBackup() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final backupService = ref.read(backupServiceProvider);
      final file = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowedExtensions: ['abbackup'],
      );
      if (file == null || file.files.isEmpty) {
        setState(() => _busy = false);
        return;
      }
      final picked = file.files.first;
      if (!picked.name.endsWith('.abbackup')) {
        showSnack(messenger, snack('Please select a .abbackup file'));
        setState(() => _busy = false);
        return;
      }
      final bytes = picked.bytes!;
      final backup = await backupService.decrypt(bytes);
      if (backup == null) {
        showSnack(messenger, snack('Invalid backup file — wrong password or corrupted'));
        setState(() => _busy = false);
        return;
      }
      // Restore the backup
      await backupService.restore(backup);
      if (!mounted) return;
      widget.onSuccess('Backup restored successfully');
      Navigator.pop(context);
    } catch (e) {
      setState(() {
        _busy = false;
        _error = 'Import failed: $e';
      });
      showSnack(messenger, snack('Could not import backup — $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = AppStrings.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 8),
          Text(
            s.backupImportTitle,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.backupImportSubtitle,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text(
                  s.backupFileInfo,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  s.backupFileInfoDetail,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _importBackup,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            child: Text(_busy ? s.loading : s.backupImportAction),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(
                color: AppColors.danger,
                fontSize: 12,
              ),
            ),
          ],
          const SizedBox(height: 20),
        ],
      ),
    );
  }
}
