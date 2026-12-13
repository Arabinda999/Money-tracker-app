import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../budgets/budgets_providers.dart';
import 'csv_import_service.dart';
import 'csv_mapping_editor.dart';

Future<void> showCsvImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const _CsvImportSheet(),
  );
}

class _CsvImportSheet extends ConsumerStatefulWidget {
  const _CsvImportSheet();

  @override
  ConsumerState<_CsvImportSheet> createState() => _CsvImportSheetState();
}

class _CsvImportSheetState extends ConsumerState<_CsvImportSheet> {
  String? _fileName;
  String? _source;
  String? _presetKey;
  CsvImportPlan? _plan;
  CsvImportResult? _result;
  String? _error;
  bool _busy = false;
  bool _skipDuplicates = true;

  Future<void> _pickFile() async {
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: 'Choose a CSV statement',
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
    } catch (e) {
      if (mounted)
        setState(() => _error = 'Could not open the file picker: $e');
      return;
    }
    if (files.isEmpty || !mounted) return;

    final file = files.single;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not read that file: $e');
      return;
    }
    if (!mounted) return;

    final String text;
    try {
      text = CsvImportService.decodeBytes(bytes);
    } catch (e) {
      if (mounted) {
        setState(() {
          _fileName = null;
          _source = null;
          _plan = null;
          _error = 'Could not read that CSV: $e';
        });
      }
      return;
    }
    if (text.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _fileName = null;
          _source = null;
          _plan = null;
          _error = 'That file is empty.';
        });
      }
      return;
    }

    setState(() {
      _fileName = file.name;
      _source = text;
      _result = null;
      _plan = null;
      _busy = true;
      _error = null;
    });
    await _buildPlan();
  }

  Future<void> _buildPlan() async {
    final source = _source;
    if (source == null) return;
    try {
      final presetStore = ref.read(csvMappingPresetStoreProvider);
      final preset = _presetKey == null
          ? null
          : presetStore.getByKey(_presetKey!);

      final plan = await ref
          .read(csvImportServiceProvider)
          .prepare(source, skipDuplicates: _skipDuplicates, preset: preset);
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _busy = false;
        _error = null;
      });
    } on CsvImportException catch (e) {
      if (!mounted) return;
      setState(() {
        _plan = null;
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _plan = null;
        _busy = false;
        _error = 'Could not read that CSV: $e';
      });
    }
  }

  Future<void> _selectPreset(String? presetKey) async {
    setState(() {
      _presetKey = presetKey;
      _plan = null;
      _busy = true;
      _error = null;
    });
    await _buildPlan();
  }

  Future<void> _customiseColumns() async {
    final source = _source;
    if (source == null) {
      setState(() => _error = 'Choose a CSV file before mapping its columns.');
      return;
    }
    final store = ref.read(csvMappingPresetStoreProvider);
    final selected = _presetKey == null ? null : store.getByKey(_presetKey!);
    final isCustom = selected != null && !selected.builtIn;
    final saved = await showCsvMappingEditor(
      context,
      columns: CsvImportService.columnLabels(source),
      initial: selected,
      onSave: store.save,
      onDelete: isCustom ? (preset) => store.delete(preset.key) : null,
    );
    if (!mounted) return;

    if (saved != null) {
      setState(() {
        _presetKey = saved.key;
        _plan = null;
        _busy = true;
        _error = null;
      });
      await _buildPlan();
      return;
    }

    // The editor can also delete the selected custom preset.
    if (selected != null &&
        !selected.builtIn &&
        store.getByKey(selected.key) == null) {
      setState(() {
        _presetKey = null;
        _plan = null;
        _busy = true;
        _error = null;
      });
      await _buildPlan();
    }
  }

  Future<void> _toggleSkipDuplicates(bool value) async {
    setState(() {
      _skipDuplicates = value;
      _busy = true;
    });
    await _buildPlan();
  }

  Future<void> _import() async {
    final plan = _plan;
    if (plan == null || !plan.canImport) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await ref.read(csvImportServiceProvider).execute(plan);
      if (!mounted) return;
      ref.invalidate(expenseCategoriesProvider);
      setState(() {
        _result = result;
        _plan = null;
        _source = null;
        _fileName = null;
        _busy = false;
      });
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          'Imported ${result.imported} transactions'
          '${result.createdCategories > 0 ? ' · ${result.createdCategories} new categories' : ''}.',
          action: result.imported > 0
              ? SnackBarAction(label: 'Undo', onPressed: _undo)
              : null,
        ),
      );
    } on CsvImportException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not import those transactions: $e';
      });
    }
  }

  Future<void> _undo() async {
    final result = _result;
    if (result == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final removed = await ref.read(csvImportServiceProvider).undo(result);
    if (!mounted) return;
    ref.invalidate(expenseCategoriesProvider);
    setState(() => _result = null);
    showSnack(messenger, snack('Removed $removed imported transactions.'));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final plan = _plan;
    final result = _result;
    final presetStore = ref.watch(csvMappingPresetStoreProvider);
    final presets = presetStore.read();
    final selectedPreset = _presetKey == null
        ? null
        : presetStore.getByKey(_presetKey!);
    final selectedIsCustom = selectedPreset != null && !selectedPreset.builtIn;
    const autoKey = '__auto__';
    final activePresetKey = selectedPreset?.key ?? autoKey;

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
                  'Import from CSV',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Bring in transactions from a CSV file. Columns are detected '
                  'automatically (including separate debit/credit amounts) or '
                  'you can pick a preset. Nothing is uploaded.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 18),
                if (result != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.check_circle_outline,
                              color: scheme.onPrimaryContainer,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Import complete',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${result.imported} transactions added'
                          '${result.createdCategories > 0 ? ', ${result.createdCategories} categories created' : ''}'
                          '${result.skippedDuplicates > 0 ? ', ${result.skippedDuplicates} duplicates skipped' : ''}.',
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 12.5,
                            height: 1.45,
                          ),
                        ),
                        if (result.imported > 0)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _busy ? null : _undo,
                              child: const Text('Undo import'),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                DropdownButtonFormField<String>(
                  initialValue: activePresetKey,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'CSV format preset',
                    border: OutlineInputBorder(),
                    helperText:
                        'Pick a preset that matches your CSV export format',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: autoKey,
                      child: Text('Auto-detect columns'),
                    ),
                    for (final preset in presets)
                      DropdownMenuItem(
                        value: preset.key,
                        child: Text(
                          preset.name + (preset.builtIn ? '' : ' (custom)'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (value) =>
                            _selectPreset(value == autoKey ? null : value),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: const ValueKey('csv_import_customise'),
                    onPressed: _busy ? null : _customiseColumns,
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text(
                      selectedIsCustom
                          ? 'Edit column mapping'
                          : 'Customise columns',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.description_outlined,
                        color: scheme.onPrimaryContainer,
                        size: 22,
                      ),
                    ),
                    title: Text(
                      _fileName ?? 'Choose a CSV file',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      _fileName == null
                          ? 'Tap to browse your phone'
                          : 'Tap to choose a different file',
                    ),
                    trailing: const Icon(Icons.folder_open_outlined),
                    enabled: !_busy,
                    onTap: _busy ? null : _pickFile,
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    key: const ValueKey('csv_import_error'),
                    style: const TextStyle(
                      color: AppColors.danger,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (_busy) ...[
                  const SizedBox(height: 18),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  Text(
                    'Reading your statement…',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12.5,
                    ),
                  ),
                ],
                if (plan != null) ...[
                  const SizedBox(height: 16),
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan.canImport
                                ? '${plan.importCount} transactions ready'
                                : 'Nothing to import',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _StatRow(
                            label: 'Rows in file',
                            value: '${plan.totalRows}',
                          ),
                          if (plan.duplicateCount > 0)
                            _StatRow(
                              label: 'Already in the app',
                              value: '${plan.duplicateCount} skipped',
                            ),
                          if (plan.errorCount > 0)
                            _StatRow(
                              label: 'Rows that need fixing',
                              value: '${plan.errorCount} skipped',
                              danger: true,
                            ),
                          if (plan.newCategories.isNotEmpty)
                            _StatRow(
                              label: 'New categories',
                              value: plan.newCategories.join(', '),
                            ),
                          for (final entry in plan.fallbackAccounts.entries)
                            _StatRow(
                              label: 'Unknown account rows',
                              value: '${entry.value} → ${entry.key}',
                            ),
                          if (plan.errorSamples.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              plan.errorSamples.join('\n'),
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 11.5,
                                height: 1.45,
                              ),
                            ),
                          ],
                          const Divider(height: 24),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Skip duplicates'),
                            subtitle: const Text(
                              'Ignore rows that match a transaction already here',
                            ),
                            value: _skipDuplicates,
                            onChanged: _busy ? null : _toggleSkipDuplicates,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    key: const ValueKey('csv_import_button'),
                    onPressed: _busy || !plan.canImport ? null : _import,
                    icon: const Icon(Icons.download_done_outlined),
                    label: Text(
                      plan.importCount == 1
                          ? 'Import 1 transaction'
                          : 'Import ${plan.importCount} transactions',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 17,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Accounts and categories are matched by name. Unknown '
                        'accounts fall back to your first account; unknown '
                        'categories are created. Amounts are imported exactly '
                        'as written in the file.',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11.5,
                          height: 1.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  final bool danger;

  const _StatRow({
    required this.label,
    required this.value,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: danger ? AppColors.danger : scheme.onSurface,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
