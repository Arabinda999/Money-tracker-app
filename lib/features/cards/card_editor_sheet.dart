import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/create_undo.dart';
import '../../core/widgets/emoji_icon.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/providers.dart';
import '../../domain/models/card_math.dart';
import '../../domain/models/enums.dart';
import 'cards_providers.dart';

/// Bottom sheet to create or edit a credit card. The next statement and
/// bill-due dates are previewed live as the day chips change.
class CardEditorSheet extends ConsumerStatefulWidget {
  final CreditCard? editing;

  const CardEditorSheet({super.key, this.editing});

  static Future<void> show(BuildContext context, {CreditCard? editing}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => CardEditorSheet(editing: editing),
    );
  }

  @override
  ConsumerState<CardEditorSheet> createState() => _CardEditorSheetState();
}

class _CardEditorSheetState extends ConsumerState<CardEditorSheet> {
  late final TextEditingController _nicknameCtrl =
      TextEditingController(text: widget.editing?.nickname ?? '');
  late final TextEditingController _bankCtrl =
      TextEditingController(text: widget.editing?.bank ?? '');
  late final TextEditingController _last4Ctrl =
      TextEditingController(text: widget.editing?.last4 ?? '');
  late final TextEditingController _limitCtrl = TextEditingController(
    text: widget.editing == null
        ? ''
        : (widget.editing!.limitMinor ~/ 100).toString(),
  );
  late final TextEditingController _annualFeeCtrl = TextEditingController();
  late int _statementDay = 5;
  late int _dueDay = 25;
  DateTime? _feeRenewalDate;

  /// null = keep the linked account; -1 = create a fresh card account.
  int? _accountIdPick;
  String? _error;

  @override
  void initState() {
    super.initState();
    _limitCtrl.text = widget.editing == null
        ? ''
        : (widget.editing!.limitMinor ~/ 100).toString();
    _annualFeeCtrl.text = widget.editing == null
        ? ''
        : widget.editing!.annualFeeMinor > 0
            ? (widget.editing!.annualFeeMinor ~/ 100).toString()
            : '';
    _statementDay = widget.editing?.statementDay ?? 5;
    _dueDay = widget.editing?.dueDay ?? 25;
    _feeRenewalDate = widget.editing?.feeRenewalDate != null
        ? AppDate.parseKey(widget.editing!.feeRenewalDate!)
        : null;
  }

  @override
  void dispose() {
    _nicknameCtrl.dispose();
    _bankCtrl.dispose();
    _last4Ctrl.dispose();
    _limitCtrl.dispose();
    super.dispose();
  }

  bool get _editing => widget.editing != null;

  /// Maps the dropdown pick to an account id; -1 means "create new" (done
  /// in [_save] so both paths share one creation site).
  Future<int?> _resolveAccountId(List<Account> accounts) async {
    final pick = _accountIdPick;
    if (pick != null && pick > 0) return pick;
    if (pick == -1) return -1;
    if (widget.editing != null) return widget.editing!.accountId;
    // New card, nothing picked: fall back to the only card account, else
    // create one named after the card.
    final cardAccounts = [
      for (final a in accounts)
        if (a.type == AccountType.card) a,
    ];
    if (cardAccounts.length == 1) return cardAccounts.single.id;
    return -1;
  }

  Future<void> _save() async {
    final nickname = _nicknameCtrl.text.trim();
    final bank = _bankCtrl.text.trim();
    final last4 = _last4Ctrl.text.trim();
    final limit = Money.parse(_limitCtrl.text);
    final annualFee = Money.parse(_annualFeeCtrl.text);
    if (nickname.isEmpty) {
      setState(() => _error = 'Give the card a name');
      return;
    }
    if (bank.isEmpty) {
      setState(() => _error = 'Enter the bank name');
      return;
    }
    if (last4.length != 4 || int.tryParse(last4) == null) {
      setState(() => _error = 'Last 4 must be exactly 4 digits');
      return;
    }
    if (limit <= 0) {
      setState(() => _error = 'Enter the credit limit');
      return;
    }
    setState(() => _error = null);

    final cardRepo = ref.read(cardRepoProvider);
    final accounts = await ref.read(accountsOnceProvider.future);
    var accountId = await _resolveAccountId(accounts);
    int? createdAccountId;
    if (accountId == -1) {
      // "Create new card account" picked (or nothing sensible to reuse).
      createdAccountId = await ref.read(accountRepoProvider).create(
            AccountsCompanion.insert(
              name: nickname,
              type: AccountType.card,
              emoji: '💳',
              colorValue: 0xFF5B63F3,
              createdAt: DateTime.now().millisecondsSinceEpoch,
            ),
          );
      accountId = createdAccountId;
    }
    if (accountId == null) {
      setState(() => _error = 'Pick the card account');
      return;
    }

    final editing = widget.editing;
    int? createdCardId;
    if (editing == null) {
      createdCardId = await cardRepo.createCard(
        nickname: nickname,
        bank: bank,
        last4: last4,
        limitMinor: limit,
        statementDay: _statementDay,
        dueDay: _dueDay,
        accountId: accountId,
        annualFeeMinor: annualFee,
        feeRenewalDate: _feeRenewalDate != null
            ? AppDate.dateKey(_feeRenewalDate!)
            : null,
      );
    } else {
      await cardRepo.updateCard(
        editing,
        nickname: nickname,
        bank: bank,
        last4: last4,
        limitMinor: limit,
        statementDay: _statementDay,
        dueDay: _dueDay,
        accountId: accountId,
        annualFeeMinor: annualFee,
        feeRenewalDate: _feeRenewalDate != null
            ? AppDate.dateKey(_feeRenewalDate!)
            : null,
      );
    }
    // Saving can create a fresh card account — refresh the snapshot so the
    // next editor / pay-bill sheet sees it within the same session.
    ref.invalidate(accountsOnceProvider);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (createdCardId != null) {
      // Shared create + Undo: removes the new card and, when this save also
      // created its dedicated card account, that account too (if still unused).
      final container = ProviderScope.containerOf(context, listen: false);
      final cardId = createdCardId;
      Navigator.of(context).pop();
      showCreatedWithUndo(
        messenger: messenger,
        createdMessage: 'Card added',
        undoneMessage: 'Card removed',
        undo: () async {
          await cardRepo.deleteCard(cardId);
          if (createdAccountId != null) {
            await container
                .read(accountRepoProvider)
                .deleteIfUnused(createdAccountId);
          }
          return true;
        },
        onUndone: () {
          container.invalidate(cardsViewProvider);
          container.invalidate(accountsOnceProvider);
        },
      );
    } else {
      Navigator.of(context).pop();
      showSnack(messenger, snack('Card updated'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accounts = ref.watch(accountsOnceProvider).value ?? const <Account>[];
    final cardAccounts = [
      for (final a in accounts)
        if (a.type == AccountType.card) a,
    ];

    // Live date preview from the current day picks.
    final now = DateTime.now();
    final nextStmt = CardMath.nextStatementDate(now, _statementDay);
    final due = CardMath.dueDateForStatement(nextStmt, _dueDay);

    final currentAccount = widget.editing?.accountId;
    const newAccountPick = -1;

    // The dropdown's initialValue must always be one of its items.
    int initialAccount(List<Account> cardAccounts) {
      final pick = _accountIdPick;
      if (pick != null) {
        if (pick == newAccountPick) return newAccountPick;
        if (pick == currentAccount || cardAccounts.any((a) => a.id == pick)) {
          return pick;
        }
      }
      if (currentAccount != null) return currentAccount;
      if (cardAccounts.length == 1) return cardAccounts.single.id;
      return newAccountPick; // "create new" is always offered
    }

    final shownInitial = initialAccount(cardAccounts);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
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
                    _editing ? 'Edit card' : 'Add card',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _nicknameCtrl,
                    autofocus: !_editing,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Card name',
                      hintText: 'e.g. HDFC Millennia',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _last4Ctrl,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Last 4',
                      counterText: '',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bankCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Bank',
                hintText: 'e.g. HDFC Bank',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _limitCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Credit limit',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Text('Statement day (cycle closes this day)',
                style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final day in const [1, 5, 10, 15, 20, 25])
                  ChoiceChip(
                    label: Text('$day'),
                    selected: _statementDay == day,
                    onSelected: (_) => setState(() => _statementDay = day),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text('Bill due day',
                style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final day in const [1, 5, 10, 15, 20, 25])
                  ChoiceChip(
                    label: Text('$day'),
                    selected: _dueDay == day,
                    onSelected: (_) => setState(() => _dueDay = day),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // Annual fee + GST (18%)
            Text('Annual fee (incl. 18% GST)',
                style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextField(
              controller: _annualFeeCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: const InputDecoration(
                labelText: 'Annual fee (₹)',
                hintText: 'e.g. 500 for ₹500/yr',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
                helperText: 'GST (18%) is included in this amount',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _feeRenewalDate ?? DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(DateTime.now().year + 20, 12, 31),
                      );
                      if (picked != null) {
                        setState(() => _feeRenewalDate = picked);
                      }
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.event_outlined,
                              size: 20, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Fee renewal date',
                                  style: TextStyle(
                                    color: scheme.onSurfaceVariant,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  _feeRenewalDate != null
                                      ? AppDate.fmtDate(_feeRenewalDate!)
                                      : 'Pick date',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Live date preview — the core of the editor.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withAlpha(110),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(Icons.event_note_outlined,
                      size: 18, color: scheme.onPrimaryContainer),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Next statement ${AppDate.fmtDate(nextStmt)}'
                      ' · bill due ${AppDate.fmtDate(due)}',
                      style: TextStyle(
                          color: scheme.onPrimaryContainer,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: shownInitial,
              // Size to the field, not the widest account row.
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Card account',
                border: OutlineInputBorder(),
                helperText: 'Card spends are recorded on this account',
              ),
              items: [
                if (currentAccount != null)
                  DropdownMenuItem(
                    value: currentAccount,
                    child: Builder(builder: (context) {
                      Account? owned;
                      for (final a in accounts) {
                        if (a.id == currentAccount) owned = a;
                      }
                      return Text(
                          '${owned?.emoji ?? '💳'} ${owned?.name ?? 'Card'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis);
                    }),
                  ),
                for (final a in cardAccounts)
                  if (a.id != currentAccount)
                    DropdownMenuItem(
                      value: a.id,
                      child: Row(
                        children: [
                          EmojiIcon(a.emoji, label: a.name, size: 18),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(a.name,
                                maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                const DropdownMenuItem(
                  value: newAccountPick,
                  child: Row(
                    children: [
                      Icon(Icons.add, size: 18),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text('Create new card account',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ),
                ),
              ],
              onChanged: (v) => setState(() => _accountIdPick = v),
            ),
            const SizedBox(height: 12),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!,
                    style: TextStyle(
                        color: scheme.error,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('card-editor-save'),
                onPressed: _save,
                child: Text(_editing ? 'Save card' : 'Add card'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
