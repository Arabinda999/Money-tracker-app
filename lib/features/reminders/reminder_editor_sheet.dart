import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart' show Reminder;
import '../../data/providers.dart';
import '../../domain/models/enums.dart';
import '../../domain/models/reminder_math.dart';
import '../settings/theme_controller.dart';
import 'reminder_ui.dart';
import 'reminders_providers.dart';

/// Create / edit a reminder. Everything the scheduler needs is captured here:
/// title, kind, amount, one date, a time, lead days and a repeat rule.
class ReminderEditorSheet extends ConsumerStatefulWidget {
  final Reminder? editing;
  final DateTime? initialDate;
  final String? linkType;
  final int? linkId;
  final String? initialTitle;
  final int? initialAmount;

  const ReminderEditorSheet({
    super.key,
    this.editing,
    this.initialDate,
    this.linkType,
    this.linkId,
    this.initialTitle,
    this.initialAmount,
  });

  static Future<void> show(
    BuildContext context, {
    Reminder? editing,
    DateTime? initialDate,
    String? linkType,
    int? linkId,
    String? initialTitle,
    int? initialAmount,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (_) => ReminderEditorSheet(
        editing: editing,
        initialDate: initialDate,
        linkType: linkType,
        linkId: linkId,
        initialTitle: initialTitle,
        initialAmount: initialAmount,
      ),
    );
  }

  @override
  ConsumerState<ReminderEditorSheet> createState() =>
      _ReminderEditorSheetState();
}

class _ReminderEditorSheetState extends ConsumerState<ReminderEditorSheet> {
  late final TextEditingController _titleCtrl =
      TextEditingController(text: widget.editing?.title ?? widget.initialTitle ?? '');
  late final TextEditingController _amountCtrl = TextEditingController(
    text: widget.editing != null
        ? (widget.editing!.amountMinor > 0
            ? (widget.editing!.amountMinor ~/ 100).toString()
            : '')
        : widget.initialAmount != null && widget.initialAmount! > 0
            ? (widget.initialAmount! ~/ 100).toString()
            : '',
  );

  late ReminderKind _kind = widget.editing?.kind ?? ReminderKind.custom;
  late DateTime _dueDate = widget.editing != null
      ? ReminderMath.parseDateKey(widget.editing!.dueDate)
      : ReminderMath.dateOnly(widget.initialDate ?? DateTime.now());
  late TimeOfDay _time = widget.editing != null
      ? TimeOfDay.fromDateTime(
          ReminderMath.parseTime(widget.editing!.dueTime))
      : const TimeOfDay(hour: 9, minute: 0);
  late final Set<int> _leads = widget.editing != null
      ? ReminderMath.parseLeads(widget.editing!.leads).toSet()
      : {1, 0};
  late RepeatKind _repeat = widget.editing?.repeat ?? RepeatKind.once;
  late bool _isActive = widget.editing?.isActive ?? true;

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  String get _timeKey => '${_time.hour.toString().padLeft(2, '0')}:'
      '${_time.minute.toString().padLeft(2, '0')}';

  bool get _editing => widget.editing != null;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 10, 12, 31),
    );
    if (picked != null) setState(() => _dueDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _save() async {
    final t = AppStrings.of(context);
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _error = t.reminderNameRequired);
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    final repo = ref.read(reminderRepoProvider);
    final amount = Money.parse(_amountCtrl.text);
    final editing = widget.editing;
    if (editing == null) {
      await repo.create(
        title: title,
        kind: _kind,
        dueDate: _dueDate,
        amountMinor: amount,
        dueTime: _timeKey,
        leads: _leads.toList(),
        repeat: _repeat,
        linkType: widget.linkType,
        linkId: widget.linkId,
      );
    } else {
      await repo.updateFields(
        id: editing.id,
        title: title,
        kind: _kind,
        dueDate: _dueDate,
        amountMinor: amount,
        dueTime: _timeKey,
        leads: _leads.toList(),
        repeat: _repeat,
        isActive: _isActive,
        linkType: editing.linkType,
        linkId: editing.linkId,
      );
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop();
    showSnack(
      ScaffoldMessenger.of(context),
      snack(_editing ? t.reminderUpdated : t.reminderAdded),
    );
  }

  Future<void> _delete() async {
    final editing = widget.editing;
    if (editing == null) return;
    final t = AppStrings.of(context);
    final repo = ref.read(reminderRepoProvider);
    final messenger = ScaffoldMessenger.of(context);
    await repo.delete(editing.id);
    if (!mounted) return;
    Navigator.of(context).pop();
    HapticFeedback.mediumImpact();
    showSnack(
      messenger,
      snack(
        t.reminderDeleted,
        action: SnackBarAction(
          label: t.undo,
          onPressed: () => repo.restore(editing),
        ),
      ),
    );
  }

  Future<void> _sendTest() async {
    final editing = widget.editing;
    if (editing == null) return;
    final t = AppStrings.of(context);
    final privacy = ref.read(themeControllerProvider).privacyMode;
    await ref.read(reminderSchedulerProvider).showTest(
          editing,
          privacy: privacy,
        );
    if (!mounted) return;
    showSnack(
      ScaffoldMessenger.of(context),
      snack(t.reminderTestSent),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppStrings.of(context);
    final scheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.of(context).size.height * 0.92;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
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
                      _editing ? t.reminderEdit : t.reminderNew,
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
              const SizedBox(height: 4),
              TextField(
                controller: _titleCtrl,
                autofocus: !_editing,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: t.reminderNameLabel,
                  hintText: t.reminderNameHint,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth > 420;
                  final kindField = DropdownButtonFormField<ReminderKind>(
                    initialValue: _kind,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: t.loanType,
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      for (final kind in ReminderKind.values)
                        DropdownMenuItem(
                          value: kind,
                          child: Text(
                            '${kind.emoji}  ${kind.label(t)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _kind = v);
                    },
                  );
                  final amountField = TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    decoration: InputDecoration(
                      labelText: t.upiMandatesAmountLabel,
                      prefixText: '₹ ',
                      border: const OutlineInputBorder(),
                    ),
                  );
                  if (!wide) {
                    return Column(
                      children: [
                        kindField,
                        const SizedBox(height: 12),
                        amountField,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(flex: 3, child: kindField),
                      const SizedBox(width: 10),
                      Expanded(flex: 2, child: amountField),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PickerTile(
                      icon: Icons.event_outlined,
                      label: t.reminderDueDate,
                      value: AppDate.fmtDate(_dueDate),
                      onTap: _pickDate,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _PickerTile(
                      icon: Icons.schedule_outlined,
                      label: t.reminderRemindAt,
                      value: _time.format(context),
                      onTap: _pickTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _FieldLabel(t.reminderRemindMe),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final lead in ReminderMath.leadOptions)
                    FilterChip(
                      label: Text(ReminderMath.leadLabel(lead)),
                      selected: _leads.contains(lead),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _leads.add(lead);
                          } else if (_leads.length > 1) {
                            _leads.remove(lead);
                          }
                        });
                      },
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _FieldLabel(t.reminderRepeat),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final repeat in RepeatKind.values)
                    ChoiceChip(
                      label: Text(repeat.shortLabel(t)),
                      selected: _repeat == repeat,
                      onSelected: (_) => setState(() => _repeat = repeat),
                    ),
                ],
              ),
              if (_repeat == RepeatKind.untilPaid) ...[
                const SizedBox(height: 8),
                Text(
                  t.reminderUntilPaidHint,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
                title: Text(t.reminderActive),
                subtitle: Text(
                  _isActive
                      ? t.reminderActiveOn(_time.format(context))
                      : t.reminderActiveOff,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Color(0xFFE5484D),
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
                  label: Text(_editing ? t.saveChanges : t.reminderAddButton),
                ),
              ),
              if (_editing) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _sendTest,
                        icon: const Icon(Icons.notifications_active_outlined,
                            size: 18),
                        label: Text(t.reminderTest),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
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
    return InkWell(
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
    );
  }
}
