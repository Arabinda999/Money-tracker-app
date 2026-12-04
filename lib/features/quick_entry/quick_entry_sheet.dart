import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../domain/models/enums.dart';
import '../../domain/services/merchant_learning.dart';
import '../../domain/services/smart_suggest.dart';
import 'quick_entry_providers.dart';

/// Optional draft used when an SMS candidate is confirmed.
///
/// The sheet still behaves exactly like manual entry — the user can change the
/// amount, category, account or date before saving. Only the starting state and
/// the stored [DataSource] differ.
class QuickEntryPrefill {
  final int amountMinor;
  final TxKind kind;
  final String? note;
  final DateTime? date;
  final DataSource source;

  const QuickEntryPrefill({
    required this.amountMinor,
    this.kind = TxKind.expense,
    this.note,
    this.date,
    this.source = DataSource.manual,
  });
}

/// The hero Quick Entry sheet.
///
/// Promise: a saved expense in **3 taps, under 5 seconds** —
/// type the amount on the keypad → tap a category chip (saves instantly) →
/// done. The Save button is always visible as the explicit path.
///
/// Also handles edit mode: pass [editing] to prefill, update or delete a row.
class QuickEntrySheet extends ConsumerStatefulWidget {
  final TxWithRefs? editing;
  final QuickEntryPrefill? prefill;

  /// Starting kind for a fresh entry (e.g. the Home "Add income" tool).
  /// Ignored when [editing] or [prefill] is provided.
  final TxKind initialKind;

  /// Called after a new entry is inserted (not on edit). The SMS review screen
  /// uses it to mark the source message as handled.
  final Future<void> Function()? onSaved;

  const QuickEntrySheet({
    super.key,
    this.editing,
    this.prefill,
    this.initialKind = TxKind.expense,
    this.onSaved,
  });

  /// Convenience opener used by the shell, home and transaction rows.
  static Future<void> show(
    BuildContext context, {
    TxWithRefs? editing,
    QuickEntryPrefill? prefill,
    TxKind initialKind = TxKind.expense,
    Future<void> Function()? onSaved,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => QuickEntrySheet(
        editing: editing,
        prefill: prefill,
        initialKind: initialKind,
        onSaved: onSaved,
      ),
    );
  }

  @override
  ConsumerState<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends ConsumerState<QuickEntrySheet> {
  static const _currency = 'INR';

  TxKind _kind = TxKind.expense;
  String _amountRaw = ''; // keypad output, e.g. "125" or "12.5"
  int? _pickedCategoryId; // null => the smart suggestion may fill it
  int? _accountId;
  int? _toAccountId;
  DateTime _date = DateTime.now();
  late final TextEditingController _noteCtrl;
  bool _defaultedAccount = false;
  bool _showKeypad = false; // Track if numeric keypad should be shown

  /// Recomputed every build from the current note text.
  (Category, String)? _auto;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final src = widget.editing;
    if (src != null) {
      final tx = src.tx;
      _kind = tx.kind;
      _amountRaw = _minorToRaw(tx.amountMinor);
      _pickedCategoryId = tx.categoryId;
      _accountId = tx.accountId;
      _toAccountId = tx.toAccountId;
      _date = AppDate.parseKey(tx.dateKey);
      _noteCtrl = TextEditingController(text: tx.note ?? '');
    } else {
      final draft = widget.prefill;
      if (draft != null) {
        _kind = draft.kind;
        _amountRaw = _minorToRaw(draft.amountMinor);
        if (draft.date != null) _date = draft.date!;
      } else {
        _kind = widget.initialKind;
      }
      _noteCtrl = TextEditingController(text: draft?.note ?? '')
        ..addListener(_onNoteChanged);
    }
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  void _onNoteChanged() => setState(() {});

  // ---------- amount helpers ----------

  static String _minorToRaw(int minor) {
    final r = minor ~/ 100, p = minor % 100;
    return p == 0 ? '$r' : '$r.${p.toString().padLeft(2, '0')}';
  }

  int get _amountMinor => _amountRaw.isEmpty ? 0 : Money.parse(_amountRaw);

  String get _amountLabel {
    if (_amountRaw.isEmpty) return '0';
    final parts = _amountRaw.split('.');
    var s = Money.group(int.tryParse(parts[0].isEmpty ? '0' : parts[0]) ?? 0);
    if (parts.length > 1) s = '$s.${parts[1]}';
    return s;
  }

  void _onKey(String k) {
    HapticFeedback.lightImpact();
    setState(() {
      if (k == 'back') {
        if (_amountRaw.isNotEmpty) {
          _amountRaw = _amountRaw.substring(0, _amountRaw.length - 1);
        }
      } else if (k == '.') {
        if (!_amountRaw.contains('.')) {
          _amountRaw = _amountRaw.isEmpty ? '0.' : '$_amountRaw.';
        }
      } else {
        final dot = _amountRaw.indexOf('.');
        if (dot >= 0) {
          if (_amountRaw.length - dot - 1 < 2) _amountRaw += k; // max 2 paise
        } else if (_amountRaw.length < 9) {
          _amountRaw = _amountRaw == '0' ? k : _amountRaw + k;
        }
      }
    });
  }

  // ---------- derived ----------

  CategoryKind get _catKind =>
      _kind == TxKind.income ? CategoryKind.income : CategoryKind.expense;

  List<Category> _categoriesFor(CategoryKind kind) {
    final all = ref.watch(allCategoriesProvider).value ?? const <Category>[];
    final usage = ref.watch(categoryUsageProvider).value ?? const {};
    return orderCategories(all, usage, kind);
  }

  (Category, String)? _computeAutoSuggestion() {
    final note = _noteCtrl.text.trim();
    if (note.isEmpty) return null;
    final cats = _categoriesFor(_catKind);
    final pairs = ref.watch(recentNotePairsProvider).value ?? const [];
    final inputs = [
      for (final c in cats) CategoryInput(c.id, c.name, c.kind, c.keywords),
    ];
    final learned = ref.watch(merchantLearningProvider).read();
    final id = SmartSuggest.guessCategory(
      note: note,
      kind: _catKind,
      categories: inputs,
      recentNotes: pairs,
      learned: learned,
    );
    if (id == null) return null;
    final match = cats.where((c) => c.id == id).firstOrNull;
    if (match == null) return null;
    final learnedDrove =
        MerchantLearningModel.hasWinner(learned, note, _catKind, inputs);
    return (match, _whySuggested(note, match, learnedDrove: learnedDrove));
  }

  static String _whySuggested(
    String note,
    Category c, {
    bool learnedDrove = false,
  }) {
    if (learnedDrove) return 'based on your correction';
    final n = note.toLowerCase();
    for (final kw in c.keywords.split(',')) {
      final k = kw.trim().toLowerCase();
      if (k.length >= 3 && (n.contains(k) || k.contains(n))) return '“$kw”';
    }
    return 'you usually file this here';
  }

  int? get _effectiveCategoryId {
    if (_kind == TxKind.transfer) return null;
    if (_pickedCategoryId != null) return _pickedCategoryId;
    return _auto?.$1.id;
  }

  bool get _canSave {
    if (_amountMinor <= 0) return false;
    if (_kind == TxKind.transfer) {
      return _accountId != null &&
          _toAccountId != null &&
          _accountId != _toAccountId;
    }
    return _effectiveCategoryId != null && _accountId != null;
  }

  // ---------- persistence ----------

  Future<void> _save() async {
    if (!_canSave) return;
    HapticFeedback.mediumImpact();
    final repo = ref.read(transactionRepoProvider);
    final learning = ref.read(merchantLearningProvider);
    final now = DateTime.now();
    final d = DateTime(_date.year, _date.month, _date.day, now.hour, now.minute);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final editing = widget.editing;
    final amt = Money.inr(_amountMinor);
    final note =
        _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim();
    final s = AppStrings.of(context);

    // Capture the correction target before any await so the store is safe to
    // use even after the sheet closes. null => nothing to learn.
    final (learnKey, learnCategoryId) = _learnTarget(editing, note);

    if (editing != null) {
      await repo.updateById(
        editing.tx.id,
        TransactionsCompanion(
          kind: Value(_kind),
          amountMinor: Value(_amountMinor),
          categoryId: Value(_effectiveCategoryId),
          accountId: Value(_accountId!),
          toAccountId: Value(_kind == TxKind.transfer ? _toAccountId : null),
          dateKey: Value(AppDate.dateKey(d)),
          occurredAt: Value(d.millisecondsSinceEpoch),
          note: Value(note),
          updatedAt: Value(now.millisecondsSinceEpoch),
        ),
      );
      if (learnKey != null && learnCategoryId != null) {
        unawaited(learning.record(learnKey, learnCategoryId));
      }
      nav.pop();
      showSnack(messenger,
          _snack(s.updated(amt), onUndo: () => _undoUpdate(editing, messenger)));
      return;
    }

    final id = await repo.insert(
      TransactionsCompanion.insert(
        kind: _kind,
        amountMinor: _amountMinor,
        categoryId: Value(_effectiveCategoryId),
        accountId: _accountId!,
        toAccountId: Value(_kind == TxKind.transfer ? _toAccountId : null),
        dateKey: AppDate.dateKey(d),
        occurredAt: d.millisecondsSinceEpoch,
        note: Value(note),
        currency: _currency,
        source: Value(widget.prefill?.source ?? DataSource.manual),
        createdAt: now.millisecondsSinceEpoch,
        updatedAt: now.millisecondsSinceEpoch,
      ),
    );
    if (learnKey != null && learnCategoryId != null) {
      unawaited(learning.record(learnKey, learnCategoryId));
    }
    // Bookkeeping (e.g. marking the SMS handled) must never trap the user in
    // the sheet after the transaction has already been inserted.
    try {
      await widget.onSaved?.call();
    } catch (_) {
      // Ignore — the entry is saved; the SMS may reappear in the queue.
    }
    nav.pop();
    showSnack(messenger, _snack(s.saved(amt), onUndo: () async {
      await repo.softDelete(id);
      showSnack(messenger, snack(s.entryRemoved()));
    }));
  }

  /// What to learn for this save, or (null, null) when the user did not make
  /// an explicit correction.
  ///
  /// Edit: the saved category differs from the transaction's original category
  /// (an explicit re-file). Insert: the user manually picked a category that
  /// differs from the auto-suggestion (an override — accepting the suggestion
  /// is not a correction). The note must be non-empty so the merchant key is
  /// meaningful.
  (String?, int?) _learnTarget(TxWithRefs? editing, String? note) {
    if (note == null || note.isEmpty) return (null, null);
    final int? newCategoryId;
    final int? originalCategoryId;
    if (editing != null) {
      newCategoryId = _effectiveCategoryId;
      originalCategoryId = editing.tx.categoryId;
    } else {
      newCategoryId = _pickedCategoryId;
      originalCategoryId = _auto?.$1.id;
    }
    if (newCategoryId == null || newCategoryId == originalCategoryId) {
      return (null, null);
    }
    final inputs = [
      for (final c in _categoriesFor(_catKind))
        CategoryInput(c.id, c.name, c.kind, c.keywords),
    ];
    final key = MerchantLearningModel.keyFor(note, inputs);
    if (key.isEmpty) return (null, null);
    return (key, newCategoryId);
  }

  Future<void> _undoUpdate(
    TxWithRefs original,
    ScaffoldMessengerState messenger,
  ) async {
    final tx = original.tx;
    await ref.read(transactionRepoProvider).updateById(
          tx.id,
          TransactionsCompanion(
            kind: Value(tx.kind),
            amountMinor: Value(tx.amountMinor),
            categoryId: Value(tx.categoryId),
            accountId: Value(tx.accountId),
            toAccountId: Value(tx.toAccountId),
            dateKey: Value(tx.dateKey),
            occurredAt: Value(tx.occurredAt),
            note: Value(tx.note),
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
          ),
        );
    showSnack(messenger, snack('Change reverted'));
  }

  Future<void> _deleteEditing() async {
    final src = widget.editing;
    if (src == null) return;
    HapticFeedback.mediumImpact();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await ref.read(transactionRepoProvider).softDelete(src.tx.id);
    nav.pop();
    showSnack(
      messenger,
      _snack('Deleted ${Money.inr(src.tx.amountMinor)}', onUndo: () async {
        await ref.read(transactionRepoProvider).restore(src.tx.id);
        showSnack(messenger, snack('Restored'));
      }),
    );
  }

  SnackBar _snack(String message, {required Future<void> Function() onUndo}) {
    return snack(message, action: SnackBarAction(label: 'Undo', onPressed: () => onUndo()));
  }

  // ---------- instant paths ----------

  void _onCategoryTap(Category c) {
    HapticFeedback.selectionClick();
    setState(() => _pickedCategoryId = c.id);
    // The 3-tap path: an amount already on screen means save now.
    if (_amountMinor > 0) _save();
  }

  /// One-tap repeat: clone a recent entry dated today.
  Future<void> _repeat(QuickRepeat qr) async {
    HapticFeedback.mediumImpact();
    final repo = ref.read(transactionRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final id = await repo.duplicate(qr.source.tx.id);
    nav.pop();
    showSnack(
      messenger,
      _snack('Repeated ${Money.inr(qr.source.tx.amountMinor)}',
          onUndo: () async {
        await repo.softDelete(id);
        showSnack(messenger, snack('Entry removed'));
      }),
    );
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accounts = (ref.watch(accountsProvider).value ?? const <Account>[])
        .where((a) => !a.isArchived)
        .toList();

    // Default account: last used, else first. Done once per sheet open.
    if (!_isEdit && !_defaultedAccount && accounts.isNotEmpty) {
      final last = ref.watch(lastUsedAccountIdProvider).value;
      _accountId = last != null && accounts.any((a) => a.id == last)
          ? last
          : accounts.first.id;
      _toAccountId ??=
          accounts.length > 1 ? accounts[1].id : null; // no pair with one account
      _defaultedAccount = true;
    }

    final cats = _categoriesFor(_catKind);
    _auto = _computeAutoSuggestion();
    final repeats =
        ref.watch(quickRepeatsProvider).value ?? const <QuickRepeat>[];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Header(
              title: _isEdit
                  ? 'Edit entry'
                  : widget.prefill != null
                      ? 'Review SMS entry'
                      : 'Quick add',
              isEdit: _isEdit,
              onDelete: _deleteEditing,
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_isEdit && widget.prefill != null) ...[
                      _SmsDraftBanner(source: widget.prefill!.source),
                      const SizedBox(height: 10),
                    ],
                    GestureDetector(
                      onTap: () => setState(() => _showKeypad = true),
                      child: _AmountRow(
                        amountLabel: _amountLabel,
                        kind: _kind,
                        onKindChanged: (k) => setState(() {
                          _kind = k;
                          _pickedCategoryId = null;
                        }),
                      ),
                    ),
                    if (_kind == TxKind.transfer) ...[
                      const SizedBox(height: 14),
                      _AccountPicker(
                        label: 'From',
                        accounts: accounts,
                        selectedId: _accountId,
                        excludeId: _toAccountId,
                        onChanged: (id) => setState(() => _accountId = id),
                      ),
                      const SizedBox(height: 10),
                      _AccountPicker(
                        label: 'To',
                        accounts: accounts,
                        selectedId: _toAccountId,
                        excludeId: _accountId,
                        onChanged: (id) => setState(() => _toAccountId = id),
                      ),
                    ] else ...[
                      const SizedBox(height: 14),
                      _CategoryChips(
                        categories: cats,
                        selectedId: _effectiveCategoryId,
                        autoId: _pickedCategoryId == null ? _auto?.$1.id : null,
                        onTap: _onCategoryTap,
                      ),
                    ],
                    const SizedBox(height: 14),
                    _AccountPicker(
                      label: _kind == TxKind.transfer ? null : 'Account',
                      accounts: accounts,
                      selectedId: _accountId,
                      excludeId: null,
                      onChanged: (id) => setState(() => _accountId = id),
                    ),
                    const SizedBox(height: 14),
                    _DateRow(
                      selected: _date,
                      onPicked: (d) => setState(() => _date = d),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _noteCtrl,
                      keyboardType: TextInputType.text,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: 'Note — "swiggy lunch" works',
                        prefixIcon: const Icon(Icons.notes_rounded, size: 20),
                        suffixIcon: _auto != null && _pickedCategoryId == null
                            ? Tooltip(
                                message: 'Smart match: ${_auto!.$2}',
                                child: Icon(Icons.auto_awesome,
                                    size: 18, color: scheme.primary),
                              )
                            : null,
                      ),
                      onTap: () => setState(() => _showKeypad = false),
                    ),
                    if (!_isEdit && repeats.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      _RepeatChips(repeats: repeats, onTap: _repeat),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            if (_showKeypad) ...[
              const Divider(height: 1),
              _Keypad(
                onKey: _onKey,
                canSave: _canSave,
                saveLabel: _saveLabel(),
                onSave: _save,
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _saveLabel() {
    if (_amountMinor <= 0) return 'Save';
    final amt = Money.inr(_amountMinor);
    return switch (_kind) {
      TxKind.income => 'Save income • $amt',
      TxKind.transfer => 'Save transfer • $amt',
      _ => 'Save expense • $amt',
    };
  }
}

// ============================= header =============================

class _Header extends StatelessWidget {
  final String title;
  final bool isEdit;
  final Future<void> Function() onDelete;
  const _Header({
    required this.title,
    required this.isEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 8, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          if (isEdit)
            IconButton(
              tooltip: 'Delete',
              onPressed: onDelete,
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
    );
  }
}

// ============================= SMS draft banner =============================

class _SmsDraftBanner extends StatelessWidget {
  final DataSource source;
  const _SmsDraftBanner({required this.source});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isSms = source == DataSource.sms;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            isSms ? Icons.sms_outlined : Icons.auto_awesome_outlined,
            size: 18,
            color: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              isSms
                  ? 'From SMS · check the details before saving'
                  : 'Draft · check the details before saving',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSecondaryContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================= amount =============================

class _AmountRow extends StatelessWidget {
  final String amountLabel;
  final TxKind kind;
  final ValueChanged<TxKind> onKindChanged;
  const _AmountRow({
    required this.amountLabel,
    required this.kind,
    required this.onKindChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '₹ ',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  TextSpan(
                    text: amountLabel,
                    style: TextStyle(
                      fontSize: 46,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.5,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SegmentedButton<TxKind>(
          selected: {kind},
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity(horizontal: -4, vertical: -2),
          ),
          segments: const [
            ButtonSegment(value: TxKind.expense, label: Text('Spend')),
            ButtonSegment(value: TxKind.income, label: Text('Income')),
            ButtonSegment(value: TxKind.transfer, label: Text('Move')),
          ],
          onSelectionChanged: (s) => onKindChanged(s.first),
        ),
      ],
    );
  }
}

// ============================= categories =============================

class _CategoryChips extends StatelessWidget {
  final List<Category> categories;
  final int? selectedId;
  final int? autoId; // auto-suggested but not manually picked
  final ValueChanged<Category> onTap;
  const _CategoryChips({
    required this.categories,
    required this.selectedId,
    required this.autoId,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 44,
      child: categories.isEmpty
          ? Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Loading categories…',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            )
          : ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: categories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) {
                final c = categories[i];
                final selected = c.id == selectedId;
                final isAuto = c.id == autoId && !selected;
                return _Pill(
                  emoji: c.emoji,
                  label: c.name,
                  selected: selected,
                  auto: isAuto,
                  bold: selected,
                  onTap: () => onTap(c),
                );
              },
            ),
    );
  }
}

// ============================= accounts =============================

class _AccountPicker extends StatelessWidget {
  final String? label;
  final List<Account> accounts;
  final int? selectedId;
  final int? excludeId;
  final ValueChanged<int> onChanged;
  const _AccountPicker({
    required this.label,
    required this.accounts,
    required this.selectedId,
    required this.excludeId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    if (label == null) {
      return _row(context);
    }
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6, left: 2),
          child: Text(
            label!,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
              letterSpacing: 0.4,
            ),
          ),
        ),
        _row(context),
      ],
    );
  }

  Widget _row(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: accounts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final a = accounts[i];
          if (a.id == excludeId) return const SizedBox.shrink();
          final selected = a.id == selectedId;
          return _Pill(
            emoji: a.emoji,
            label: a.name,
            selected: selected,
            onTap: () => onChanged(a.id),
          );
        },
      ),
    );
  }
}

// ============================= pill =============================

class _Pill extends StatefulWidget {
  final String emoji;
  final String label;
  final bool selected;
  final bool auto;
  final bool bold;
  final VoidCallback onTap;
  const _Pill({
    required this.emoji,
    required this.label,
    required this.selected,
    this.auto = false,
    this.bold = false,
    required this.onTap,
  });

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  double _scale = 1.0;

  void _setScale(double value) {
    if (!mounted || _scale == value) return;
    setState(() => _scale = value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = widget.selected;
    final auto = widget.auto;
    final active = selected || auto;
    final bg = selected
        ? scheme.primaryContainer
        : auto
            ? scheme.primaryContainer.withValues(alpha: 0.45)
            : scheme.surfaceContainerHigh;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => _setScale(0.96),
      onTapUp: (_) => _setScale(1.0),
      onTapCancel: () => _setScale(1.0),
      child: AnimatedScale(
        scale: _scale,
        duration: reduceMotion ? Duration.zero : AppMotion.fast,
        curve: Curves.easeOutCubic,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: active
                  ? scheme.primary.withValues(alpha: 0.7)
                  : scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.emoji, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: widget.bold ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                ),
              ),
              if (auto) ...[
                const SizedBox(width: 4),
                Icon(Icons.auto_awesome, size: 12, color: scheme.primary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ============================= date =============================

class _DateRow extends StatelessWidget {
  final DateTime selected;
  final ValueChanged<DateTime> onPicked;
  const _DateRow({required this.selected, required this.onPicked});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final today = AppDate.dateKey(DateTime.now());
    final yesterday =
        AppDate.dateKey(DateTime.now().subtract(const Duration(days: 1)));
    final selKey = AppDate.dateKey(selected);
    final isToday = selKey == today;
    final isYesterday = selKey == yesterday && !isToday;
    final isCustom = !isToday && !isYesterday;

    Widget chip({
      required Widget child,
      required bool active,
      VoidCallback? onTap,
    }) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: active
                ? scheme.primaryContainer
                : scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
          ),
          child: DefaultTextStyle(
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: active ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
            ),
            child: IconTheme.merge(
              data: IconThemeData(
                size: 15,
                color:
                    active ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
              ),
              child: child,
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        chip(
          active: isToday,
          onTap: () => onPicked(DateTime.now()),
          child: const Text('Today'),
        ),
        const SizedBox(width: 8),
        chip(
          active: isYesterday,
          onTap: () =>
              onPicked(DateTime.now().subtract(const Duration(days: 1))),
          child: const Text('Yesterday'),
        ),
        const SizedBox(width: 8),
        chip(
          active: isCustom,
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: selected,
              firstDate: DateTime(2015),
              lastDate: DateTime.now().add(const Duration(days: 365)),
            );
            if (d != null) onPicked(d);
          },
          child: Row(
            children: [
              const Icon(Icons.calendar_month_rounded),
              const SizedBox(width: 5),
              Text(AppDate.fmtDateShort(selected)),
            ],
          ),
        ),
      ],
    );
  }
}

// ============================= repeats =============================

class _RepeatChips extends StatelessWidget {
  final List<QuickRepeat> repeats;
  final ValueChanged<QuickRepeat> onTap;
  const _RepeatChips({required this.repeats, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: repeats.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final r = repeats[i];
          final src = r.source;
          final emoji = src.category?.emoji ?? src.account?.emoji ?? '↺';
          return GestureDetector(
            onTap: () => onTap(r),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: scheme.secondaryContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(22),
                border:
                    Border.all(color: scheme.secondary.withValues(alpha: 0.35)),
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.refresh_rounded, size: 14, color: scheme.secondary),
                  const SizedBox(width: 4),
                  Text(emoji, style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 5),
                  Text(
                    '${i == 0 ? 'Last · ' : ''}${Money.inr(src.tx.amountMinor)}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ============================= keypad =============================

class _Keypad extends StatelessWidget {
  final void Function(String key) onKey;
  final bool canSave;
  final String saveLabel;
  final VoidCallback onSave;
  const _Keypad({
    required this.onKey,
    required this.canSave,
    required this.saveLabel,
    required this.onSave,
  });

  static const _rows = [
    ['1', '2', '3'],
    ['4', '5', '6'],
    ['7', '8', '9'],
    ['.', '0', 'back'],
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        children: [
          for (final row in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (final k in row)
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: k == row.last ? 0 : 8),
                        child: _Key(k: k, onTap: () => onKey(k)),
                      ),
                    ),
                ],
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: canSave ? onSave : null,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
              child: Text(saveLabel),
            ),
          ),
          SizedBox(height: MediaQuery.paddingOf(context).bottom + 10),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  final String k;
  final VoidCallback onTap;
  const _Key({required this.k, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = k == 'back' ? 'Delete' : 'Digit $k';
    return Semantics(
      button: true,
      label: label,
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 48,
            width: 48,
            child: Center(
              child: k == 'back'
                  ? Icon(Icons.backspace_outlined,
                      size: 20, color: scheme.onSurfaceVariant)
                  : Text(
                      k,
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
