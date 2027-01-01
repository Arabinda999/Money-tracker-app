import 'dart:typed_data';

import 'package:drift/drift.dart' as drift;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/entity_badge.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/bill_split_repository.dart';
import '../../domain/models/enums.dart';
import 'bill_split_providers.dart';
import 'share_file_codec.dart';

/// Shared-expense ledger: splits list, settle-up sheet, and encrypted
/// `.dhanShare` export/import. Everything stays on-device.
class BillSplitScreen extends ConsumerWidget {
  const BillSplitScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final async = ref.watch(billSplitsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(t.text('splitBillsTitle')),
        actions: [
          IconButton(
            tooltip: t.text('sharedExpenseImport'),
            onPressed: () => _importSharedExpense(context, ref),
            icon: const Icon(Icons.file_download_outlined),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(t.format('splitLoadError', {'error': '$e'})),
          ),
        ),
        data: (rows) => rows.isEmpty
            ? EmptyState(
                emoji: '🧾',
                title: t.text('splitEmptyTitle'),
                message: t.text('splitEmptyMessage'),
                action: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _openSheet(context, ref),
                      icon: const Icon(Icons.add),
                      label: Text(t.text('splitCreateFirst')),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () => _importSharedExpense(context, ref),
                      icon: const Icon(Icons.file_download_outlined, size: 18),
                      label: Text(t.text('sharedExpenseImport')),
                    ),
                  ],
                ),
              )
            : _BillSplitsBody(rows: rows),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(context, ref),
        icon: const Icon(Icons.add),
        label: Text(t.text('splitNew')),
      ),
    );
  }
}

Future<void> _openSheet(
  BuildContext context,
  WidgetRef ref, {
  BillSplit? editing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => _SplitSheet(editing: editing),
  );
}

Future<void> _openDetail(BuildContext context, WidgetRef ref, BillSplit split) {
  final parentContext = context;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (sheetContext) => _SplitDetailSheet(
      splitId: split.id,
      onEdit: () {
        Navigator.of(sheetContext).pop();
        Future<void>.microtask(() {
          if (parentContext.mounted) {
            _openSheet(parentContext, ref, editing: split);
          }
        });
      },
    ),
  );
}

class _BillSplitsBody extends ConsumerWidget {
  final List<BillSplit> rows;
  const _BillSplitsBody({required this.rows});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        SectionHeader(
          t.text('splitYourSplits'),
          trailing: TextButton.icon(
            onPressed: () => _openSheet(context, ref),
            icon: const Icon(Icons.add, size: 17),
            label: Text(
              t.text('add'),
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        for (final r in rows)
          _SplitTile(split: r, onTap: () => _openDetail(context, ref, r)),
      ],
    );
  }
}

class _SplitTile extends ConsumerWidget {
  final BillSplit split;
  final VoidCallback onTap;
  const _SplitTile({required this.split, required this.onTap});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final membersAsync = ref.watch(billSplitMembersProvider(split.id));

    Widget leading() => Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.receipt_long_rounded,
        size: 22,
        color: scheme.onPrimaryContainer,
      ),
    );

    return membersAsync.when(
      data: (members) {
        final paidCount = members.where((m) => m.isPaid).length;
        final totalMembers = members.length;
        final allSettled = totalMembers > 0 && paidCount == totalMembers;
        final pending = members
            .where((m) => !m.isPaid)
            .fold<int>(0, (sum, m) => sum + m.shareMinor);

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: onTap,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 8,
            ),
            leading: leading(),
            title: Text(
              split.title,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(
                  '${t.format('splitPaidOfTotal', {'paid': '$paidCount', 'total': '$totalMembers'})}  •  ${AppDate.fmtDate(AppDate.parseKey(split.dateKey))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                  ),
                ),
                const SizedBox(height: 3),
                if (allSettled)
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle,
                        size: 14,
                        color: AppColors.success,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          t.text('sharedExpenseAllSettled'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.success,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (pending > 0)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Text(
                        '${t.text('sharedExpenseNetOwed')}:',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                      AmountText(
                        pending,
                        style: const TextStyle(
                          color: AppColors.warning,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                if (totalMembers > 0 && paidCount < totalMembers) ...[
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: totalMembers > 0 ? paidCount / totalMembers : 0,
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(2),
                    backgroundColor: scheme.surfaceContainerHighest,
                    color: allSettled ? AppColors.success : scheme.primary,
                  ),
                ],
              ],
            ),
            trailing: AmountText(
              split.totalMinor,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14.5,
              ),
            ),
          ),
        );
      },
      loading: () => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 8,
          ),
          leading: leading(),
          title: Text(
            split.title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
          subtitle: const SizedBox(
            height: 16,
            child: LinearProgressIndicator(),
          ),
        ),
      ),
      error: (_, _) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 8,
          ),
          leading: leading(),
          title: Text(
            split.title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
          subtitle: Text(
            t.text('splitMembersLoadError'),
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5),
          ),
        ),
      ),
    );
  }
}

class _SplitDetailSheet extends ConsumerWidget {
  final int splitId;
  final VoidCallback onEdit;
  const _SplitDetailSheet({required this.splitId, required this.onEdit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final splitAsync = ref.watch(billSplitByIdProvider(splitId));
    final membersAsync = ref.watch(billSplitMembersProvider(splitId));
    final split = splitAsync.asData?.value;
    final members = membersAsync.asData?.value;

    if (splitAsync.isLoading || membersAsync.isLoading) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (split == null || members == null) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t.text('splitMembersLoadError')),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(t.text('close')),
              ),
            ],
          ),
        ),
      );
    }

    final paidCount = members.where((m) => m.isPaid).length;
    final pending = members
        .where((m) => !m.isPaid)
        .fold<int>(0, (sum, m) => sum + m.shareMinor);
    final allSettled = members.isNotEmpty && paidCount == members.length;
    final repo = ref.read(billSplitRepoProvider);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    split.title,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t.text('close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            Text(
              '${AppDate.fmtDate(AppDate.parseKey(split.dateKey))}  •  ${t.format('splitPaidOfTotal', {'paid': '$paidCount', 'total': '${members.length}'})}',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  t.text('sharedExpenseTotal'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                AmountText(
                  split.totalMinor,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            if (split.note != null && split.note!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                split.note!,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: allSettled
                    ? AppColors.success.withValues(alpha: 0.12)
                    : AppColors.warning.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    allSettled
                        ? Icons.check_circle_rounded
                        : Icons.pending_actions_rounded,
                    color: allSettled ? AppColors.success : AppColors.warning,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          allSettled
                              ? t.text('sharedExpenseAllSettled')
                              : t.text('sharedExpenseNetOwed'),
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (!allSettled)
                          AmountText(
                            pending,
                            style: const TextStyle(
                              color: AppColors.warning,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  t.text('sharedExpenseMembers'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  t.text('sharedExpenseSettleUp'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (members.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  t.text('sharedExpenseNoMembers'),
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              )
            else
              for (final m in members)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: CheckboxListTile(
                    value: m.isPaid,
                    onChanged: (v) async {
                      await repo.setMemberSettled(m.id, v ?? false);
                    },
                    controlAffinity: ListTileControlAffinity.trailing,
                    title: Text(
                      m.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 2,
                      children: [
                        Text(
                          '${t.text('sharedExpenseShare')}:',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        AmountText(
                          m.shareMinor,
                          style: const TextStyle(fontSize: 12),
                        ),
                        Text(
                          '•',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        if (m.isPaid)
                          Text(
                            t.text('sharedExpenseSettled'),
                            style: const TextStyle(
                              color: AppColors.success,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          )
                        else ...[
                          Text(
                            t.text('sharedExpenseOwes'),
                            style: const TextStyle(
                              color: AppColors.warning,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          AmountText(
                            m.netOwedMinor < 0 ? -m.netOwedMinor : m.shareMinor,
                            style: const TextStyle(
                              color: AppColors.warning,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: !allSettled
                  ? () async {
                      await repo.settleAll(split.id);
                      if (context.mounted) {
                        showSnack(
                          ScaffoldMessenger.of(context),
                          snack(t.text('sharedExpenseAllSettled')),
                        );
                      }
                    }
                  : null,
              icon: const Icon(Icons.done_all_rounded),
              label: Text(t.text('sharedExpenseSettleAll')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => _exportSharedExpense(context, ref, split),
              icon: const Icon(Icons.ios_share_rounded),
              label: Text(t.text('sharedExpenseExport')),
            ),
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: Text(t.text('sharedExpenseEdit')),
            ),
          ],
        ),
      ),
    );
  }
}

Future<String?> _askPassphrase(
  BuildContext context, {
  required String title,
  required bool confirm,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PassphraseDialog(title: title, confirm: confirm),
  );
}

class _PassphraseDialog extends StatefulWidget {
  final String title;
  final bool confirm;
  const _PassphraseDialog({required this.title, required this.confirm});

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _pass.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _submit() {
    final t = AppStrings.of(context);
    final pass = _pass.text;
    if (pass.isEmpty) {
      setState(() => _error = t.text('sharedExpensePassphraseRequired'));
      return;
    }
    if (widget.confirm && pass.length < ShareFileCodec.minPassphraseLength) {
      setState(() => _error = t.text('sharedExpensePassphraseShort'));
      return;
    }
    if (widget.confirm && pass != _confirm.text) {
      setState(() => _error = t.text('sharedExpensePassphraseMismatch'));
      return;
    }
    Navigator.of(context).pop(pass);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.confirm) ...[
              Text(
                t.text('sharedExpensePassphraseHint'),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 10),
            ],
            TextField(
              controller: _pass,
              obscureText: _obscure,
              autofocus: true,
              textInputAction: widget.confirm
                  ? TextInputAction.next
                  : TextInputAction.done,
              onSubmitted: widget.confirm ? null : (_) => _submit(),
              decoration: InputDecoration(
                labelText: t.text('sharedExpensePassphrase'),
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: t.text('sharedExpensePassphrase'),
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
                errorText: _error,
              ),
            ),
            if (widget.confirm) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _confirm,
                obscureText: _obscure,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: t.text('sharedExpenseReenterPassphrase'),
                  prefixIcon: const Icon(Icons.lock_outline),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.text('cancel')),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(
            t.text(
              widget.confirm ? 'sharedExpenseExport' : 'sharedExpenseImport',
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> _exportSharedExpense(
  BuildContext context,
  WidgetRef ref,
  BillSplit split,
) async {
  final t = AppStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final pass = await _askPassphrase(
    context,
    title: t.text('sharedExpenseExport'),
    confirm: true,
  );
  if (pass == null || !context.mounted) return;

  try {
    final bytes = await ref
        .read(billSplitRepoProvider)
        .exportSharedBytes(splitId: split.id, passphrase: pass);
    if (!context.mounted) return;
    final slug = split.title
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    final fileName =
        'DhanDiary-shared-${slug.isEmpty ? 'split' : slug}-${split.dateKey}.dhanShare';
    final uri = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'application/octet-stream',
      dialogTitle: t.text('sharedExpenseExport'),
    );
    if (!context.mounted) return;
    if (uri == null) return;
    showSnack(messenger, snack(t.text('sharedExpenseExportSuccess')));
  } on ShareFileException catch (e) {
    if (context.mounted) {
      showSnack(
        messenger,
        snack(
          '${t.text('sharedExpenseExportError')}: ${e.message}',
          duration: const Duration(seconds: 6),
        ),
      );
    }
  } catch (e) {
    if (context.mounted) {
      showSnack(
        messenger,
        snack(
          '${t.text('sharedExpenseExportError')}: $e',
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }
}

Future<void> _importSharedExpense(BuildContext context, WidgetRef ref) async {
  final t = AppStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final List<PlatformFile> files;
  try {
    files = await FilePicker.pickFiles(
      dialogTitle: t.text('sharedExpenseImport'),
    );
  } catch (e) {
    if (context.mounted) {
      showSnack(
        messenger,
        snack(
          '${t.text('sharedExpenseImportError')}: $e',
          duration: const Duration(seconds: 6),
        ),
      );
    }
    return;
  }
  if (files.isEmpty || !context.mounted) return;

  final file = files.single;
  if (!file.name.toLowerCase().endsWith('.dhanshare')) {
    showSnack(
      messenger,
      snack(
        t.text('sharedExpenseImportInvalid'),
        duration: const Duration(seconds: 6),
      ),
    );
    return;
  }

  final Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } catch (e) {
    if (context.mounted) {
      showSnack(
        messenger,
        snack(
          '${t.text('sharedExpenseImportError')}: $e',
          duration: const Duration(seconds: 6),
        ),
      );
    }
    return;
  }
  if (!context.mounted) return;

  final pass = await _askPassphrase(
    context,
    title: t.text('sharedExpenseImport'),
    confirm: false,
  );
  if (pass == null || !context.mounted) return;

  final result = await ref
      .read(billSplitRepoProvider)
      .importSharedBytes(bytes: bytes, passphrase: pass);
  if (!context.mounted) return;
  if (result.ok) {
    showSnack(
      messenger,
      snack(
        t.format('sharedExpenseImportDone', {
          'added': '${result.added}',
          'merged': '${result.merged}',
        }),
      ),
    );
  } else {
    showSnack(
      messenger,
      snack(
        '${t.text('sharedExpenseImportError')}: ${result.message}',
        duration: const Duration(seconds: 6),
      ),
    );
  }
}

class _SplitSheet extends ConsumerStatefulWidget {
  final BillSplit? editing;
  const _SplitSheet({this.editing});

  @override
  ConsumerState<_SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends ConsumerState<_SplitSheet> {
  late final TextEditingController _titleCtrl;
  late DateTime _date;
  late final TextEditingController _totalCtrl;
  late final TextEditingController _noteCtrl;

  final List<_MemberRow> _members = [];

  int? _payerAccountId;
  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _date = e == null ? DateTime.now() : AppDate.parseKey(e.dateKey);
    _totalCtrl = TextEditingController(
      text: e == null ? '' : Money.inr(e.totalMinor, withSymbol: false),
    );
    _noteCtrl = TextEditingController(text: e?.note ?? '');

    if (e != null) {
      _payerAccountId = e.payerAccountId;
      // Members will be loaded asynchronously
    } else {
      // Add 2 default empty member rows
      _members.add(_MemberRow(name: '', shareMinor: 0));
      _members.add(_MemberRow(name: '', shareMinor: 0));
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _totalCtrl.dispose();
    _noteCtrl.dispose();
    for (final m in _members) {
      m.nameCtrl.dispose();
      m.shareCtrl.dispose();
    }
    super.dispose();
  }

  Future<void> _loadMembers(int splitId) async {
    final members = await ref.read(billSplitRepoProvider).getMembers(splitId);
    if (!mounted) return;
    setState(() {
      _members.clear();
      for (final m in members) {
        _members.add(
          _MemberRow(
            id: m.id,
            name: m.name,
            shareMinor: m.shareMinor,
            isPaid: m.isPaid,
            paidOn: m.paidOn,
          ),
        );
      }
      // Always keep at least one empty row for adding new members
      if (!_members.any((m) => m.name.isEmpty && m.shareMinor == 0)) {
        _members.add(_MemberRow(name: '', shareMinor: 0));
      }
    });
  }

  int get _total => Money.parse(_totalCtrl.text);
  int get _sharesTotal => _members.fold(0, (sum, m) => sum + m.shareMinor);
  bool get _canSave =>
      _titleCtrl.text.trim().isNotEmpty &&
      _total > 0 &&
      _members.length >= 2 &&
      _members.every((m) => m.name.trim().isNotEmpty) &&
      _sharesTotal == _total;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _addMemberRow() {
    setState(() {
      _members.add(_MemberRow(name: '', shareMinor: 0));
    });
  }

  void _removeMemberRow(int index) {
    if (_members.length <= 2) return;
    setState(() {
      _members[index].dispose();
      _members.removeAt(index);
    });
  }

  Future<void> _save() async {
    if (!_canSave) return;

    final t = AppStrings.of(context);
    final repo = ref.read(billSplitRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    final memberCompanions = _members.map((m) {
      return BillSplitMembersCompanion.insert(
        splitId: 0, // will be set in repository
        name: m.name.trim(),
        shareMinor: m.shareMinor,
        isPaid: drift.Value(m.isPaid),
        paidOn: m.paidOn == null
            ? const drift.Value.absent()
            : drift.Value(m.paidOn!),
      );
    }).toList();

    if (_isEdit) {
      final updates = _members.map((m) {
        return BillSplitMemberUpdate(
          id: m.id,
          name: m.name.trim(),
          shareMinor: m.shareMinor,
          isPaid: m.isPaid,
          paidOn: m.paidOn,
        );
      }).toList();

      await repo.update(
        splitId: widget.editing!.id,
        title: _titleCtrl.text.trim(),
        dateKey: AppDate.dateKey(_date),
        totalMinor: _total,
        payerAccountId: _payerAccountId,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        members: updates,
      );
    } else {
      await repo.create(
        title: _titleCtrl.text.trim(),
        dateKey: AppDate.dateKey(_date),
        totalMinor: _total,
        payerAccountId: _payerAccountId,
        note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
        members: memberCompanions,
      );
    }

    if (!mounted) return;
    nav.pop();
    showSnack(
      messenger,
      snack(_isEdit ? t.text('splitUpdated') : t.text('splitCreated')),
    );
  }

  Future<void> _delete() async {
    final e = widget.editing;
    if (e == null) return;
    final t = AppStrings.of(context);
    final repo = ref.read(billSplitRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    final members = await repo.getMembers(e.id);
    await repo.delete(e.id);
    nav.pop();
    showSnack(
      messenger,
      snack(
        t.text('splitDeleted'),
        action: SnackBarAction(
          label: t.text('undo'),
          onPressed: () => repo.restore(e, members),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;

    // Load members if editing
    if (_isEdit && _members.isEmpty && widget.editing != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadMembers(widget.editing!.id);
      });
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEdit ? t.text('splitEditTitle') : t.text('splitNew'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (_isEdit)
                  IconButton(
                    tooltip: t.text('delete'),
                    onPressed: _delete,
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.danger,
                    ),
                  ),
                IconButton(
                  tooltip: t.text('close'),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: t.text('splitTitleLabel'),
                helperText: t.text('splitTitleHelper'),
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.event_outlined, color: scheme.primary),
              title: Text(t.text('splitDateLabel')),
              subtitle: Text(AppDate.fmtDate(_date)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickDate,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _totalCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: t.text('splitTotalLabel'),
                prefixText: 'â‚¹ ',
                helperText: t.text('splitTotalHelper'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            // Payer account selector
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.account_circle_outlined,
                color: scheme.primary,
              ),
              title: Text(t.text('splitPaidByOptional')),
              subtitle: _payerAccountId == null
                  ? Text(t.text('splitSelectPayer'))
                  : Consumer(
                      builder: (context, ref, _) {
                        final accounts =
                            ref.watch(accountsOnceProvider).value ?? [];
                        final acc = accounts.firstWhere(
                          (a) => a.id == _payerAccountId,
                          orElse: () => Account(
                            id: 0,
                            name: t.text('splitUnknownAccount'),
                            type: AccountType.cash,
                            openingBalanceMinor: 0,
                            emoji: '',
                            colorValue: 0,
                            sortOrder: 0,
                            isArchived: false,
                            isDemo: false,
                            createdAt: 0,
                          ),
                        );
                        return Text(acc.name);
                      },
                    ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _pickPayerAccount(),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _noteCtrl,
              decoration: InputDecoration(
                labelText: t.text('notes'),
                helperText: t.text('splitNoteHelper'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  t.text('splitMembers'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _addMemberRow,
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: Text(t.text('add')),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ..._members.asMap().entries.map((e) {
              final idx = e.key;
              final m = e.value;
              return _MemberRowWidget(
                row: m,
                index: idx,
                total: _total,
                onChanged: () => setState(() {}),
                onDelete: _members.length > 2
                    ? () => _removeMemberRow(idx)
                    : null,
              );
            }),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: _sharesTotal == _total && _total > 0
                    ? AppColors.success.withValues(alpha: 0.12)
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Text(
                    t.text('splitSharesTotal'),
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  AmountText(
                    _sharesTotal,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                      color: _sharesTotal == _total && _total > 0
                          ? AppColors.success
                          : scheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _sharesTotal == _total && _total > 0
                        ? t.text('splitBalanced')
                        : t.text('splitMismatch'),
                    style: TextStyle(
                      color: _sharesTotal == _total && _total > 0
                          ? AppColors.success
                          : AppColors.warning,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: Text(
                _isEdit ? t.text('saveChanges') : t.text('splitCreate'),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPayerAccount() async {
    final t = AppStrings.of(context);
    final accounts = await ref.read(accountRepoProvider).accountsOnce();
    if (!mounted) return;
    final selected = await showModalBottomSheet<int?>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(t.text('splitNoneCash')),
              leading: Icon(
                Icons.money_outlined,
                color: _payerAccountId == null
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
              onTap: () => Navigator.pop(context, null),
            ),
            const Divider(height: 1),
            for (final acc in accounts)
              ListTile(
                leading: EntityBadge(
                  emoji: acc.emoji,
                  label: acc.name,
                  colorValue: acc.colorValue,
                  seed: acc.id,
                  size: 36,
                ),
                title: Text(acc.name),
                subtitle: Text(_accountTypeLabel(t, acc.type)),
                trailing: Icon(
                  Icons.radio_button_checked,
                  color: _payerAccountId == acc.id
                      ? Theme.of(context).colorScheme.primary
                      : null,
                ),
                onTap: () => Navigator.pop(context, acc.id),
              ),
          ],
        ),
      ),
    );
    if (selected != null && context.mounted) {
      setState(() => _payerAccountId = selected);
    }
  }
}

String _accountTypeLabel(AppStrings t, AccountType type) => switch (type) {
  AccountType.cash => t.text('accTypeCash'),
  AccountType.bank => t.text('accTypeBank'),
  AccountType.upi => t.text('accTypeUpi'),
  AccountType.wallet => t.text('accTypeWallet'),
  AccountType.card => t.text('accTypeCard'),
  AccountType.other => t.text('accTypeOther'),
};

class _MemberRow {
  final int? id;
  final TextEditingController nameCtrl;
  final TextEditingController shareCtrl;
  bool isPaid;
  String? paidOn;

  _MemberRow({
    this.id,
    required String name,
    required int shareMinor,
    this.isPaid = false,
    this.paidOn,
  }) : nameCtrl = TextEditingController(text: name),
       shareCtrl = TextEditingController(
         text: shareMinor == 0 ? '' : Money.inr(shareMinor, withSymbol: false),
       );

  String get name => nameCtrl.text;

  int get shareMinor => Money.parse(shareCtrl.text);

  void dispose() {
    nameCtrl.dispose();
    shareCtrl.dispose();
  }
}

class _MemberRowWidget extends StatelessWidget {
  final _MemberRow row;
  final int index;
  final int total;
  final VoidCallback onChanged;
  final VoidCallback? onDelete;

  const _MemberRowWidget({
    required this.row,
    required this.index,
    required this.total,
    required this.onChanged,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Row(
          children: [
            Text(
              '${index + 1}.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: TextField(
                controller: row.nameCtrl,
                decoration: InputDecoration(
                  labelText: t.text('name'),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: row.shareCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: t.text('splitShare'),
                  prefixText: 'â‚¹ ',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 4),
            // Paid toggle
            Tooltip(
              message: row.isPaid
                  ? t.text('splitMarkUnpaid')
                  : t.text('splitMarkPaid'),
              child: InkWell(
                onTap: () {
                  row.isPaid = !row.isPaid;
                  row.paidOn = row.isPaid
                      ? AppDate.dateKey(DateTime.now())
                      : null;
                  onChanged();
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: row.isPaid
                        ? AppColors.success.withValues(alpha: 0.14)
                        : scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        row.isPaid ? Icons.check_circle : Icons.circle_outlined,
                        size: 16,
                        color: row.isPaid
                            ? AppColors.success
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        row.isPaid
                            ? t.text('splitPaid')
                            : t.text('splitUnpaid'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: row.isPaid
                              ? AppColors.success
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (onDelete != null) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: t.text('splitRemove'),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.remove_circle_outline,
                  color: scheme.onSurfaceVariant,
                  size: 20,
                ),
                onPressed: onDelete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
