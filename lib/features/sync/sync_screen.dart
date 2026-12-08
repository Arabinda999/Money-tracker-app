import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/snack.dart';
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
      appBar: AppBar(title: const Text('Backup & Sync')),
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
      error: (e, st) => Center(child: Text('Error: $e')),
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
          _ConsentCard(onAccept: _setupSync),
          const SizedBox(height: 16),
        ],
        if (configured && !unlocked) ...[
          _UnlockCard(service: widget.service, onUnlocked: () => setState(() {})),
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
        title: const Text('Create Vault Passphrase'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'This passphrase encrypts your data locally before syncing. '
                'Choose a strong passphrase (at least 8 characters).',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: pass,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Passphrase'),
                validator: (v) => (v == null || v.trim().length < 8) ? 'Minimum 8 characters' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: confirm,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm Passphrase'),
                validator: (v) => v != pass.text ? 'Passphrases do not match' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() == true) {
                Navigator.pop(context, pass.text.trim());
              }
            },
            child: const Text('Continue'),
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
          title: const Text('Save Your Recovery Key'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'If you forget your passphrase or lose this device, this 24-word recovery key is the ONLY way to recover your data.',
              ),
              const SizedBox(height: 12),
              SelectableText(
                vaultData.recoveryPhrase,
                style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'monospace'),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('I Have Saved My Recovery Key'),
            ),
          ],
        ),
      );

      setState(() {});
    } catch (e) {
      if (!mounted) return;
      showSnack(ScaffoldMessenger.of(context), snack('Failed to setup sync: $e'));
    }
  }

  Future<void> _syncNow() async {
    try {
      final stats = await widget.service.syncNow();
      if (!mounted) return;
      showSnack(
        ScaffoldMessenger.of(context),
        snack('Synced: ${stats.pushed} sent, ${stats.applied} received, ${stats.conflicts} conflicts'),
      );
    } catch (e) {
      if (!mounted) return;
      showSnack(ScaffoldMessenger.of(context), snack('Sync failed: $e'));
    }
  }
}

class _ConsentCard extends StatelessWidget {
  final VoidCallback onAccept;
  const _ConsentCard({required this.onAccept});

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
                Text('Backup & Sync', style: Theme.of(context).textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Optional end-to-end encrypted sync and backup. Your financial data stays private: '
              'a passphrase-derived key encrypts everything before it leaves this device. '
              'No one — not us, not your cloud provider — can read it.',
            ),
            const SizedBox(height: 12),
            const Text(
              '• AES-256-GCM encryption with Argon2id key derivation\n'
              '• 24-word recovery key for disaster recovery\n'
              '• Daily, weekly, monthly encrypted snapshots (7/4/6 retained)\n'
              '• Conflict review instead of silent overwrite\n'
              '• Works with any folder (local, SD card, cloud-synced folder)\n'
              '• Guest/offline mode is the default — nothing happens until you enable it',
            ),
            const SizedBox(height: 16),
            const Text(
              'Privacy: No analytics, no ads, no tracking. You control your data. '
              'Card numbers, CVV, PAN, Aadhaar, passwords, and SMS bodies are never uploaded. '
              'See Privacy Policy for details.',
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onAccept, child: const Text('Enable Backup & Sync')),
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
      setState(() => _error = 'Unlock failed: $e');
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
            Text('Unlock Sync', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Enter your passphrase or use the 24-word recovery key.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pass,
              obscureText: _obscure,
              decoration: InputDecoration(
                labelText: 'Passphrase',
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : _tryUnlock,
              child: _busy ? const CircularProgressIndicator() : const Text('Unlock'),
            ),
            TextButton(
              onPressed: () => _showRecoveryDialog(),
              child: const Text('Use recovery key instead'),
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
        title: const Text('Recovery Key'),
        content: TextField(
          controller: controller,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'Enter 24 words separated by spaces',
            labelText: 'Recovery Phrase',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _tryUnlock(recovery: controller.text);
            },
            child: const Text('Unlock'),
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
                Text('Sync Status', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                _SyncStatusChip(status: status, conflicts: conflicts, pending: pending),
              ],
            ),
            const SizedBox(height: 12),
            status.when(
              data: (stats) => _buildStats(context, stats),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Text('Error: $e', style: TextStyle(color: scheme.error)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStats(BuildContext context, SyncStats? stats) {
    if (stats == null) {
      return const Text('No sync yet. Tap "Sync now" to start.');
    }
    final at = stats.at.toLocal();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Last sync: ${_fmt(at)}'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          children: [
            _Stat('Sent', stats.pushed),
            _Stat('Received', stats.applied),
            _Stat('Conflicts', stats.conflicts),
            _Stat('Skipped', stats.skipped),
            if (stats.failed > 0) _Stat('Failed', stats.failed, isError: true),
          ],
        ),
        if (stats.error != null) ...[
          const SizedBox(height: 8),
          Text(stats.error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ],
    );
  }

  String _fmt(DateTime dt) => '${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final bool isError;
  const _Stat(this.label, this.value, {this.isError = false});

  @override
  Widget build(BuildContext context) {
    final color = isError ? Theme.of(context).colorScheme.error : Theme.of(context).colorScheme.primary;
    return Column(
      children: [
        Text('$value', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _SyncStatusChip extends StatelessWidget {
  final AsyncValue<SyncStats?> status;
  final AsyncValue<int> conflicts;
  final AsyncValue<int> pending;
  const _SyncStatusChip({required this.status, required this.conflicts, required this.pending});

  @override
  Widget build(BuildContext context) {
    return status.when(
      data: (stats) {
        if (stats == null) return const _ChipLabel('Not synced', Icons.cloud_off);
        if (stats.failed > 0) return const _ChipLabel('Failed', Icons.error, color: Colors.red);
        if (stats.conflicts > 0) return const _ChipLabel('Conflicts', Icons.warning_amber, color: Colors.orange);
        if (stats.pulled > 0 || stats.pushed > 0) return const _ChipLabel('Synced', Icons.cloud_done, color: Colors.green);
        return const _ChipLabel('Idle', Icons.cloud_queue);
      },
      loading: () => const _ChipLabel('Loading...', Icons.hourglass_empty),
      error: (_, _) => const _ChipLabel('Error', Icons.error, color: Colors.red),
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
            Text('Actions', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  icon: const Icon(Icons.sync),
                  label: const Text('Sync Now'),
                  onPressed: onSync,
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Change Sync Folder'),
                  onPressed: () => _pickFolder(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Sync folder: ${service.folder ?? 'Default (Documents/sync/remote)'}',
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
        dialogTitle: 'Choose sync folder',
      );
      if (uri != null && context.mounted) {
        final path = uri.toFilePath();
        await service.setFolder(path);
        if (context.mounted) {
          showSnack(
            ScaffoldMessenger.of(context),
            snack('Sync folder set to $path'),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        showSnack(
          ScaffoldMessenger.of(context),
          snack('Could not pick folder: $e'),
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
                Text('Snapshots', style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Create'),
                  onPressed: () => _createSnapshot(context),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Automatic: daily (7 kept), weekly on Monday (4 kept), monthly on 1st (6 kept). Manual snapshots never auto-delete.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<SyncSnapshot>>(
              future: service.snapshots().then((s) => s.list()),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data ?? [];
                if (list.isEmpty) return const Text('No snapshots yet.');
                return Column(
                  children: list.map((s) => _SnapshotTile(snapshot: s, service: service)).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _createSnapshot(BuildContext context) async {
    try {
      final s = await service.createSnapshot(label: 'Manual');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Snapshot created: ${s.fileName}')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed: $e')),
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
    return ListTile(
      leading: Icon(_kindIcon(kind), color: Theme.of(context).colorScheme.primary),
      title: Text('${kind.label} - ${_fmt(created)}'),
      subtitle: Text('${_fmtBytes(snapshot.byteSize)} • ${snapshot.transactionCount} transactions'),
      trailing: PopupMenuButton<String>(
        onSelected: (v) => _onAction(v, context),
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'restore', child: Text('Restore')),
          const PopupMenuItem(value: 'export', child: Text('Export file')),
          const PopupMenuItem(value: 'delete', child: Text('Delete')),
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

  String _fmt(DateTime dt) => '${dt.day}/${dt.month}/${dt.year} ${dt.hour}:${dt.minute.toString().padLeft(2, '0')}';

  String _fmtBytes(int b) {
    if (b < 1024) return '$b B';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
    return '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _onAction(String action, BuildContext context) async {
    try {
      switch (action) {
        case 'restore':
          await service.restoreSnapshot(snapshot);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Restored from snapshot')),
          );
          break;
        case 'export':
          final bytes = await service.exportSnapshot(snapshot);
          final fileName = snapshot.fileName;
          try {
            await FilePicker.saveFile(dialogTitle: 'Save snapshot', fileName: fileName, bytes: bytes);
            if (!context.mounted) return;
            showSnack(
              ScaffoldMessenger.of(context),
              snack('Snapshot exported'),
            );
          } catch (_) {
            if (!context.mounted) return;
            showSnack(
              ScaffoldMessenger.of(context),
              snack('Export cancelled'),
            );
          }
          break;
        case 'delete':
          final ok = await _confirmDelete(context);
          if (ok && context.mounted) {
            await service.deleteSnapshot(snapshot.id);
            showSnack(
              ScaffoldMessenger.of(context),
              snack('Snapshot deleted'),
            );
          }
          break;
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e')),
      );
    }
  }

  Future<bool> _confirmDelete(BuildContext context) async {
    return await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete snapshot?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ?? false;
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
            Text('Devices', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            const Text(
              'Revoke a device to stop it from syncing. Its data stays on that device but will no longer merge.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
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
                  children: list.map((d) => _DeviceTile(device: d, service: service)).toList(),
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
      leading: CircleAvatar(child: Text(device.platform.isNotEmpty ? device.platform[0] : '?')),
      title: Text('${device.name}${isThis ? ' (this device)' : ''}'),
      subtitle: Text('Last seen: ${_fmt(device.lastSeenAtMs)}'),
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
        title: Text('Revoke "${device.name}"?'),
        content: const Text('This device will no longer be able to sync. Its local data is not affected.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await service.revokeDevice(device.deviceId);
      if (context.mounted) {
        showSnack(
          ScaffoldMessenger.of(context),
          snack('Device revoked'),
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
            Text('Security', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.lock_reset),
                  label: const Text('Change Passphrase'),
                  onPressed: () => _changePassphrase(context),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.key),
                  label: const Text('New Recovery Key'),
                  onPressed: () => _newRecoveryKey(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'Your passphrase unlocks the vault. The 24-word recovery key can restore everything '
              'if you forget the passphrase or reinstall the app. Store it securely offline.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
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
        title: const Text('Change Passphrase'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: current,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Current passphrase'),
                validator: (v) => v == null || v.length < 8 ? 'At least 8 chars' : null,
              ),
              TextFormField(
                controller: next,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'New passphrase'),
                validator: (v) => v == null || v.length < 8 ? 'At least 8 chars' : null,
              ),
              TextFormField(
                controller: confirm,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm new passphrase'),
                validator: (v) => v != next.text ? 'Must match' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (formKey.currentState?.validate() != true) return;
              Navigator.pop(context);
              try {
                await service.changePassphrase(current.text, next.text);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Passphrase changed')),
                );
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Failed: $e')),
                );
              }
            },
            child: const Text('Change'),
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
          title: const Text('New Recovery Key — Save This!'),
          content: SelectableText(phrase),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('I have saved it'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed: $e')),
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
                Text('Danger Zone', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: scheme.error)),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'These actions are irreversible. Cloud data deletion removes encrypted blobs from the sync folder. '
              'Account deletion also wipes the local vault and can optionally erase all local financial data.',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.cloud_off),
                  label: const Text('Delete Cloud Data'),
                  style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
                  onPressed: () => _deleteCloudData(context),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.delete_forever),
                  label: const Text('Delete Account (DPDP)'),
                  style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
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
    final ok = await _doubleConfirm(context, 'Delete Cloud Data', 
      'This removes ALL encrypted sync data from the sync folder. Your local financial data is NOT affected. '
      'Sync will be disabled. You can re-enable it later by setting up a new vault.',
    );
    if (ok && context.mounted) {
      await service.deleteCloudData();
      showSnack(
        ScaffoldMessenger.of(context),
        snack('Cloud data deleted. Sync disabled.'),
      );
    }
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final wipeLocal = await _doubleConfirm(context, 'Delete Account (DPDP)',
      'This deletes cloud data AND the local sync vault. Optionally, it can also erase ALL local financial data '
      '(transactions, accounts, loans, assets, etc.). This is a DPDP Act "right to be forgotten" operation.',
    );
    if (wipeLocal != true || !context.mounted) return;

    final wipeAll = await _doubleConfirm(context, 'Also wipe local financial data?',
      'If you confirm, EVERYTHING on this device will be erased: transactions, accounts, loans, assets, goals, etc. '
      'This cannot be undone. Choose "No" to keep local data but remove sync/account only.',
    );

    if (!context.mounted) return;
    await service.deleteAccount(wipeLocal: wipeAll);
    if (!context.mounted) return;
    showSnack(
      ScaffoldMessenger.of(context),
      snack(wipeAll ? 'Account deleted. All data erased.' : 'Account deleted. Local data kept.'),
    );
  }

  Future<bool> _doubleConfirm(BuildContext context, String title, String message) async {
    final first = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (first != true) return false;

    final second = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Are you absolutely sure?'),
        content: Text('$message\n\nType "DELETE" to confirm.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('DELETE'),
          ),
        ],
      ),
    );
    return second == true;
  }
}
