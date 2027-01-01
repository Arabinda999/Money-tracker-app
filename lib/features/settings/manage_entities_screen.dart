import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/entity_tone.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/entity_badge.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../budgets/budgets_providers.dart';

/// Every category, archived ones included, for the management screen.
final manageCategoriesProvider = StreamProvider<List<Category>>(
  (ref) => ref.watch(categoryRepoProvider).watchAll(includeArchived: true),
);

/// Every account, archived ones included, for the management screen.
final manageAccountsProvider = StreamProvider<List<Account>>(
  (ref) => ref.watch(accountRepoProvider).watchAllIncludingArchived(),
);

/// Settings > Tools > Categories & accounts.
///
/// Users can create custom categories and accounts, edit their name, colour
/// and icon (from the shared [entityPickerColors] / [kEntityEmojiChoices]
/// sets), and archive/unarchive them. Archiving hides an entity from entry
/// pickers without touching historical transactions; it can be undone.
class ManageEntitiesScreen extends StatelessWidget {
  const ManageEntitiesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t.manageEntitiesTitle),
          bottom: TabBar(
            tabs: [
              Tab(text: t.manageCategoriesTab),
              Tab(text: t.manageAccountsTab),
            ],
          ),
        ),
        body: const TabBarView(children: [_CategoriesTab(), _AccountsTab()]),
      ),
    );
  }
}

String _accountTypeLabel(AppStrings t, AccountType type) => switch (type) {
  AccountType.cash => t.accountTypeCash,
  AccountType.bank => t.accountTypeBank,
  AccountType.upi => t.accountTypeUpi,
  AccountType.wallet => t.accountTypeWallet,
  AccountType.card => t.accountTypeCard,
  AccountType.other => t.accountTypeOther,
};

// ---------- categories tab ----------

class _CategoriesTab extends ConsumerWidget {
  const _CategoriesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final async = ref.watch(manageCategoriesProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _EntityEditorSheet.showCategory(context),
        tooltip: t.newCategoryTitle,
        child: const Icon(Icons.add),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load categories: $e')),
        data: (rows) {
          if (rows.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  t.manageCategoriesEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final c = rows[i];
              return _EntityRow(
                badge: EntityBadge(
                  emoji: c.emoji,
                  label: c.name,
                  colorValue: c.colorValue,
                  seed: c.id,
                  size: 40,
                ),
                title: c.name,
                subtitle: c.kind == CategoryKind.expense
                    ? t.categoryKindExpense
                    : t.categoryKindIncome,
                archived: c.isArchived,
                editTooltip: t.editCategoryTitle,
                onEdit: () =>
                    _EntityEditorSheet.showCategory(context, editing: c),
                onToggleArchive: () => _toggleCategoryArchive(context, ref, c),
              );
            },
          );
        },
      ),
    );
  }
}

Future<void> _toggleCategoryArchive(
  BuildContext context,
  WidgetRef ref,
  Category c,
) async {
  final t = AppStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(categoryRepoProvider);
  final nextArchived = !c.isArchived;
  await repo.setArchived(c.id, nextArchived);
  _invalidateCategorySnapshots(ref);
  showSnack(
    messenger,
    snack(
      nextArchived ? t.categoryArchived : t.entityRestored,
      action: SnackBarAction(
        label: t.text('undo'),
        onPressed: () async {
          await repo.setArchived(c.id, !nextArchived);
          _invalidateCategorySnapshots(ref);
          showSnack(messenger, snack(t.entityRestored));
        },
      ),
    ),
  );
}

void _invalidateCategorySnapshots(WidgetRef ref) {
  ref.invalidate(categoriesOnceProvider);
  ref.invalidate(expenseCategoriesProvider);
}

// ---------- accounts tab ----------

class _AccountsTab extends ConsumerWidget {
  const _AccountsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppStrings.of(context);
    final async = ref.watch(manageAccountsProvider);
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: () => _EntityEditorSheet.showAccount(context),
        tooltip: t.newAccountTitle,
        child: const Icon(Icons.add),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load accounts: $e')),
        data: (rows) {
          if (rows.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  t.manageAccountsEmpty,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            itemCount: rows.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final a = rows[i];
              return _EntityRow(
                badge: EntityBadge(
                  emoji: a.emoji,
                  label: a.name,
                  colorValue: a.colorValue,
                  seed: a.id,
                  size: 40,
                ),
                title: a.name,
                subtitle: _accountTypeLabel(t, a.type),
                archived: a.isArchived,
                editTooltip: t.editAccountTitle,
                onEdit: () =>
                    _EntityEditorSheet.showAccount(context, editing: a),
                onToggleArchive: () => _toggleAccountArchive(context, ref, a),
              );
            },
          );
        },
      ),
    );
  }
}

Future<void> _toggleAccountArchive(
  BuildContext context,
  WidgetRef ref,
  Account a,
) async {
  final t = AppStrings.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(accountRepoProvider);
  final nextArchived = !a.isArchived;
  await repo.setArchived(a.id, nextArchived);
  ref.invalidate(accountsOnceProvider);
  showSnack(
    messenger,
    snack(
      nextArchived ? t.accountArchived : t.entityRestored,
      action: SnackBarAction(
        label: t.text('undo'),
        onPressed: () async {
          await repo.setArchived(a.id, !nextArchived);
          ref.invalidate(accountsOnceProvider);
          showSnack(messenger, snack(t.entityRestored));
        },
      ),
    ),
  );
}

// ---------- shared row ----------

class _EntityRow extends StatelessWidget {
  final Widget badge;
  final String title;
  final String subtitle;
  final bool archived;
  final String editTooltip;
  final VoidCallback onEdit;
  final VoidCallback onToggleArchive;

  const _EntityRow({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.archived,
    required this.editTooltip,
    required this.onEdit,
    required this.onToggleArchive,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = AppStrings.of(context);
    return ListTile(
      leading: badge,
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: archived ? scheme.onSurfaceVariant : scheme.onSurface,
        ),
      ),
      subtitle: Text(
        archived ? '$subtitle · ${t.archivedBadge}' : subtitle,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          color: archived ? scheme.onSurfaceVariant : scheme.onSurfaceVariant,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: editTooltip,
            icon: const Icon(Icons.edit_outlined),
            onPressed: onEdit,
          ),
          IconButton(
            tooltip: archived ? t.unarchiveAction : t.archiveAction,
            icon: Icon(
              archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            ),
            onPressed: onToggleArchive,
          ),
        ],
      ),
    );
  }
}

// ---------- editor sheet ----------

class _EntityEditorSheet extends ConsumerStatefulWidget {
  final bool isAccount;
  final Category? category;
  final Account? account;

  const _EntityEditorSheet({
    required this.isAccount,
    this.category,
    this.account,
  });

  static Future<void> showCategory(BuildContext context, {Category? editing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => _EntityEditorSheet(isAccount: false, category: editing),
    );
  }

  static Future<void> showAccount(BuildContext context, {Account? editing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => _EntityEditorSheet(isAccount: true, account: editing),
    );
  }

  @override
  ConsumerState<_EntityEditorSheet> createState() => _EntityEditorSheetState();
}

class _EntityEditorSheetState extends ConsumerState<_EntityEditorSheet> {
  late final TextEditingController _nameCtrl;
  late String _emoji;
  late int _colorValue;
  late CategoryKind _kind;
  late AccountType _type;
  String? _error;
  bool _saving = false;

  bool get _editing =>
      widget.isAccount ? widget.account != null : widget.category != null;

  @override
  void initState() {
    super.initState();
    final c = widget.category;
    final a = widget.account;
    _nameCtrl = TextEditingController(text: c?.name ?? a?.name ?? '');
    _emoji = c?.emoji ?? a?.emoji ?? kEntityEmojiChoices.first;
    _colorValue =
        c?.colorValue ??
        a?.colorValue ??
        entityPickerColors[(c?.id ?? a?.id ?? 0) % entityPickerColors.length];
    _kind = c?.kind ?? CategoryKind.expense;
    _type = a?.type ?? AccountType.bank;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = AppStrings.of(context);
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _error = t.entityNameRequired);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (widget.isAccount) {
        final repo = ref.read(accountRepoProvider);
        final editing = widget.account;
        if (editing == null) {
          await repo.create(
            AccountsCompanion.insert(
              name: name,
              type: _type,
              emoji: _emoji,
              colorValue: _colorValue,
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );
        } else {
          await repo.updateDetails(
            editing.id,
            name: name,
            emoji: _emoji,
            colorValue: _colorValue,
          );
        }
        if (!mounted) return;
        ref.invalidate(accountsOnceProvider);
        Navigator.of(context).pop();
        showSnack(
          messenger,
          snack(editing == null ? t.accountCreated : t.accountUpdated),
        );
      } else {
        final repo = ref.read(categoryRepoProvider);
        final editing = widget.category;
        if (editing == null) {
          await repo.create(
            CategoriesCompanion.insert(
              name: name,
              kind: _kind,
              emoji: _emoji,
              colorValue: _colorValue,
            ),
          );
        } else {
          await repo.updateDetails(
            editing.id,
            name: name,
            emoji: _emoji,
            colorValue: _colorValue,
          );
        }
        if (!mounted) return;
        _invalidateCategorySnapshots(ref);
        Navigator.of(context).pop();
        showSnack(
          messenger,
          snack(editing == null ? t.categoryCreated : t.categoryUpdated),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not save: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final heading = widget.isAccount
        ? (widget.account == null ? t.newAccountTitle : t.editAccountTitle)
        : (widget.category == null ? t.newCategoryTitle : t.editCategoryTitle);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    heading,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('entity-name-field'),
              controller: _nameCtrl,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                labelText: t.entityNameLabel,
                border: const OutlineInputBorder(),
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 14),
            if (widget.isAccount) ...[
              DropdownButtonFormField<AccountType>(
                initialValue: _type,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t.accountTypeLabel,
                  border: const OutlineInputBorder(),
                ),
                items: [
                  for (final type in AccountType.values)
                    DropdownMenuItem(
                      value: type,
                      child: Text(
                        _accountTypeLabel(t, type),
                        key: Key('account-type-${type.name}'),
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _type = v);
                },
              ),
            ] else ...[
              Text(
                t.categoryKindLabel,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<CategoryKind>(
                segments: [
                  ButtonSegment(
                    value: CategoryKind.expense,
                    label: Text(
                      t.categoryKindExpense,
                      key: const Key('category-kind-expense'),
                    ),
                  ),
                  ButtonSegment(
                    value: CategoryKind.income,
                    label: Text(
                      t.categoryKindIncome,
                      key: const Key('category-kind-income'),
                    ),
                  ),
                ],
                selected: {_kind},
                // Kind is fixed once created so history never changes meaning.
                onSelectionChanged: widget.category == null
                    ? (s) => setState(() => _kind = s.first)
                    : null,
              ),
            ],
            const SizedBox(height: 16),
            Text(
              t.entityEmojiLabel,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 168,
              child: SingleChildScrollView(
                key: const Key('entity-emoji-grid'),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final e in kEntityEmojiChoices)
                      InkWell(
                        key: ValueKey('entity-emoji-$e'),
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => setState(() => _emoji = e),
                        child: EntityBadge(
                          emoji: e,
                          label: _nameCtrl.text,
                          colorValue: _colorValue,
                          seed: _emoji == e ? 0 : 1,
                          size: 40,
                          shape: EntityBadgeShape.circle,
                          selected: _emoji == e,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              t.entityColorLabel,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in entityPickerColors)
                  Semantics(
                    button: true,
                    selected: _colorValue == c,
                    label: t.entityColorLabel,
                    child: InkWell(
                      key: ValueKey('entity-color-$c'),
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => setState(() => _colorValue = c),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Color(c),
                          border: Border.all(
                            color: _colorValue == c
                                ? scheme.onSurface
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                        child: _colorValue == c
                            ? const Icon(
                                Icons.check,
                                size: 18,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('entity-save-button'),
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                child: Text(
                  _editing ? t.entitySaveAction : t.entityCreateAction,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
