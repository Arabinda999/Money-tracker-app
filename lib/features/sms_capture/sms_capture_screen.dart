import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/theme/app_theme.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../domain/models/enums.dart';
import '../quick_entry/quick_entry_providers.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../settings/theme_controller.dart';
import 'sms_capture_providers.dart';
import 'sms_parser.dart' show SmsCandidate;
import 'sms_reader.dart';
import 'sms_sender.dart';
import 'sms_sender_allow_list.dart';
import 'transaction_text_import.dart';

/// Review queue for transactions found in bank / UPI SMS.
///
/// The scanner is deliberately **read-only and confirm-first**:
/// 1. Android permission is requested only when this screen is opened.
/// 2. Messages are read locally and parsed by a pure-Dart parser.
/// 3. Nothing is written to the database until the user taps **Add** on a
///    candidate, which opens the normal Quick Entry sheet pre-filled.
class SmsCaptureScreen extends ConsumerStatefulWidget {
  const SmsCaptureScreen({super.key});

  @override
  ConsumerState<SmsCaptureScreen> createState() => _SmsCaptureScreenState();
}

class _SmsCaptureScreenState extends ConsumerState<SmsCaptureScreen> {
  bool _booting = true;
  bool _loading = false;
  bool _requesting = false;
  bool _supported = true;
  bool _hasPermission = false;

  /// False in the Play Store flavor, which ships without SMS permissions.
  /// The screen then offers paste/share import instead of a dead prompt.
  bool _inboxAvailable = true;
  String? _error;
  int _days = 30;
  List<SmsCandidate> _candidates = const [];

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final reader = ref.read(smsReaderProvider);
    if (!reader.isSupported) {
      if (!mounted) return;
      setState(() {
        _booting = false;
        _supported = false;
      });
      return;
    }

    // Drafts already cached on-device are reviewable even if access was
    // revoked; show them immediately, then refresh when permission allows.
    final cached = await ref.read(smsScanServiceProvider).loadPending();
    if (!mounted) return;
    if (cached.isNotEmpty) {
      setState(() {
        _candidates = cached;
        _booting = false;
      });
    }

    // The Play build declares no SMS permissions at all, so inbox scanning is
    // impossible by policy. Show the paste/share import instead.
    final inboxAvailable = await reader.hasInboxCapability();
    if (!mounted) return;
    if (!inboxAvailable) {
      setState(() {
        _inboxAvailable = false;
        _booting = false;
      });
      return;
    }

    final granted = await reader.hasPermission();
    if (!mounted) return;
    setState(() => _hasPermission = granted);
    if (!granted) {
      if (cached.isEmpty) setState(() => _booting = false);
      return;
    }
    await _scan();
  }

  Future<void> _paste() async {
    final candidate = await showTransactionTextImport(context);
    if (candidate != null) await _add(candidate);
  }

  Future<void> _requestAccess() async {
    setState(() {
      _requesting = true;
      _error = null;
    });
    final granted = await ref.read(smsReaderProvider).requestPermission();
    if (!mounted) return;
    setState(() {
      _requesting = false;
      _hasPermission = granted;
    });
    if (granted) {
      await _scan();
    } else {
      setState(() {
        _booting = false;
        _error = 'SMS access was not granted.';
      });
    }
  }

  Future<void> _scan() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final service = ref.read(smsScanServiceProvider);
      final parsed = await service.scan(days: _days);
      // Keep the queue durable so auto-scan results and a manual refresh agree.
      await service.saveDrafts(parsed);
      if (!mounted) return;
      setState(() {
        _candidates = parsed;
        _loading = false;
        _booting = false;
      });
      ref.invalidate(smsAutoScanProvider);
    } on SmsReadException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _booting = false;
        if (e.code == 'permission_denied') _hasPermission = false;
        _error = _friendlyError(e);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _booting = false;
        _error = 'Could not read SMS: $e';
      });
    }
  }

  static String _friendlyError(SmsReadException e) {
    return switch (e.code) {
      'permission_denied' =>
        'SMS access is not allowed. Grant it to scan payment messages.',
      'unsupported' => 'SMS capture is not available in this build.',
      _ => 'Could not read SMS (${e.code}).',
    };
  }

  Future<void> _add(SmsCandidate candidate) async {
    // Learn from corrections: reuse the existing merchant-learning store so
    // the next draft from the same merchant is auto-categorized.
    int? suggested;
    if (candidate.merchant != null) {
      final learned = ref.read(merchantLearningProvider).read();
      final key = candidate.merchant!.toLowerCase();
      final counts = learned[key];
      if (counts != null && counts.isNotEmpty) {
        suggested = counts.entries
            .reduce((a, b) => a.value >= b.value ? a : b)
            .key;
      }
    }
    await QuickEntrySheet.show(
      context,
      prefill: QuickEntryPrefill(
        amountMinor: candidate.amountMinor,
        kind: candidate.kind,
        note: candidate.note,
        date: candidate.receivedAt,
        source: DataSource.sms,
        suggestedCategoryId: suggested,
      ),
      onSaved: () async {
        await ref.read(smsScanServiceProvider).markHandled(candidate.messageId);
        if (!mounted) return;
        setState(() {
          _candidates = [
            for (final c in _candidates)
              if (c.messageId != candidate.messageId) c,
          ];
        });
        ref.invalidate(smsAutoScanProvider);
      },
    );
  }

  Future<void> _dismiss(SmsCandidate candidate) async {
    await ref.read(smsScanServiceProvider).markHandled(candidate.messageId);
    if (!mounted) return;
    setState(() {
      _candidates = [
        for (final c in _candidates)
          if (c.messageId != candidate.messageId) c,
      ];
    });
    ref.invalidate(smsAutoScanProvider);
    showSnack(ScaffoldMessenger.of(context), snack('Message dismissed'));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.of(context).smsCaptureTitle),
        actions: [
          if (_supported)
            IconButton(
              tooltip: 'Paste a payment message',
              onPressed: _paste,
              icon: const Icon(Icons.content_paste_go_rounded),
            ),
          if (_supported && _inboxAvailable && _hasPermission) ...[
            PopupMenuButton<int>(
              tooltip: 'Scan window',
              initialValue: _days,
              onSelected: (value) {
                if (value == _days) return;
                setState(() => _days = value);
                _scan();
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 7,
                  child: Text(AppStrings.of(context).smsDays7),
                ),
                PopupMenuItem(
                  value: 30,
                  child: Text(AppStrings.of(context).smsDays30),
                ),
                PopupMenuItem(
                  value: 90,
                  child: Text(AppStrings.of(context).smsDays90),
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Center(
                  child: Text(
                    '${_days}d',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Scan again',
              onPressed: _loading ? null : _scan,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded),
            ),
          ],
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_booting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!_supported) {
      return EmptyState(
        emoji: '📱',
        title: AppStrings.of(context).smsAccessIsOff,
        message: AppStrings.of(context).smsPermissionRequired,
      );
    }
    if (!_inboxAvailable) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _PasteOnlyCard(onPaste: _paste),
          if (_candidates.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final candidate in _candidates)
              _CandidateCard(
                candidate: candidate,
                onAdd: () => _add(candidate),
                onDismiss: () => _dismiss(candidate),
              ),
          ],
        ],
      );
    }
    if (!_hasPermission && _candidates.isEmpty) {
      return _PermissionView(
        requesting: _requesting,
        error: _error,
        onAllow: _requestAccess,
        onPaste: _paste,
      );
    }
    if (_error != null && _candidates.isEmpty) {
      return EmptyState(
        emoji: '🔒',
        title: AppStrings.of(context).smsReadOnly,
        message: AppStrings.of(context).smsOnPhone,
        action: FilledButton.icon(
          onPressed: _scan,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(AppStrings.of(context).smsTryAgain),
        ),
      );
    }
    if (_loading && _candidates.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_candidates.isEmpty) {
      return EmptyState(
        emoji: '✅',
        title: 'All caught up',
        message: 'No new bank or UPI payment messages in the last $_days days.',
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            OutlinedButton.icon(
              onPressed: _scan,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Scan again'),
            ),
            TextButton.icon(
              onPressed: _paste,
              icon: const Icon(Icons.content_paste_go_rounded),
              label: Text(AppStrings.of(context).smsPasteInstead),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _scan,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!_hasPermission) _AccessOffCard(onAllow: _requestAccess),
          if (!_hasPermission) const SizedBox(height: 10),
          _PrivacyBanner(count: _candidates.length, days: _days),
          const SizedBox(height: 12),
          for (final candidate in _candidates)
            _CandidateCard(
              candidate: candidate,
              onAdd: () => _add(candidate),
              onDismiss: () => _dismiss(candidate),
            ),
        ],
      ),
    );
  }
}

/// Shown in the Play Store flavor: no inbox permission exists, so the user
/// brings in a message by pasting or sharing it.
class _PasteOnlyCard extends StatelessWidget {
  final Future<void> Function() onPaste;
  const _PasteOnlyCard({required this.onPaste});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.content_paste_go_rounded,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Import a payment message',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Copy a bank or UPI message, then paste it here — or share it '
              'from Messages or WhatsApp straight to Dhan Diary. The app reads '
              'only the message you choose, parses it on this phone, and asks '
              'you to confirm before saving.',
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onPaste,
              icon: const Icon(Icons.content_paste_go_rounded),
              label: const Text('Paste a message'),
            ),
            const SizedBox(height: 6),
            Text(
              'No SMS permission is requested in this build.',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccessOffCard extends StatelessWidget {
  final Future<void> Function() onAllow;
  const _AccessOffCard({required this.onAllow});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
        child: Row(
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'SMS access is off. These saved drafts are still on this phone.',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.35,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            TextButton(onPressed: onAllow, child: const Text('Allow')),
          ],
        ),
      ),
    );
  }
}

class _PrivacyBanner extends StatelessWidget {
  final int count;
  final int days;
  const _PrivacyBanner({required this.count, required this.days});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.shield_outlined,
                size: 20,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$count payment message${count == 1 ? '' : 's'} found',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Last $days days · parsed & saved on-device · nothing uploaded',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionView extends StatelessWidget {
  final bool requesting;
  final String? error;
  final Future<void> Function() onAllow;
  final Future<void> Function() onPaste;
  const _PermissionView({
    required this.requesting,
    required this.error,
    required this.onAllow,
    required this.onPaste,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      children: [
        Center(
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Text('💬', style: TextStyle(fontSize: 36)),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          AppStrings.of(context).smsBullet1,
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          AppStrings.of(context).smsBullet2,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 20),
        _Bullet(
          icon: Icons.visibility_outlined,
          text: 'Read-only access — messages are never sent or changed.',
        ),
        const SizedBox(height: 10),
        _Bullet(
          icon: Icons.phone_android_rounded,
          text: AppStrings.of(context).smsBullet3,
        ),
        const SizedBox(height: 10),
        _Bullet(
          icon: Icons.check_circle_outline_rounded,
          text: AppStrings.of(context).smsBullet4,
        ),
        const SizedBox(height: 10),
        _Bullet(
          icon: Icons.alt_route_rounded,
          text: AppStrings.of(context).smsOptionalManual,
        ),
        if (error != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '$error\n\nIf you blocked the permission earlier, enable SMS for '
              'Dhan Diary in Android Settings → Apps → Permissions.',
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.danger,
                height: 1.4,
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: requesting ? null : onAllow,
          icon: requesting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sms_outlined),
          label: Text(requesting ? 'Requesting…' : 'Allow SMS access'),
        ),
        const SizedBox(height: 10),
        Text(
          'You can revoke access at any time in Android settings.',
          textAlign: TextAlign.center,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5),
        ),
        const SizedBox(height: 16),
        TextButton.icon(
          onPressed: onPaste,
          icon: const Icon(Icons.content_paste_go_rounded),
          label: const Text('Paste a message instead'),
        ),
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  final IconData icon;
  final String text;
  _Bullet({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12.5, height: 1.4),
          ),
        ),
      ],
    );
  }
}

class _CandidateCard extends ConsumerWidget {
  final SmsCandidate candidate;
  final VoidCallback onAdd;
  final VoidCallback onDismiss;
  const _CandidateCard({
    required this.candidate,
    required this.onAdd,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final isExpense = candidate.isExpense;
    final accent = isExpense ? scheme.primary : AppColors.success;
    final preview = privacy
        ? _maskAmounts(candidate.rawBody)
        : candidate.rawBody;
    final allowList = ref.watch(smsSenderAllowListProvider);
    final userAction = allowList.actionFor(
      SmsSenderClassifier.normalize(candidate.sender),
    );
    final bool isAllowed = userAction == SmsSenderAction.allow;
    final bool isBlocked = userAction == SmsSenderAction.block;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    isExpense
                        ? Icons.arrow_upward_rounded
                        : Icons.arrow_downward_rounded,
                    size: 20,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        candidate.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AppDate.fmtDate(candidate.receivedAt)} · '
                        '${candidate.sender}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    AmountText(
                      isExpense
                          ? -candidate.amountMinor
                          : candidate.amountMinor,
                      withSign: true,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: isExpense ? scheme.onSurface : AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isExpense ? 'Spent' : 'Received',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              preview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
                height: 1.35,
              ),
            ),
            if (!candidate.senderVerified) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Sender not recognised — please verify this message.',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            // Sender allow/block actions for unverified senders
            if (!candidate.senderVerified) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!isAllowed)
                    OutlinedButton.icon(
                      onPressed: () async {
                        await allowList.setAction(
                          candidate.sender,
                          SmsSenderAction.allow,
                        );
                        if (!context.mounted) return;
                        showSnack(
                          ScaffoldMessenger.of(context),
                          snack(
                            'Sender trusted. Future messages will be verified.',
                          ),
                        );
                        // Refresh the badge/candidate list
                        ref.invalidate(smsAutoScanProvider);
                        ref.invalidate(smsBackgroundCaptureProvider);
                      },
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      label: const Text('Trust sender'),
                    ),
                  if (isAllowed) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await allowList.clearAction(candidate.sender);
                        if (!context.mounted) return;
                        showSnack(
                          ScaffoldMessenger.of(context),
                          snack('Sender trust removed.'),
                        );
                        ref.invalidate(smsAutoScanProvider);
                        ref.invalidate(smsBackgroundCaptureProvider);
                      },
                      icon: const Icon(Icons.block_outlined, size: 16),
                      label: const Text('Remove trust'),
                    ),
                  ],
                  if (!isBlocked) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await allowList.setAction(
                          candidate.sender,
                          SmsSenderAction.block,
                        );
                        if (!context.mounted) return;
                        showSnack(
                          ScaffoldMessenger.of(context),
                          snack(
                            'Sender blocked. Future messages will be ignored.',
                          ),
                        );
                        // Remove this candidate from the queue
                        onDismiss();
                        ref.invalidate(smsAutoScanProvider);
                        ref.invalidate(smsBackgroundCaptureProvider);
                      },
                      icon: const Icon(Icons.block_outlined, size: 16),
                      label: const Text('Block sender'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: scheme.error,
                        side: BorderSide(color: scheme.error),
                      ),
                    ),
                  ],
                  if (isBlocked) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await allowList.clearAction(candidate.sender);
                        if (!context.mounted) return;
                        showSnack(
                          ScaffoldMessenger.of(context),
                          snack('Sender unblocked.'),
                        );
                        ref.invalidate(smsAutoScanProvider);
                        ref.invalidate(smsBackgroundCaptureProvider);
                      },
                      icon: const Icon(
                        Icons.check_circle_outline_rounded,
                        size: 16,
                      ),
                      label: const Text('Unblock sender'),
                    ),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 4),
            Row(
              children: [
                TextButton.icon(
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close_rounded, size: 17),
                  label: const Text('Dismiss'),
                ),
                const Spacer(),
                FilledButton.tonalIcon(
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Privacy mode must not leak amounts through the raw SMS preview.
  static String _maskAmounts(String body) => body.replaceAll(
    RegExp(
      r'(?:₹|rs\.?|inr)\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?',
      caseSensitive: false,
    ),
    '₹••••',
  );
}

