import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import 'csv_mapping_presets.dart';

/// Date formats understood by [CsvImportService].
const csvDateFormats = <String>[
  'yyyy-MM-dd',
  'dd/MM/yyyy',
  'dd-MM-yyyy',
  'dd/MM/yy',
  'dd-MM-yy',
];

/// Opens the column-mapping editor. Returns the preset that was saved, or
/// `null` when the sheet was dismissed or the preset was deleted.
Future<CsvMappingPreset?> showCsvMappingEditor(
  BuildContext context, {
  required List<String> columns,
  CsvMappingPreset? initial,
  required Future<void> Function(CsvMappingPreset preset) onSave,
  Future<void> Function(CsvMappingPreset preset)? onDelete,
}) {
  return showModalBottomSheet<CsvMappingPreset?>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => CsvMappingEditorSheet(
      columns: columns,
      initial: initial,
      onSave: onSave,
      onDelete: onDelete,
    ),
  );
}

/// Bottom sheet that lets the user map CSV columns to transaction fields and
/// save the mapping as a reusable preset.
class CsvMappingEditorSheet extends StatefulWidget {
  final List<String> columns;
  final CsvMappingPreset? initial;
  final Future<void> Function(CsvMappingPreset preset) onSave;
  final Future<void> Function(CsvMappingPreset preset)? onDelete;

  const CsvMappingEditorSheet({
    super.key,
    required this.columns,
    this.initial,
    required this.onSave,
    this.onDelete,
  });

  @override
  State<CsvMappingEditorSheet> createState() => _CsvMappingEditorSheetState();
}

class _CsvMappingEditorSheetState extends State<CsvMappingEditorSheet> {
  late final TextEditingController _name;
  late int _dateCol;
  late int _typeCol;
  late int _amountCol;
  late int _accountCol;
  late int? _categoryCol;
  late int? _toAccountCol;
  late int? _noteCol;
  late int? _merchantCol;
  late String _dateFormat;
  late bool _hasHeader;
  bool _busy = false;
  String? _error;

  bool get _editingCustom => widget.initial != null && !widget.initial!.builtIn;

  bool get _hasEnoughColumns => widget.columns.length >= 4;

  bool get _valid =>
      _hasEnoughColumns && _name.text.trim().isNotEmpty && !_busy;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final maxIndex = widget.columns.isEmpty ? 0 : widget.columns.length - 1;
    int clamp(int? value, int fallback) {
      if (value == null || value < 0) return fallback;
      return value > maxIndex ? fallback : value;
    }

    _name = TextEditingController(
      text: _editingCustom ? initial!.name : '',
    )..addListener(() => setState(() {}));
    _dateCol = clamp(initial?.dateColumn, 0);
    _typeCol = clamp(initial?.typeColumn, widget.columns.length > 1 ? 1 : 0);
    _amountCol = clamp(initial?.amountColumn, widget.columns.length > 2 ? 2 : 0);
    _accountCol =
        clamp(initial?.accountColumn, widget.columns.length > 3 ? 3 : 0);
    // Optional columns may point past the end of a smaller file (the built-in
    // "App Export" preset maps note/merchant to columns 7 and 8). Drop those
    // instead of handing the dropdown a value it has no item for.
    int? optional(int? value) {
      if (value == null || value < 0 || value > maxIndex) return null;
      return value;
    }

    _categoryCol = optional(initial?.categoryColumn);
    _toAccountCol = optional(initial?.toAccountColumn);
    _noteCol = optional(initial?.noteColumn);
    _merchantCol = optional(initial?.merchantColumn);
    _dateFormat = csvDateFormats.contains(initial?.dateFormat)
        ? initial!.dateFormat
        : csvDateFormats.first;
    _hasHeader = initial?.hasHeader ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String _label(int index) {
    if (!_hasHeader) return 'Column ${index + 1}';
    if (index < 0 || index >= widget.columns.length) return 'Column ${index + 1}';
    final label = widget.columns[index].trim();
    return label.isEmpty ? 'Column ${index + 1}' : label;
  }

  Future<void> _save() async {
    if (!_valid) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final initial = widget.initial;
    final preset = CsvMappingPreset(
      name: _name.text.trim(),
      key: _editingCustom
          ? initial!.key
          : 'custom_${DateTime.now().millisecondsSinceEpoch}',
      dateColumn: _dateCol,
      typeColumn: _typeCol,
      amountColumn: _amountCol,
      accountColumn: _accountCol,
      categoryColumn: _categoryCol,
      toAccountColumn: _toAccountCol,
      noteColumn: _noteCol,
      merchantColumn: _merchantCol,
      dateFormat: _dateFormat,
      hasHeader: _hasHeader,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    );
    try {
      await widget.onSave(preset);
      if (!mounted) return;
      Navigator.of(context).pop(preset);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not save this preset: $e';
      });
    }
  }

  Future<void> _delete() async {
    final initial = widget.initial;
    final onDelete = widget.onDelete;
    if (initial == null || onDelete == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('Delete preset?'),
        content: Text('“${initial.name}” will be removed from this device.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey('csv_preset_delete_confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await onDelete(initial);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not delete this preset: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Column mapping',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tell the app which column holds each field, then save the '
                  'mapping so the next import is one tap.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('csv_preset_name'),
                  controller: _name,
                  enabled: !_busy,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Preset name',
                    hintText: 'e.g. HDFC savings CSV',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('First row is a header'),
                  subtitle: const Text(
                    'Skip the first row when it contains column names',
                  ),
                  value: _hasHeader,
                  onChanged: _busy ? null : (v) => setState(() => _hasHeader = v),
                ),
                if (!_hasEnoughColumns) ...[
                  const SizedBox(height: 8),
                  const Text(
                    'This file has fewer than four columns, so it cannot be '
                    'mapped to Date, Type, Amount and Account.',
                    key: ValueKey('csv_preset_too_few_columns'),
                    style: TextStyle(
                      color: AppColors.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                _columnField(
                  key: 'csv_preset_date',
                  label: 'Date column',
                  value: _dateCol,
                  onChanged: (v) => setState(() => _dateCol = v!),
                  required: true,
                ),
                _columnField(
                  key: 'csv_preset_type',
                  label: 'Type column',
                  value: _typeCol,
                  onChanged: (v) => setState(() => _typeCol = v!),
                  required: true,
                ),
                _columnField(
                  key: 'csv_preset_amount',
                  label: 'Amount column',
                  value: _amountCol,
                  onChanged: (v) => setState(() => _amountCol = v!),
                  required: true,
                ),
                _columnField(
                  key: 'csv_preset_account',
                  label: 'Account column',
                  value: _accountCol,
                  onChanged: (v) => setState(() => _accountCol = v!),
                  required: true,
                ),
                _columnField(
                  key: 'csv_preset_category',
                  label: 'Category column',
                  value: _categoryCol,
                  onChanged: (v) => setState(() => _categoryCol = v),
                ),
                _columnField(
                  key: 'csv_preset_to_account',
                  label: 'To-account column (transfers)',
                  value: _toAccountCol,
                  onChanged: (v) => setState(() => _toAccountCol = v),
                ),
                _columnField(
                  key: 'csv_preset_note',
                  label: 'Note column',
                  value: _noteCol,
                  onChanged: (v) => setState(() => _noteCol = v),
                ),
                _columnField(
                  key: 'csv_preset_merchant',
                  label: 'Merchant column',
                  value: _merchantCol,
                  onChanged: (v) => setState(() => _merchantCol = v),
                ),
                const SizedBox(height: 4),
                DropdownButtonFormField<String>(
                  key: const ValueKey('csv_preset_date_format'),
                  initialValue: _dateFormat,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Date format',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final format in csvDateFormats)
                      DropdownMenuItem(value: format, child: Text(format)),
                  ],
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _dateFormat = v ?? _dateFormat),
                ),
                const SizedBox(height: 12),
                Text(
                  'Type must read Expense, Income or Transfer. Amounts are '
                  'positive numbers; the type column decides the direction.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11.5,
                    height: 1.45,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    key: const ValueKey('csv_preset_error'),
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('csv_preset_save'),
                  onPressed: _valid ? _save : null,
                  icon: const Icon(Icons.save_outlined),
                  label: Text(
                    _editingCustom ? 'Save changes' : 'Save preset',
                  ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
                if (_editingCustom && widget.onDelete != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const ValueKey('csv_preset_delete'),
                    onPressed: _busy ? null : _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete preset'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      foregroundColor: AppColors.danger,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _columnField({
    required String key,
    required String label,
    required int? value,
    required ValueChanged<int?> onChanged,
    bool required = false,
  }) {
    // A file with no readable columns leaves the dropdowns with no items, so
    // never hand them a value in that case.
    final safeValue = widget.columns.isEmpty ? null : value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<int?>(
        key: ValueKey(key),
        initialValue: safeValue,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          if (!required)
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('None'),
            ),
          for (var i = 0; i < widget.columns.length; i++)
            DropdownMenuItem<int?>(
              value: i,
              child: Text(
                '${i + 1} · ${_label(i)}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: _busy ? null : onChanged,
      ),
    );
  }
}
