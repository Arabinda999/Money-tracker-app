import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/snack.dart';
import '../../core/i18n/app_strings.dart';
import '../../data/db/app_database.dart';
import 'snapshot_retention.dart';
import 'sync_engine.dart';
import 'sync_providers.dart';
import 'sync_service.dart';

class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.of(context).syncTitle)),
      body: const _SyncContent(),
    );
  }
}

class _SyncContent extends ConsumerWidget {
  const _SyncContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final service = ref.watch(syncServiceProvider);
    return service.when(
      data: (svc) => _SyncBody(service: svc),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, st) => Center(
        child: Text(
          AppStrings.of(context).templateFormat(
            AppStrings.of(context).syncErrorDetails,
            {'error': '$e'},
          ),
        ),
      ),
    );
  }
}

class _SyncBody extends ConsumerStatefulWidget {
  final SyncService service;
  const _SyncBody({required this.service});

  @override
  ConsumerState<_SyncBody> createState() => _SyncBodyState();
}

class _SyncBodyState extends ConsumerState<_SyncBody> {
  @override
  Widget build(BuildContext context) {
    final configured = widget.service.configured;
    final unlocked = widget.service.unlocked;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!configured) ...[
          _ConsentCard(onAccept: _setupSync, onPair: _pairExisting),
          const SizedBox(height: 16),
        ],
        if (configured && !unlocked) ...[
          _UnlockCard(
            service: widget.service,
            onUnlocked: () => setState(() {}),
          ),
          const SizedBox(height: 16),
        ],
        if (configured && unlocked) ...[
          _StatusCard(service: widget.service),
          const SizedBox(height: 16),
          _SyncActionsCard(service: widget.service, onSync: _syncNow),
          const SizedBox(height: 16),
          _SnapshotsCard(service: widget.service),
          const SizedBox(height: 16),
          _DevicesCard(service: widget.service),
          const SizedBox(height: 16),
          _SecurityCard(service: widget.service),
          const SizedBox(height: 16),
          _DangerZoneCard(service: widget.service),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  Future<void> _setupSync() async {
    final pass = TextEditingController();
    final confirm = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final passphrase = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppStrings.of(context).syncCreateVault),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(AppStrings.of(context).syncVaultInfo),
              const SizedBox(height: 12),
              TextFormField(
                controller: pass,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: AppStrings.of(context).syncPassphrase,
                ),
                validator: (v) => (v == null || v.trim().length < 8)
                    ? AppStrings.of(context).syncErrMinChars
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: confirm,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: AppStrings.of(context).syncConfirmPassphrase,
                ),
                validator: (v) =>
                    v != pass.text ? AppStrings.of(context).syncErrMatch : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppStrings.of(context).syncCancel),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(context, pass.text.trim());
              }
            },
            child: Text(AppStrings.of(context).syncContinue),
          ),
        ],
      ),
    );

    if (passphrase == null || passphrase.isEmpty || !mounted) return;

    try {
      final vaultData = await widget.service.enable(passphrase);
      if (!mounted) return;

      await showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: Text(AppStrings.of(context).syncSaveKeyTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppStrings.of(context).syncSaveKeyInfo),
              const SizedBox(height: 12),
              SelectableText(
                vaultData.recoveryPhrase,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppStrings.of(context).syncKeySaved),
            ),
          ],
        ),
      );

      setState(() {});
    } catch (e) {
      if (!mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          AppStrings.of(context).templateFormat(
            AppStrings.of(context).syncFailedSetup,
            {'error': '$e'},
          ),
        ),
      );
    }
  }

  Future<void> _pairExisting() async {
    final s = AppStrings.of(context);
    final result = await showDialog<_PairRequest>(
      context: context,
      builder: (_) => const _PairDialog(),
    );
    if (result == null || !mounted) return;

    try {
      await widget.service.pairWithVault(
        folderPath: result.folderPath,
        passphrase: result.useRecovery ? null : result.secret,
        recoveryPhrase: result.useRecovery ? result.secret : null,
      );
      if (!mounted) return;
      showSnack(ScaffoldMessenger.of(context), snack(s.syncPairSuccess));
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          s.templateFormat(s.syncPairFailed, {'error': '$e'}),
        ),
      );
    }
  }

  Future<void> _syncNow() async {
    try {
      final stats = await widget.service.syncNow();
      if (!mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          AppStrings.of(
            context,
          ).templateFormat(AppStrings.of(context).syncSynced, {
            'pushed': '${stats.pushed}',
            'applied': '${stats.applied}',
            'conflicts': '${stats.conflicts}',
          }),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          AppStrings.of(
            context,
          ).templateFormat(AppStrings.of(context).syncFailed, {'error': '$e'}),
        ),
      );
    }
  }
}

class _PairRequest {
  final String folderPath;
  final String secret;
  final bool useRecovery;
  const _PairRequest({
    required this.folderPath,
    required this.secret,
    required this.useRecovery,
  });
}

/// Dialog that gathers the sync folder + passphrase/recovery key needed to
/// pair this (fresh) device with an existing encrypted backup.
class _PairDialog extends StatefulWidget {
  const _PairDialog();

  @override
  State<_PairDialog> createState() => _PairDialogState();
}

class _PairDialogState extends State<_PairDialog> {
  final _secret = TextEditingController();
  String? _folder;
  bool _useRecovery = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _secret.dispose();
    super.dispose();
  }

  Future<void> _pickFolder() async {
    final s = AppStrings.of(context);
    try {
      final uri = await FilePicker.pickDirectory(
        dialogTitle: s.syncPairFolderPick,
      );
      if (uri != null && mounted) {
        setState(() => _folder = uri.toFilePath());
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '$e');
    }
  }

  void _submit() {
    final s = AppStrings.of(context);
    final secret = _secret.text.trim();
    if (_folder == null || _folder!.isEmpty) {
      setState(() => _error = s.syncPairFolderRequired);
      return;
    }
    if (secret.isEmpty || (!_useRecovery && secret.length < 8)) {
      setState(() => _error = s.syncErrMinChars);
      return;
    }
    Navigator.pop(
      context,
      _PairRequest(
        folderPath: _folder!,
        secret: secret,
        useRecovery: _useRecovery,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(s.syncPairTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.syncPairBody),
            const SizedBox(height: 16),
            Text(s.syncPairFolderLabel, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.folder_open),
              label: Text(
                _folder == null
                    ? s.syncPairFolderHint
                    : s.templateFormat(s.syncPairFolderPicked, {'path': _folder!}),
                overflow: TextOverflow.ellipsis,
              ),
              onPressed: _pickFolder,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _secret,
              obscureText: _useRecovery ? false : _obscure,
              maxLines: _useRecovery ? 4 : 1,
              decoration: InputDecoration(
                labelText: _useRecovery
                    ? s.syncRecoveryLabel
                    : s.syncPassphrase,
                hintText: _useRecovery ? s.syncRecoveryHint : null,
                suffixIcon: _useRecovery
                    ? null
                    : IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                errorText: _error,
                errorMaxLines: 3,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: Icon(
                  _useRecovery ? Icons.password : Icons.key,
                  size: 18,
                ),
                label: Text(s.syncPairUseRecovery),
                onPressed: () => setState(() => _useRecovery = !_useRecovery),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.syncCancel),
        ),
        FilledButton.icon(
          icon: const Icon(Icons.link),
          label: Text(s.syncPairUnlock),
          onPressed: _submit,
        ),
      ],
    );
  }
}

class _ConsentCard extends StatelessWidget {
  final VoidCallback onAccept;
  final VoidCallback onPair;
  const _ConsentCard({required this.onAccept, required this.onPair});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sync_outlined, color: scheme.primary),
                const SizedBox(width: 12),
                Text(
                  AppStrings.of(context).syncConsentTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(AppStrings.of(context).syncConsentBody),
            const SizedBox(height: 12),
            Text(AppStrings.of(context).syncConsentFeatures),
            const SizedBox(height: 16),
            Text(AppStrings.of(context).syncConsentPrivacy),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onAccept,
              child: Text(AppStrings.of(context).syncEnable),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              icon: const Icon(Icons.link),
              label: Text(AppStrings.of(context).syncPairButton),
              onPressed: onPair,
            ),
          ],
        ),
      ),
    );
  }
}

class _UnlockCard extends ConsumerStatefulWidget {
  final SyncService service;
  final VoidCallback onUnlocked;
  const _UnlockCard({required this.service, required this.onUnlocked});

  @override
  ConsumerState<_UnlockCard> createState() => _UnlockCardState();
}

class _UnlockCardState extends ConsumerState<_UnlockCard> {
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  Future<void> _tryUnlock({String? recovery}) async {
    setState(() => _busy = true);
    try {
      await widget.service.unlock(
        passphrase: recovery == null ? _pass.text.trim() : null,
        recoveryPhrase: recovery,
      );
      if (!mounted) return;
      widget.onUnlocked();
    } catch (e) {
      if (!mounted) return;
      setState(
        () => _error = AppStrings.of(
          context,
        ).templateFormat(AppStrings.of(context).syncErrUnlock, {'error': '$e'}),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.of(context).syncUnlockTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.of(context).syncUnlockBody,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pass,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: AppStrings.of(context).syncPassphrase,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _tryUnlock,
              child: _busy
                  ? const CircularProgressIndicator()
                  : Text(AppStrings.of(context).syncUnlock),
            ),
            TextButton(
              onPressed: () => _showRecoveryDialog(),
              child: Text(AppStrings.of(context).syncUseRecoveryKey),
            ),
          ],
        ),
      ),
    );
  }

  void _showRecoveryDialog() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppStrings.of(context).syncRecoveryTitle),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: AppStrings.of(context).syncRecoveryHint,
            labelText: AppStrings.of(context).syncRecoveryLabel,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppStrings.of(context).syncCancel),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _tryUnlock(recovery: controller.text);
            },
            child: Text(AppStrings.of(context).syncUnlock),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends ConsumerWidget {
  final SyncService service;
  const _StatusCard({required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    final conflicts = ref.watch(syncConflictCountProvider);
    final pending = ref.watch(syncPendingOutboxProvider);
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, color: scheme.primary),
                const SizedBox(width: 12),
                Text(
                  AppStrings.of(context).syncStatus,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                _SyncStatusChip(
                  status: status,
                  conflicts: conflicts,
                  pending: pending,
                ),
              ],
            ),
            const SizedBox(height: 12),
            status.when(
              data: (stats) => _buildStats(context, stats),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text(
                AppStrings.of(context).templateFormat(
                  AppStrings.of(context).syncErrorDetails,
                  {'error': '$e'},
                ),
                style: TextStyle(color: scheme.error),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStats(BuildContext context, SyncStats? stats) {
    if (stats == null) {
      return Text(AppStrings.of(context).syncNoSync);
    }
    final at = stats.at.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppStrings.of(context).templateFormat(
            AppStrings.of(context).syncLastSync,
            {'date': _fmt(at)},
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            _Stat(AppStrings.of(context).syncSent, stats.pushed),
            _Stat(AppStrings.of(context).syncReceived, stats.applied),
            _Stat(AppStrings.of(context).syncConflicts, stats.conflicts),
            _Stat(AppStrings.of(context).syncSkipped, stats.skipped),
            if (stats.failed > 0)
              _Stat(
                AppStrings.of(context).syncFailedLabel,
                stats.failed,
                isError: true,
              ),
          ],
        ),
        if (stats.error != null) ...[
          const SizedBox(height: 8),
          Text(
            stats.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }

  String _fmt(DateTime dt) =>
      '${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final bool isError;
  const _Stat(this.label, this.value, {this.isError = false});

  @override
  Widget build(BuildContext context) {
    final color = isError
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    return Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _SyncStatusChip extends StatelessWidget {
  final AsyncValue<SyncStats?> status;
  final AsyncValue<int> conflicts;
  final AsyncValue<int> pending;
  const _SyncStatusChip({
    required this.status,
    required this.conflicts,
    required this.pending,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return status.when(
      data: (stats) {
        if (stats == null) {
          return _ChipLabel(s.syncChipNotSynced, Icons.cloud_off);
        }
        if (stats.failed > 0) {
          return _ChipLabel(s.syncFailedLabel, Icons.error, color: Colors.red);
        }
        if (stats.conflicts > 0) {
          return _ChipLabel(
            s.syncConflicts,
            Icons.warning_amber,
            color: Colors.orange,
          );
        }
        if (stats.pulled > 0 || stats.pushed > 0) {
          return _ChipLabel(
            s.syncChipSynced,
            Icons.cloud_done,
            color: Colors.green,
          );
        }
        return _ChipLabel(s.syncChipIdle, Icons.cloud_queue);
      },
      loading: () => _ChipLabel(s.syncChipLoading, Icons.hourglass_empty),
      error: (_, _) => _ChipLabel(s.error, Icons.error, color: Colors.red),
    );
  }
}

class _ChipLabel extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color? color;
  const _ChipLabel(this.label, this.icon, {this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Theme.of(context).colorScheme.primary;
    return Chip(
      avatar: Icon(icon, size: 16, color: c),
      label: Text(label, style: TextStyle(color: c)),
      backgroundColor: c.withValues(alpha: 0.1),
      side: BorderSide(color: c.withValues(alpha: 0.3)),
    );
  }
}

final syncPendingOutboxProvider = FutureProvider<int>((ref) async {
  final service = await ref.watch(syncServiceProvider.future);
  if (!service.configured || !service.unlocked) return 0;
  return service.pendingOutbox();
});

class _SyncActionsCard extends StatelessWidget {
  final SyncService service;
  final VoidCallback onSync;
  const _SyncActionsCard({required this.service, required this.onSync});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.of(context).syncActionsTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.sync),
                  label: Text(AppStrings.of(context).syncNow),
                  onPressed: onSync,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.folder_open),
                  label: Text(AppStrings.of(context).syncChangeFolder),
                  onPressed: () => _pickFolder(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.of(
                context,
              ).templateFormat(AppStrings.of(context).syncFolderLabel, {
                'folder':
                    service.folder ?? AppStrings.of(context).syncFolderDefault,
              }),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickFolder(BuildContext context) async {
    try {
      final uri = await FilePicker.pickDirectory(
        dialogTitle: AppStrings.of(context).syncChooseFolderTitle,
      );
      if (uri != null && context.mounted) {
        final path = uri.toFilePath();
        await service.setFolder(path);
        if (context.mounted) {
          showSnack(
            ScaffoldMessenger.of(context),
            snack(
              AppStrings.of(context).templateFormat(
                AppStrings.of(context).syncFolderSet,
                {'path': path},
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(
          ScaffoldMessenger.of(context),
          snack(
            AppStrings.of(context).templateFormat(
              AppStrings.of(context).syncFolderPickFailed,
              {'error': e.toString()},
            ),
          ),
        );
      }
    }
  }
}

class _SnapshotsCard extends ConsumerWidget {
  final SyncService service;
  const _SnapshotsCard({required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  AppStrings.of(context).syncSnapshotsTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(AppStrings.of(context).syncCreateSnapshot),
                  onPressed: () => _createSnapshot(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.of(context).syncSnapshotsSubtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<SyncSnapshot>>(
              future: service.snapshots().then((s) => s.list()),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data ?? [];
                if (list.isEmpty) {
                  return Text(AppStrings.of(context).syncNoSnapshots);
                }
                return Column(
                  children: list
                      .map((s) => _SnapshotTile(snapshot: s, service: service))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createSnapshot(BuildContext context) async {
    final strings = AppStrings.of(context);
    try {
      final s = await service.createSnapshot(label: 'Manual');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.templateFormat(strings.syncSnapshotCreated, {
              'file': s.fileName,
            }),
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            strings.templateFormat(strings.syncActionFailed, {'error': '$e'}),
          ),
        ),
      );
    }
  }
}

class _SnapshotTile extends ConsumerWidget {
  final SyncSnapshot snapshot;
  final SyncService service;
  const _SnapshotTile({required this.snapshot, required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final created = DateTime.fromMillisecondsSinceEpoch(snapshot.createdAtMs);
    final kind = SnapshotKind.parse(snapshot.kind);
    final s = AppStrings.of(context);
    final kindLabel = switch (kind) {
      SnapshotKind.daily => s.syncKindDaily,
      SnapshotKind.weekly => s.syncKindWeekly,
      SnapshotKind.monthly => s.syncKindMonthly,
      SnapshotKind.manual => s.syncKindManual,
    };
    return ListTile(
      leading: Icon(
        _kindIcon(kind),
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text('$kindLabel - ${_fmt(created)}'),
      subtitle: Text(
        '${_fmtBytes(snapshot.byteSize)} • ${s.templateFormat(s.syncTransactionsCount, {'count': '${snapshot.transactionCount}'})}',
      ),
      trailing: PopupMenuButton<String>(
        onSelected: (v) => _onAction(v, context),
        itemBuilder: (_) => [
          PopupMenuItem(value: 'restore', child: Text(s.syncRestore)),
          PopupMenuItem(value: 'export', child: Text(s.syncExportFile)),
          PopupMenuItem(value: 'delete', child: Text(s.syncDeleteAction)),
        ],
      ),
    );
  }

  IconData _kindIcon(SnapshotKind k) => switch (k) {
    SnapshotKind.daily => Icons.calendar_today,
    SnapshotKind.weekly => Icons.date_range,
    SnapshotKind.monthly => Icons.calendar_month,
    SnapshotKind.manual => Icons.flag,
  };

  String _fmt(DateTime dt) =>
      '${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';

  String _fmtBytes(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _onAction(String action, BuildContext context) async {
    final s = AppStrings.of(context);
    try {
      switch (action) {
        case 'restore':
          await service.restoreSnapshot(snapshot);
          if (!context.mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(s.syncRestoredFromSnapshot)));
          break;
        case 'export':
          final bytes = await service.exportSnapshot(snapshot);
          final fileName = snapshot.fileName;
          try {
            await FilePicker.saveFile(
              dialogTitle: s.syncSaveSnapshot,
              fileName: fileName,
              bytes: bytes,
            );
            if (!context.mounted) return;
            showSnack(
              ScaffoldMessenger.of(context),
              snack(s.syncSnapshotExported),
            );
          } catch (_) {
            if (!context.mounted) return;
            showSnack(
              ScaffoldMessenger.of(context),
              snack(s.syncExportCancelled),
            );
          }
          break;
        case 'delete':
          final ok = await _confirmDelete(context);
          if (ok && context.mounted) {
            await service.deleteSnapshot(snapshot.id);
            if (!context.mounted) return;
            showSnack(
              ScaffoldMessenger.of(context),
              snack(s.syncSnapshotDeleted),
            );
          }
          break;
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(s.templateFormat(s.syncErrorDetails, {'error': '$e'})),
        ),
      );
    }
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    final s = AppStrings.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text(s.syncDeleteSnapshotTitle),
            content: Text(s.syncDeleteSnapshotBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(s.syncCancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(s.syncDeleteAction),
              ),
            ],
          ),
        ) ??
        false;
  }
}

class _DevicesCard extends ConsumerWidget {
  final SyncService service;
  const _DevicesCard({required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.of(context).syncDevicesTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.of(context).syncDevicesSubtitle,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<SyncDevice>>(
              future: service.devices(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data ?? [];
                return Column(
                  children: list
                      .map((d) => _DeviceTile(device: d, service: service))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceTile extends ConsumerWidget {
  final SyncDevice device;
  final SyncService service;
  const _DeviceTile({required this.device, required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isThis = device.isThisDevice;
    return ListTile(
      leading: CircleAvatar(
        child: Text(device.platform.isNotEmpty ? device.platform[0] : '?'),
      ),
      title: Text(
        '${device.name}${isThis ? AppStrings.of(context).syncThisDeviceSuffix : ''}',
      ),
      subtitle: Text(
        AppStrings.of(
          context,
        ).syncDeviceLastSeen.replaceAll('{date}', _fmt(device.lastSeenAtMs)),
      ),
      trailing: isThis
          ? null
          : IconButton(
              icon: const Icon(Icons.block, color: Colors.red),
              onPressed: () => _revoke(context),
            ),
    );
  }

  String _fmt(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _revoke(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(
          AppStrings.of(
            context,
          ).syncRevokeDeviceTitle.replaceAll('{name}', device.name),
        ),
        content: Text(AppStrings.of(context).syncRevokeDeviceBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppStrings.of(context).syncCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppStrings.of(context).syncRevoke),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await service.revokeDevice(device.deviceId);
      if (context.mounted) {
        showSnack(
          ScaffoldMessenger.of(context),
          snack(AppStrings.of(context).syncDeviceRevoked),
        );
      }
    }
  }
}

class _SecurityCard extends ConsumerWidget {
  final SyncService service;
  const _SecurityCard({required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              AppStrings.of(context).syncSecurityTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.lock_reset),
                  label: Text(AppStrings.of(context).syncChangePassphrase),
                  onPressed: () => _changePassphrase(context),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.key),
                  label: Text(AppStrings.of(context).syncNewRecoveryKey),
                  onPressed: () => _newRecoveryKey(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(AppStrings.of(context).syncSecuritySubtitle),
          ],
        ),
      ),
    );
  }

  Future<void> _changePassphrase(BuildContext context) async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppStrings.of(context).syncChangePassphrase),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: current,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: AppStrings.of(context).syncCurrentPassphrase,
                ),
                validator: (v) => v == null || v.length < 8
                    ? AppStrings.of(context).syncAtLeast8Chars
                    : null,
              ),
              TextFormField(
                controller: next,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: AppStrings.of(context).syncNewPassphrase,
                ),
                validator: (v) => v == null || v.length < 8
                    ? AppStrings.of(context).syncAtLeast8Chars
                    : null,
              ),
              TextFormField(
                controller: confirm,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: AppStrings.of(context).syncConfirmNewPassphrase,
                ),
                validator: (v) => v != next.text
                    ? AppStrings.of(context).syncMustMatch
                    : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppStrings.of(context).syncCancel),
          ),
          FilledButton(
            onPressed: () async {
              if (formKey.currentState?.validate() != true) return;
              Navigator.pop(context);
              try {
                await service.changePassphrase(current.text, next.text);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(AppStrings.of(context).syncPassphraseChanged),
                  ),
                );
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      AppStrings.of(context).templateFormat(
                        AppStrings.of(context).syncActionFailed,
                        {'error': '$e'},
                      ),
                    ),
                  ),
                );
              }
            },
            child: Text(AppStrings.of(context).syncChange),
          ),
        ],
      ),
    );
  }

  Future<void> _newRecoveryKey(BuildContext context) async {
    try {
      final phrase = await service.replaceRecoveryPhrase();
      if (!context.mounted) return;
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(AppStrings.of(context).syncNewRecoveryKeyTitle),
          content: SelectableText(phrase),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppStrings.of(context).syncSavedRecoveryKey),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.of(context).templateFormat(
              AppStrings.of(context).syncActionFailed,
              {'error': '$e'},
            ),
          ),
        ),
      );
    }
  }
}

class _DangerZoneCard extends ConsumerWidget {
  final SyncService service;
  const _DangerZoneCard({required this.service});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer.withValues(alpha: 0.1),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning, color: scheme.error),
                const SizedBox(width: 12),
                Text(
                  AppStrings.of(context).syncDangerZoneTitle,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(color: scheme.error),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(AppStrings.of(context).syncDangerZoneSubtitle),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.cloud_off),
                  label: Text(AppStrings.of(context).syncDeleteCloudData),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                  ),
                  onPressed: () => _deleteCloudData(context),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.delete_forever),
                  label: Text(AppStrings.of(context).syncDeleteAccount),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                  ),
                  onPressed: () => _deleteAccount(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteCloudData(BuildContext context) async {
    final ok = await _doubleConfirm(
      context,
      AppStrings.of(context).syncDeleteCloudData,
      AppStrings.of(context).syncDeleteCloudDataConfirm,
    );
    if (ok && context.mounted) {
      await service.deleteCloudData();
      if (!context.mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack(AppStrings.of(context).syncCloudDataDeleted),
      );
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final wipeLocal = await _doubleConfirm(
      context,
      AppStrings.of(context).syncDeleteAccount,
      AppStrings.of(context).syncDeleteAccountConfirm1,
    );
    if (wipeLocal != true || !context.mounted) return;

    final wipeAll = await _doubleConfirm(
      context,
      AppStrings.of(context).syncWipeLocalDataTitle,
      AppStrings.of(context).syncWipeLocalDataConfirm,
    );
    if (!context.mounted) return;
    await service.deleteAccount(wipeLocal: wipeAll);
    if (!context.mounted) return;
    showSnack(
      ScaffoldMessenger.of(context),
      snack(
        wipeAll
            ? AppStrings.of(context).syncAccountDeletedAll
            : AppStrings.of(context).syncAccountDeletedLocal,
      ),
    );
  }

  Future<bool> _doubleConfirm(
    BuildContext context,
    String title,
    String message,
  ) async {
    final first = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppStrings.of(context).syncCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppStrings.of(context).syncConfirm),
          ),
        ],
      ),
    );
    if (first != true) return false;
    if (!context.mounted) return false;

    final second = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(AppStrings.of(context).syncAreYouSure),
        content: Text(
          '$message\n\n${AppStrings.of(context).syncTypeDeleteToConfirm}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppStrings.of(context).syncCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppStrings.of(context).syncDelete),
          ),
        ],
      ),
    );
    return second == true;
  }
}
