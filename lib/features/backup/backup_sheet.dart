import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../budgets/budgets_providers.dart';
import '../dashboard/dashboard_providers.dart';
import '../onboarding/bootstrap_provider.dart';
import 'backup_service.dart';
import 'passphrase_strength.dart';

enum _BackupAction { create, restore }

Future<void> showBackupSheet(BuildContext context) async {
  final action = await showModalBottomSheet<_BackupAction>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const _BackupSheet(),
  );
  if (action == null || !context.mounted) return;

  switch (action) {
    case _BackupAction.create:
      final saved = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        sheetAnimationStyle: AppMotion.sheet(context),
        builder: (_) => const _CreateBackupSheet(),
      );
      if (saved == true && context.mounted) {
        showSnack(
          ScaffoldMessenger.of(context),
          snack('Encrypted backup saved. Keep the passphrase somewhere safe.'),
        );
      }
    case _BackupAction.restore:
      await _pickAndRestore(context);
  }
}

Future<void> _pickAndRestore(BuildContext context) async {
  final List<PlatformFile> files;
  try {
    files = await FilePicker.pickFiles(
      dialogTitle: 'Choose an Dhan Diary backup',
    );
  } catch (e) {
    if (context.mounted) {
      showSnack(
        ScaffoldMessenger.of(context),
        snack('Could not open the file picker: $e'),
      );
    }
    return;
  }
  if (files.isEmpty || !context.mounted) return;

  final file = files.single;
  if (!isBackupFileName(file.name)) {
    showSnack(
      ScaffoldMessenger.of(context),
      snack('Choose a Dhan Diary backup (.ambackup or .dhbackup).'),
    );
    return;
  }

  final Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } catch (e) {
    if (context.mounted) {
      showSnack(
        ScaffoldMessenger.of(context),
        snack('Could not read that file: $e'),
      );
    }
    return;
  }
  if (!context.mounted) return;

  final BackupHeader header;
  try {
    header = BackupHeader.parse(bytes);
  } on BackupException catch (e) {
    showSnack(ScaffoldMessenger.of(context), snack(e.message));
    return;
  }

  final result = await showModalBottomSheet<BackupRestoreResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) =>
        _RestoreBackupSheet(fileName: file.name, bytes: bytes, header: header),
  );

  if (result != null && context.mounted) {
    final extras = result.attachments > 0
        ? ' · ${result.attachments} attachments'
        : '';
    showSnack(
      ScaffoldMessenger.of(context),
      snack(
        'Restored ${result.transactions} transactions$extras from '
        '${AppDate.fmtDate(result.backupCreatedAt)}.',
      ),
    );
  }
}

class _BackupSheet extends StatelessWidget {
  const _BackupSheet();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget action({
      required IconData icon,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
    }) {
      return ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: scheme.onPrimaryContainer, size: 22),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );
    }

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Encrypted backup',
              style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'A complete copy of your accounts, transactions, budgets, loans, '
              'cards, goals, reminders, receipts and scanned documents — '
              'sealed with AES-256-GCM.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  action(
                    icon: Icons.lock_outline,
                    title: 'Create backup',
                    subtitle: 'Save a passphrase-locked file you keep yourself',
                    onTap: () =>
                        Navigator.of(context).pop(_BackupAction.create),
                  ),
                  const Divider(height: 1),
                  action(
                    icon: Icons.settings_backup_restore,
                    title: 'Restore backup',
                    subtitle: 'Replace this phone\'s data from a backup file',
                    onTap: () =>
                        Navigator.of(context).pop(_BackupAction.restore),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.key_off_outlined,
                  size: 17,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'The passphrase is never stored or sent anywhere. If you '
                    'lose it, the backup cannot be opened — not even by us.',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CreateBackupSheet extends ConsumerStatefulWidget {
  const _CreateBackupSheet();

  @override
  ConsumerState<_CreateBackupSheet> createState() => _CreateBackupSheetState();
}

class _CreateBackupSheetState extends ConsumerState<_CreateBackupSheet> {
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final pass = _pass.text;
    if (pass.length < kBackupMinPassphrase) {
      setState(
        () => _error =
            'Use at least $kBackupMinPassphrase characters. A short phrase is easier to guess.',
      );
      return;
    }
    if (pass != _confirm.text) {
      setState(() => _error = 'The passphrases do not match.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await ref.read(backupServiceProvider).createBackup(pass);
      if (!mounted) return;
      final uri = await FilePicker.saveFile(
        fileName: backupFileName(),
        bytes: bytes,
        mimeType: 'application/octet-stream',
        dialogTitle: 'Save encrypted backup',
      );
      if (!mounted) return;
      if (uri == null) {
        setState(() {
          _busy = false;
          _error = 'Save cancelled. Your backup was not written.';
        });
        return;
      }
      Navigator.of(context).pop(true);
    } on BackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not create the backup: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Create encrypted backup',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Choose a passphrase you will remember. It is the only key '
                    'to this file.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    key: const ValueKey('backup_passphrase'),
                    controller: _pass,
                    enabled: !_busy,
                    obscureText: _obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Passphrase',
                      hintText: 'At least $kBackupMinPassphrase characters',
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  if (_pass.text.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _PassphraseMeter(check: evaluatePassphrase(_pass.text)),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('backup_passphrase_confirm'),
                    controller: _confirm,
                    enabled: !_busy,
                    obscureText: _obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Confirm passphrase',
                      prefixIcon: Icon(Icons.key_outlined),
                    ),
                    onSubmitted: (_) => _busy ? null : _create(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      key: const ValueKey('backup_error'),
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (_busy) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 10),
                    Text(
                      'Encrypting your data…',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  FilledButton.icon(
                    key: const ValueKey('create_backup_button'),
                    onPressed: _busy ? null : _create,
                    icon: const Icon(Icons.lock_outline),
                    label: const Text('Create backup'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Keep the file and the passphrase separately. The app '
                    'cannot recover either one for you.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Colour-coded meter shown while the user types a backup passphrase.
class _PassphraseMeter extends StatelessWidget {
  final PassphraseCheck check;

  const _PassphraseMeter({required this.check});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (check.strength) {
      PassphraseStrength.tooShort ||
      PassphraseStrength.weak => AppColors.danger,
      PassphraseStrength.fair => scheme.tertiary,
      PassphraseStrength.strong ||
      PassphraseStrength.veryStrong => AppColors.success,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Strength: ${check.label}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const Spacer(),
            if (check.bits > 0)
              Text(
                '~${check.bits} bits',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: check.progress,
            minHeight: 6,
            backgroundColor: scheme.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          check.hint,
          style: TextStyle(
            fontSize: 11.5,
            color: scheme.onSurfaceVariant,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

class _RestoreBackupSheet extends ConsumerStatefulWidget {
  final String fileName;
  final Uint8List bytes;
  final BackupHeader header;

  const _RestoreBackupSheet({
    required this.fileName,
    required this.bytes,
    required this.header,
  });

  @override
  ConsumerState<_RestoreBackupSheet> createState() =>
      _RestoreBackupSheetState();
}

class _RestoreBackupSheetState extends ConsumerState<_RestoreBackupSheet> {
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _pass.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    if (_pass.text.isEmpty) {
      setState(() => _error = 'Enter the backup passphrase.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref
          .read(backupServiceProvider)
          .restoreBackup(widget.bytes, _pass.text);
      if (!mounted) return;

      // One-shot providers need a nudge; stream providers refresh themselves
      // when the copy transaction commits.
      ref.invalidate(bootstrapProvider);
      ref.invalidate(profileProvider);
      ref.invalidate(accountsOnceProvider);
      ref.invalidate(expenseCategoriesProvider);
      ref.invalidate(demoActiveProvider);

      Navigator.of(context).pop(result);
    } on BackupException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not restore the backup: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final h = widget.header;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Restore backup',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${h.transactions} transactions · ${h.accounts} accounts\n'
                    '${AppDate.fmtDate(h.createdAt)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.danger,
                          size: 19,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'This replaces every account, transaction, budget '
                            'receipt and attachment stored by the app on this phone. '
                            'Your app lock stays as it is.',
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontSize: 12,
                              height: 1.45,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    key: const ValueKey('restore_passphrase'),
                    controller: _pass,
                    enabled: !_busy,
                    obscureText: _obscure,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Backup passphrase',
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    onSubmitted: (_) => _busy ? null : _restore(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      key: const ValueKey('restore_error'),
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  if (_busy) ...[
                    const LinearProgressIndicator(),
                    const SizedBox(height: 10),
                    Text(
                      'Decrypting and restoring…',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  FilledButton.icon(
                    key: const ValueKey('restore_backup_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.danger,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: _busy ? null : _restore,
                    icon: const Icon(Icons.settings_backup_restore),
                    label: const Text('Restore and replace data'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
