import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/upi_mandate.dart';
import 'upi_mandate_ui.dart';

/// Create / edit a UPI autopay mandate (roadmap B6).
///
/// Also used to review a statement-derived suggestion first: the merchant and
/// amount are prefilled, and nothing is tracked until the user saves.
class UpiMandateEditorSheet extends ConsumerStatefulWidget {
  final UpiMandateSchedule? editing;
  final String? initialMerchant;
  final int? initialAmountMinor;
  final bool isFromStatement;

  const UpiMandateEditorSheet({
    super.key,
    this.editing,
    this.initialMerchant,
    this.initialAmountMinor,
    this.isFromStatement = false,
  });

  static Future<void> show(
    BuildContext context, {
    UpiMandateSchedule? editing,
    String? initialMerchant,
    int? initialAmountMinor,
    bool isFromStatement = false,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => UpiMandateEditorSheet(
        editing: editing,
        initialMerchant: initialMerchant,
        initialAmountMinor: initialAmountMinor,
        isFromStatement: isFromStatement,
      ),
    );
  }

  @override
  ConsumerState<UpiMandateEditorSheet> createState() =>
      _UpiMandateEditorSheetState();
}

class _UpiMandateEditorSheetState extends ConsumerState<UpiMandateEditorSheet> {
  late final TextEditingController _merchantCtrl = TextEditingController(
    text: widget.editing?.merchant ?? widget.initialMerchant ?? '',
  );
  late final TextEditingController _amountCtrl = TextEditingController(
    text: _amountText(
      widget.editing != null
          ? widget.editing!.amountMinor
          : widget.initialAmountMinor,
    ),
  );
  late final TextEditingController _noteCtrl = TextEditingController(
    text: widget.editing?.note ?? '',
  );

  late MandateFrequency _frequency =
      widget.editing?.frequency ?? MandateFrequency.monthly;
  late DateTime _anchorDate = widget.editing != null
      ? AppDate.parseKey(widget.editing!.anchorDateKey)
      : AppDate.civil(DateTime.now());
  late bool _isActive = widget.editing?.isActive ?? true;

  bool _saving = false;
  String? _error;

  static String _amountText(int? minor) {
    if (minor == null || minor <= 0) return '';
    final rupees = minor ~/ 100;
    final paise = minor % 100;
    return paise == 0
        ? '$rupees'
        : '$rupees.${paise.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _merchantCtrl.dispose();
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  bool get _editing => widget.editing != null;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchorDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 20, 12, 31),
    );
    if (picked != null && mounted) {
      HapticFeedback.selectionClick();
      setState(() => _anchorDate = AppDate.civil(picked));
    }
  }

  Future<void> _save() async {
    final t = AppStrings.of(context);
    final merchant = _merchantCtrl.text.trim();
    if (merchant.isEmpty) {
      setState(() => _error = t.upiMandatesMerchantRequired);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final repo = ref.read(upiMandateRepoProvider);
    final amount = Money.parse(_amountCtrl.text).abs();
    final note = _noteCtrl.text.trim();
    final editing = widget.editing;
    try {
      if (editing == null) {
        await repo.create(
          merchant: merchant,
          amountMinor: amount,
          frequency: _frequency,
          anchorDate: _anchorDate,
          note: note.isEmpty ? null : note,
          isActive: _isActive,
          isFromStatement: widget.isFromStatement,
        );
      } else {
        await repo.updateFields(
          id: editing.id,
          merchant: merchant,
          amountMinor: amount,
          frequency: _frequency,
          anchorDate: _anchorDate,
          note: note.isEmpty ? null : note,
          isActive: _isActive,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = t.upiMandatesSaveFailed;
      });
      return;
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    navigator.pop();
    showSnack(
      messenger,
      snack(_editing ? t.upiMandatesUpdated : t.upiMandatesSaved),
    );
  }

  Future<void> _delete() async {
    final editing = widget.editing;
    if (editing == null) return;
    final t = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final dialogT = AppStrings.of(ctx);
        return AlertDialog(
          title: Text(t.upiMandatesDeleteConfirmTitle),
          content: Text(t.upiMandatesDeleteConfirmBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(dialogT.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(dialogT.delete),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await ref.read(upiMandateRepoProvider).delete(editing.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = t.upiMandatesSaveFailed);
      return;
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    navigator.pop();
    showSnack(messenger, snack(t.upiMandatesDeleted));
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.of(context).size.height * 0.92;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _editing
                          ? t.upiMandatesEditorEdit
                          : t.upiMandatesEditorNew,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t.close,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              TextField(
                controller: _merchantCtrl,
                autofocus: !_editing,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: t.upiMandatesMerchantLabel,
                  hintText: t.upiMandatesMerchantHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                decoration: InputDecoration(
                  labelText: t.upiMandatesAmountLabel,
                  prefixText: '₹ ',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              _FieldLabel(t.upiMandatesFrequencyLabel),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final frequency in MandateFrequency.values)
                    ChoiceChip(
                      label: Text(frequency.label(t)),
                      selected: _frequency == frequency,
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _frequency = frequency);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              _PickerTile(
                icon: Icons.event_outlined,
                label: t.upiMandatesAnchorLabel,
                value: AppDate.fmtDate(_anchorDate),
                onTap: _pickDate,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isActive,
                onChanged: (v) {
                  HapticFeedback.selectionClick();
                  setState(() => _isActive = v);
                },
                title: Text(t.upiMandatesActiveSwitch),
                subtitle: Text(
                  _isActive ? t.upiMandatesActiveOn : t.upiMandatesActiveOff,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _noteCtrl,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: t.upiMandatesNoteLabel,
                  hintText: t.upiMandatesNoteHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(
                    color: scheme.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: const Icon(Icons.check_rounded, size: 20),
                  label: Text(_editing ? t.save : t.upiMandatesAdd),
                ),
              ),
              if (_editing) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _delete,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(t.delete),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      value,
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
    );
  }
}
