import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../../data/db/app_database.dart' show Account;
import '../../data/providers.dart';
import '../budgets/budgets_providers.dart';
import 'csv_import_service.dart';
import 'pdf_import_service.dart';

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

String _pdfErrorText(AppStrings s, PdfImportException e) {
  switch (e.code) {
    case 'pdfEmpty':
      return s.pdfEmpty;
    case 'pdfNotPdf':
      return s.pdfNotPdf;
    case 'pdfNoText':
      return s.pdfNoText;
    case 'pdfFontEncoding':
      return s.pdfFontEncoding;
    case 'pdfPassword':
      return s.pdfPassword;
    case 'pdfReadError':
      return s.format('pdfReadError', {'error': e.detail ?? ''});
    case 'pdfNoAccount':
      return s.pdfNoAccount;
    case 'pdfNoRows':
      return s.pdfNoRows;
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

Future<void> showPdfImportSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => const _PdfImportSheet(),
  );
}

class _PdfImportSheet extends ConsumerStatefulWidget {
  const _PdfImportSheet();

  @override
  ConsumerState<_PdfImportSheet> createState() => _PdfImportSheetState();
}

class _PdfImportSheetState extends ConsumerState<_PdfImportSheet> {
  String? _fileName;
  Uint8List? _bytes;
  int? _accountId;
  String? _presetKey;
  CsvImportPlan? _plan;
  CsvImportResult? _result;
  String? _error;
  bool _busy = false;
  bool _skipDuplicates = true;

  int? _effectiveAccountId(List<Account> accounts) {
    if (_accountId != null) return _accountId;
    if (accounts.isEmpty) return null;
    return accounts
        .firstWhere((a) => !a.isArchived, orElse: () => accounts.first)
        .id;
  }

  Future<void> _pickFile() async {
    final s = AppStrings.of(context);
    final List<PlatformFile> files;
    try {
      files = await FilePicker.pickFiles(
        dialogTitle: s.pdfImportPickerTitle,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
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

    setState(() {
      _fileName = file.name;
      _bytes = bytes;
      _result = null;
      _plan = null;
      _busy = true;
      _error = null;
    });
    await _buildPlan();
  }

  Future<void> _buildPlan({
    int? accountId,
    String? password,
    String? presetKey,
  }) async {
    final bytes = _bytes;
    if (bytes == null) return;
    final accounts =
        ref.read(accountsOnceProvider).asData?.value ?? const <Account>[];
    final id = accountId ?? _effectiveAccountId(accounts);
    if (id == null) {
      setState(() {
        _plan = null;
        _busy = false;
        _error = AppStrings.of(context).pdfImportCreateAccount;
      });
      return;
    }

    final presetStore = ref.read(bankLayoutPresetStoreProvider);
    final preset = presetStore.getByKey(presetKey ?? _presetKey ?? 'generic');

    try {
      final plan = await ref
          .read(pdfImportServiceProvider)
          .prepare(
            bytes,
            accountId: id,
            skipDuplicates: _skipDuplicates,
            password: password,
            preset: preset,
          );
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _busy = false;
        _error = null;
        if (presetKey != null) _presetKey = presetKey;
      });
    } on PdfPasswordException {
      if (!mounted) return;
      // Show password dialog.
      final provided = await _showPasswordDialog();
      if (provided != null && mounted) {
        setState(() => _busy = true);
        await _buildPlan(
          accountId: accountId,
          password: provided,
          presetKey: presetKey,
        );
      } else {
        if (!mounted) return;
        setState(() {
          _plan = null;
          _busy = false;
          _error = AppStrings.of(context).pdfImportPasswordRequired;
        });
      }
    } on PdfImportException catch (e) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      setState(() {
        _plan = null;
        _busy = false;
        _error = _pdfErrorText(s, e);
      });
    } catch (e) {
      if (!mounted) return;
      final s = AppStrings.of(context);
      setState(() {
        _plan = null;
        _busy = false;
        _error = s.format('pdfImportReadFailed', {'error': '$e'});
      });
    }
  }

  Future<String?> _showPasswordDialog() async {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      animationStyle: AppMotion.dialog(context),
      builder: (dialogContext) {
        final s = AppStrings.of(dialogContext);
        return AlertDialog(
          title: Text(s.pdfImportPasswordTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.pdfImportPasswordBody),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: s.pdfImportPasswordLabel,
                  border: const OutlineInputBorder(),
                ),
                autofocus: true,
                onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
              child: Text(s.pdfImportUnlock),
            ),
          ],
        );
      },
    );
  }

  Future<void> _selectAccount(int? accountId) async {
    setState(() {
      _accountId = accountId;
      _plan = null;
      _busy = true;
      _error = null;
    });
    await _buildPlan(accountId: accountId);
  }

  Future<void> _selectPreset(String? presetKey) async {
    setState(() {
      _presetKey = presetKey;
      _plan = null;
      _busy = true;
      _error = null;
    });
    await _buildPlan(presetKey: presetKey);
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
    final messenger = ScaffoldMessenger.of(context);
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
        _bytes = null;
        _fileName = null;
        _busy = false;
      });
      final s = AppStrings.of(context);
      final parts = <String>[
        s.format('importSnackImported', {'count': '${result.imported}'}),
        if (result.skippedDuplicates > 0)
          s.format('importSnackDuplicatesSkipped', {
            'count': '${result.skippedDuplicates}',
          }),
      ];
      showSnack(
        messenger,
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
    final accountsAsync = ref.watch(accountsOnceProvider);
    final accounts = accountsAsync.asData?.value ?? const <Account>[];
    final selectedAccount = _effectiveAccountId(accounts);
    final plan = _plan;
    final result = _result;
    final presetStore = ref.watch(bankLayoutPresetStoreProvider);
    final presets = presetStore.read();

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
                  s.pdfImportTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  s.pdfImportIntro,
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
                DropdownButtonFormField<int>(
                  initialValue: selectedAccount,
                  decoration: InputDecoration(
                    labelText: s.pdfImportStatementAccount,
                    border: const OutlineInputBorder(),
                  ),
                  items: [
                    for (final account in accounts)
                      DropdownMenuItem(
                        value: account.id,
                        child: Text(account.name),
                      ),
                  ],
                  onChanged: _busy ? null : _selectAccount,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _presetKey ?? 'generic',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: s.pdfImportBankLayout,
                    border: const OutlineInputBorder(),
                    helperText: s.pdfImportBankLayoutHelper,
                  ),
                  items: [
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
                  onChanged: _busy ? null : _selectPreset,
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
                        Icons.picture_as_pdf_outlined,
                        color: scheme.onPrimaryContainer,
                        size: 22,
                      ),
                    ),
                    title: Text(
                      _fileName ?? s.pdfImportChooseFile,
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
                    key: const ValueKey('pdf_import_error'),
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
                            label: s.pdfImportRowsInStatement,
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
                              label: s.pdfImportRowsCouldNotRead,
                              value: s.format('importSkippedCount', {
                                'count': '${plan.errorCount}',
                              }),
                              danger: true,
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
                    key: const ValueKey('pdf_import_button'),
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
                        s.pdfImportFooter,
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
