import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/providers.dart';
import '../budgets/budgets_providers.dart';
import 'csv_import_service.dart';
import 'csv_mapping_editor.dart';

String _csvErrorText(AppStrings s, CsvImportException e) {
  switch (e.code) {
    case 'csvInvalid':
      return s.csvInvalid;
    case 'csvEmpty':
      return s.csvEmpty;
    case 'csvMissingColumns':
      return s.csvMissingColumns;
    case 'csvNoAccounts':
      return s.csvNoAccounts;
    default:
      return e.message;
  }
}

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
    final s = AppStrings.of(context);
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: s.csvImportPickerTitle,
        type: FileType.custom,
        allowedExtensions: const ['csv'],
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = s.format('importPickerFailed', {'error': '$e'}),
        );
      }
      return;
    }
    if (files.isEmpty || !mounted) return;

    final file = files.single;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = s.format('importReadFileFailed', {'error': '$e'}),
        );
      }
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
          _error = s.format('csvImportReadCsvFailed', {'error': '$e'});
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
          _error = s.csvImportEmptyFile;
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
      final s = AppStrings.of(context);
      setState(() {
        _plan = null;
        _busy = false;
        _error = _csvErrorText(s, e);
      });
    } catch (e) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      setState(() {
        _plan = null;
        _busy = false;
        _error = s.format('csvImportReadCsvFailed', {'error': '$e'});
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
      setState(
        () => _error = AppStrings.of(context).csvImportChooseBeforeMap,
      );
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
      final s = AppStrings.of(context);
      final parts = <String>[
        s.format('importSnackImported', {'count': '${result.imported}'}),
        if (result.createdCategories > 0)
          s.format('importSnackNewCategories', {
            'count': '${result.createdCategories}',
          }),
      ];
      showSnack(
        ScaffoldMessenger.of(context),
        snack(
          '${parts.join(' · ')}.',
          action: result.imported > 0
              ? SnackBarAction(label: s.undo, onPressed: _undo)
              : null,
        ),
      );
    } on CsvImportException catch (e) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      setState(() {
        _busy = false;
        _error = _csvErrorText(s, e);
      });
    } catch (e) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      setState(() {
        _busy = false;
        _error = s.format('importImportFailed', {'error': '$e'});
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
    final s = AppStrings.of(context);
    showSnack(
      messenger,
      snack(s.format('importRemovedCount', {'count': '$removed'})),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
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
                Text(
                  s.importCsv,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.csvImportIntro,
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
                              s.importComplete,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '${[
                            s.format('importSnackAddedCount', {
                              'count': '${result.imported}',
                            }),
                            if (result.createdCategories > 0)
                              s.format('importSnackAddedCategories', {
                                'count': '${result.createdCategories}',
                              }),
                            if (result.skippedDuplicates > 0)
                              s.format('importSnackDuplicatesSkipped', {
                                'count': '${result.skippedDuplicates}',
                              }),
                          ].join(', ')}.',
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
                              child: Text(s.importUndoImport),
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
                  decoration: InputDecoration(
                    labelText: s.csvImportPresetLabel,
                    border: const OutlineInputBorder(),
                    helperText: s.csvImportPresetHelper,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: autoKey,
                      child: Text(s.csvImportAutoDetect),
                    ),
                    for (final preset in presets)
                      DropdownMenuItem(
                        value: preset.key,
                        child: Text(
                          preset.name +
                              (preset.builtIn ? '' : s.importCustomSuffix),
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
                          ? s.csvImportEditMapping
                          : s.csvImportCustomiseColumns,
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
                      _fileName ?? s.csvImportChooseFile,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      _fileName == null
                          ? s.importTapBrowse
                          : s.importTapDifferentFile,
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
                    s.importReading,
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
                                ? s.format('importReadyCount', {
                                    'count': '${plan.importCount}',
                                  })
                                : s.importNothingToImport,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _StatRow(
                            label: s.csvImportRowsInFile,
                            value: '${plan.totalRows}',
                          ),
                          if (plan.duplicateCount > 0)
                            _StatRow(
                              label: s.importAlreadyInApp,
                              value: s.format('importSkippedCount', {
                                'count': '${plan.duplicateCount}',
                              }),
                            ),
                          if (plan.errorCount > 0)
                            _StatRow(
                              label: s.csvImportRowsNeedFix,
                              value: s.format('importSkippedCount', {
                                'count': '${plan.errorCount}',
                              }),
                              danger: true,
                            ),
                          if (plan.newCategories.isNotEmpty)
                            _StatRow(
                              label: s.csvImportNewCategories,
                              value: plan.newCategories.join(', '),
                            ),
                          for (final entry in plan.fallbackAccounts.entries)
                            _StatRow(
                              label: s.csvImportUnknownAccountRows,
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
                            title: Text(s.importSkipDuplicates),
                            subtitle: Text(s.importSkipDuplicatesSubtitle),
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
                          ? s.importOneTransaction
                          : s.format('importNTransactions', {
                              'count': '${plan.importCount}',
                            }),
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
                        s.csvImportFooter,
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
