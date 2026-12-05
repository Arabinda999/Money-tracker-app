import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart';
import '../../data/db/db.dart';
import '../../domain/models/enums.dart';

/// Records one "money I lent" / "money I borrowed" entry in [PersonLedger].
///
/// Kept intentionally small: name, amount, optional note and date. It does not
/// post an expense (lending is not spending) — it is a receivable/payable that
/// the Loans & Cards tab lists separately.
class PersonLedgerSheet extends ConsumerStatefulWidget {
  final LedgerDirection direction;

  const PersonLedgerSheet({super.key, required this.direction});

  static Future<void> show(
    BuildContext context, {
    required LedgerDirection direction,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => PersonLedgerSheet(direction: direction),
    );
  }

  @override
  ConsumerState<PersonLedgerSheet> createState() => _PersonLedgerSheetState();
}

class _PersonLedgerSheetState extends ConsumerState<PersonLedgerSheet> {
  final _nameCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  DateTime _date = DateTime.now();
  String? _error;

  bool get _lent => widget.direction == LedgerDirection.lent;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    final amount = Money.parse(_amountCtrl.text);
    if (name.isEmpty) {
      setState(() => _error = 'Who is this with?');
      return;
    }
    if (amount <= 0) {
      setState(() => _error = 'Enter an amount');
      return;
    }
    final note = _noteCtrl.text.trim();
    final db = ref.read(dbProvider);
    final messenger = ScaffoldMessenger.of(context);
    await db.into(db.personLedger).insert(
          PersonLedgerCompanion.insert(
            personName: name,
            direction: widget.direction,
            amountMinor: amount,
            dateKey: AppDate.dateKey(_date),
            note: Value(note.isEmpty ? null : note),
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
    HapticFeedback.selectionClick();
    if (!mounted) return;
    Navigator.of(context).pop();
    showSnack(
      messenger,
      snack('${_lent ? 'Lent' : 'Borrowed'} ${Money.inr(amount)} · $name'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final title = _lent ? 'Money lent' : 'Money borrowed';
    final hint = _lent ? 'Who owes you?' : 'Who do you owe?';

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  _lent ? Icons.call_made_rounded : Icons.call_received_rounded,
                  color: scheme.primary,
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: 'Person', hintText: hint),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(
                labelText: 'Amount',
                prefixText: '₹ ',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(AppDate.fmtDate(_date)),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Text(_error!, style: TextStyle(color: scheme.error)),
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('person-ledger-save'),
                onPressed: _save,
                child: Text('Record $title'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
