import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:drift/drift.dart' as drift;

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/amount_text.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/bill_split_repository.dart';
import '../../domain/models/enums.dart';
import '../settings/theme_controller.dart';
import 'bill_split_providers.dart';

/// Bill splits list + add/edit sheet.
class BillSplitScreen extends ConsumerWidget {
  const BillSplitScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(billSplitsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Split bills')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load splits: $e'),
          ),
        ),
        data: (rows) => rows.isEmpty
            ? EmptyState(
                emoji: '🧾',
                title: 'No bill splits yet',
                message:
                    'Split a restaurant bill, trip expenses or shared subscriptions with friends.',
                action: FilledButton.icon(
                  onPressed: () => _openSheet(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('Create first split'),
                ),
              )
            : _BillSplitsBody(rows: rows),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New split'),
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

class _BillSplitsBody extends ConsumerWidget {
  final List<BillSplit> rows;
  const _BillSplitsBody({required this.rows});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        SectionHeader(
          'Your splits',
          trailing: TextButton.icon(
            onPressed: () => _openSheet(context, ref),
            icon: const Icon(Icons.add, size: 17),
            label: const Text(
              'Add',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        for (final r in rows)
          _SplitTile(
            split: r,
            onTap: () => _openSheet(context, ref, editing: r),
          ),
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
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final membersAsync = ref.watch(billSplitMembersProvider(split.id));

    return membersAsync.when(
      data: (members) {
        final paidCount = members.where((m) => m.isPaid).length;
        final totalMembers = members.length;
        final totalStr = privacy ? '₹••••' : Money.inr(split.totalMinor);

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            onTap: onTap,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(Icons.receipt_long_rounded,
                  size: 22, color: scheme.onPrimaryContainer),
            ),
            title: Text(
              split.title,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 2),
                Text(
                  '$paidCount of $totalMembers paid  •  $totalStr  •  ${AppDate.fmtDate(AppDate.parseKey(split.dateKey))}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5),
                ),
                if (totalMembers > 0 && paidCount < totalMembers) ...[
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: totalMembers > 0 ? paidCount / totalMembers : 0,
                    minHeight: 3,
                    borderRadius: BorderRadius.circular(2),
                    backgroundColor: scheme.surfaceContainerHighest,
                    color: paidCount == totalMembers ? AppColors.success : scheme.primary,
                  ),
                ],
              ],
            ),
            trailing: AmountText(
              split.totalMinor,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
            ),
          ),
        );
      },
      loading: () => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(Icons.receipt_long_rounded,
                size: 22, color: scheme.onPrimaryContainer),
          ),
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
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          leading: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            alignment: Alignment.center,
            child: Icon(Icons.receipt_long_rounded,
                size: 22, color: scheme.onPrimaryContainer),
          ),
          title: Text(
            split.title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
          subtitle: Text('Could not load members',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5)),
        ),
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
        _members.add(_MemberRow(
          id: m.id,
          name: m.name,
          shareMinor: m.shareMinor,
          isPaid: m.isPaid,
          paidOn: m.paidOn,
        ));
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

    final repo = ref.read(billSplitRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    final memberCompanions = _members.map((m) {
      return BillSplitMembersCompanion.insert(
        splitId: 0, // will be set in repository
        name: m.name.trim(),
        shareMinor: m.shareMinor,
        isPaid: drift.Value(m.isPaid),
        paidOn: m.paidOn == null ? const drift.Value.absent() : drift.Value(m.paidOn!),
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
      snack(_isEdit ? 'Split updated' : 'Split created'),
    );
  }

  Future<void> _delete() async {
    final e = widget.editing;
    if (e == null) return;
    final repo = ref.read(billSplitRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    final members = await repo.getMembers(e.id);
    await repo.delete(e.id);
    nav.pop();
    showSnack(
      messenger,
      snack(
        'Split deleted',
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => repo.restore(e, members),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                    _isEdit ? 'Edit split' : 'New split',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                if (_isEdit)
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline_rounded,
                        color: AppColors.danger),
                  ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title',
                helperText: 'e.g. "Dinner at Taj", "Goa trip"',
              ),
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.event_outlined, color: scheme.primary),
              title: const Text('Date'),
              subtitle: Text(AppDate.fmtDate(_date)),
              trailing: const Icon(Icons.chevron_right),
              onTap: _pickDate,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _totalCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Total amount',
                prefixText: '₹ ',
                helperText: 'Total bill amount to split',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            // Payer account selector
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.account_circle_outlined, color: scheme.primary),
              title: const Text('Paid by (optional)'),
              subtitle: _payerAccountId == null
                  ? const Text('Select account that paid')
                  : Consumer(
                      builder: (context, ref, _) {
                        final accounts = ref.watch(accountsOnceProvider).value ?? [];
                        final acc = accounts.firstWhere(
                          (a) => a.id == _payerAccountId,
                          orElse: () => Account(
                            id: 0,
                            name: 'Unknown account',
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
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                helperText: 'Any extra details',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('Members',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                TextButton.icon(
                  onPressed: _addMemberRow,
                  icon: const Icon(Icons.person_add_alt_1, size: 18),
                  label: const Text('Add'),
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
                onDelete: _members.length > 2 ? () => _removeMemberRow(idx) : null,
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
                    'Shares total: ',
                    style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600),
                  ),
                  AmountText(
                    _sharesTotal,
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: _sharesTotal == _total && _total > 0
                            ? AppColors.success
                            : scheme.onSurface),
                  ),
                  const Spacer(),
                  Text(
                    _sharesTotal == _total && _total > 0 ? '✓ Balanced' : '⚠ Mismatch',
                    style: TextStyle(
                        color: _sharesTotal == _total && _total > 0
                            ? AppColors.success
                            : AppColors.warning,
                        fontWeight: FontWeight.w700,
                        fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _canSave ? _save : null,
              child: Text(_isEdit ? 'Save changes' : 'Create split'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _pickPayerAccount() async {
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
              title: const Text('None (cash)'),
              leading: Icon(Icons.money_outlined,
                  color: _payerAccountId == null ? Theme.of(context).colorScheme.primary : null),
              onTap: () => Navigator.pop(context, null),
            ),
            const Divider(height: 1),
            for (final acc in accounts)
              ListTile(
                leading: Text(acc.emoji, style: const TextStyle(fontSize: 20)),
                title: Text(acc.name),
                subtitle: Text(acc.type.name),
                trailing: Icon(Icons.radio_button_checked,
                    color: _payerAccountId == acc.id ? Theme.of(context).colorScheme.primary : null),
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
  })  : nameCtrl = TextEditingController(text: name),
        shareCtrl = TextEditingController(
            text: shareMinor == 0 ? '' : Money.inr(shareMinor, withSymbol: false));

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
                  fontSize: 14),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: TextField(
                controller: row.nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: row.shareCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Share',
                  prefixText: '₹ ',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
            const SizedBox(width: 4),
            // Paid toggle
            Tooltip(
              message: row.isPaid ? 'Mark unpaid' : 'Mark paid',
              child: InkWell(
                onTap: () {
                  row.isPaid = !row.isPaid;
                  row.paidOn = row.isPaid ? AppDate.dateKey(DateTime.now()) : null;
                  onChanged();
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
                        color: row.isPaid ? AppColors.success : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        row.isPaid ? 'Paid' : 'Unpaid',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: row.isPaid ? AppColors.success : scheme.onSurfaceVariant,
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
                tooltip: 'Remove',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.remove_circle_outline,
                    color: scheme.onSurfaceVariant, size: 20),
                onPressed: onDelete,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
