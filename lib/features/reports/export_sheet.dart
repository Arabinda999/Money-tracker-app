import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formatting/app_date.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import 'export_service.dart';
import 'reports_providers.dart';

/// Opens the export bottom sheet. [month] / [year] anchor the "this month"
/// and "this year" options to whatever the Reports tab is showing.
Future<void> showExportSheet(
  BuildContext context, {
  DateTime? month,
  int? year,
  ExportRangeKind initialRange = ExportRangeKind.month,
}) {
  final now = DateTime.now();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AppMotion.sheet(context),
    builder: (_) => ExportSheet(
      month: month ?? DateTime(now.year, now.month, 1),
      year: year ?? now.year,
      initialRange: initialRange,
    ),
  );
}

class ExportSheet extends ConsumerStatefulWidget {
  final DateTime month;
  final int year;
  final ExportRangeKind initialRange;
  const ExportSheet({
    super.key,
    required this.month,
    required this.year,
    required this.initialRange,
  });

  @override
  ConsumerState<ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends ConsumerState<ExportSheet> {
  late ExportRangeKind _range = widget.initialRange;
  ExportFormat _format = ExportFormat.pdf;
  bool _busy = false;
  String? _error;
  ExportResult? _result;
  String? _savedTo;

  ExportRequest get _request => ExportRequest(
        format: _format,
        range: _range,
        anchorMonth: widget.month,
        anchorYear: widget.year,
      );

  /// Builds the export file in app temp storage and shows the result card.
  /// Sharing or saving to a user-chosen location happens from the card.
  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _savedTo = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result =
          await ref.read(reportExportServiceProvider).export(_request);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
      });
      if (result.mimeType == 'application/octet-stream') {
        // Backup export - show result sheet
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          sheetAnimationStyle: AppMotion.sheet(context),
          builder: (_) => BackupExportResultSheet(
            filePath: result.path,
            onDone: () {
              Navigator.pop(context);
              Navigator.pop(context);
            },
          ),
        );
      } else {
        // CSV/PDF export - keep existing behavior
        // Show the result card
        setState(() {
          _busy = false;
          _result = result;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Export failed: $e';
      });
      showSnack(
        messenger,
        snack('Could not export — $e', duration: const Duration(seconds: 6)),
      );
    }
  }
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
      _savedTo = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result =
          await ref.read(reportExportServiceProvider).export(_request);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Export failed: $e';
      });
      showSnack(
        messenger,
        snack('Could not export — $e', duration: const Duration(seconds: 6)),
      );
    }
  }

  Future<void> _share() async {
    final result = _result;
    if (result == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(result.path, mimeType: result.mimeType)],
          subject: 'Dhan Diary — ${result.title}',
          text: '${result.title} · ${result.rangeLabel}\n'
              '${result.rowCount} ${result.rowCount == 1 ? 'transaction' : 'transactions'} · amounts in INR (₹)',
        ),
      );
      if (!mounted) return;
      setState(() => _busy = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Share failed: $e';
      });
      showSnack(
        messenger,
        snack('Could not share — $e', duration: const Duration(seconds: 6)),
      );
    }
  }

  /// Lets the user pick where to save the file (SAF on Android) via the
  /// system save dialog, instead of only offering a temp-file share.
  Future<void> _saveToDevice() async {
    final result = _result;
    if (result == null || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await File(result.path).readAsBytes();
      final uri = await FilePicker.saveFile(
        fileName: result.fileName,
        bytes: bytes,
        mimeType: result.mimeType,
        dialogTitle: 'Save ${result.fileName}',
      );
      if (!mounted) return;
      if (uri == null) {
        // Cancelled — keep the result card as-is.
        setState(() => _busy = false);
        return;
      }
      final where = _displayUri(uri);
      setState(() {
        _busy = false;
        _savedTo = where;
      });
      showSnack(messenger, snack('Saved · $where'));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Save failed: $e';
      });
      showSnack(
        messenger,
        snack('Could not save — $e', duration: const Duration(seconds: 6)),
      );
    }
  }

  String _displayUri(Uri uri) {
    if (uri.scheme == 'file') return uri.toFilePath();
    final decoded = Uri.decodeComponent(uri.toString());
    // Android SAF returns long content:// URIs; the trailing document name is
    // the most useful part to show in a snackbar.
    final lastSlash = decoded.lastIndexOf('/');
    if (decoded.startsWith('content:') && lastSlash >= 0) {
      final tail = decoded.substring(lastSlash + 1);
      return tail.replaceFirst('document/', '').replaceFirst('primary:', '');
    }
    return decoded;
  }

  String get _rangeLabel => switch (_range) {
        ExportRangeKind.month => AppDate.fmtMonthYear(widget.month),
        ExportRangeKind.year => '1 Jan – 31 Dec ${widget.year}',
        ExportRangeKind.all => 'Everything, up to today',
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isPdf = _format == ExportFormat.pdf;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.ios_share_rounded,
                    color: scheme.onPrimaryContainer,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Export report',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        'Build it, then share or save it to your device',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'FORMAT',
              style: _labelStyle(scheme),
            ),
            const SizedBox(height: 8),
            SegmentedButton<ExportFormat>(
              segments: [
                ButtonSegment(
                  value: ExportFormat.pdf,
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: Text(AppStrings.of(context).text('pdf')),
                ),
                ButtonSegment(
                  value: ExportFormat.csv,
                  icon: const Icon(Icons.table_chart_outlined, size: 18),
                  label: Text(AppStrings.of(context).text('csv')),
                ),
              ],
              selected: {_format},
              showSelectedIcon: false,
              onSelectionChanged: _busy
                  ? null
                  : (sel) => setState(() {
                        _format = sel.first;
                        _result = null;
                        _savedTo = null;
                      }),
            ),
            const SizedBox(height: 16),
            Text(AppStrings.of(context).text('range'), style: _labelStyle(scheme)),
            const SizedBox(height: 8),
            SegmentedButton<ExportRangeKind>(
              segments: [
                ButtonSegment(
                  value: ExportRangeKind.month,
                  label: Text(AppStrings.of(context).text('exportMonth')),
                ),
                ButtonSegment(
                  value: ExportRangeKind.year,
                  label: Text(AppStrings.of(context).text('exportYear')),
                ),
                ButtonSegment(
                  value: ExportRangeKind.all,
                  label: Text(AppStrings.of(context).text('exportEverything')),
                ),
              ],
              selected: {_range},
              showSelectedIcon: false,
              onSelectionChanged: _busy
                  ? null
                  : (sel) => setState(() {
                        _range = sel.first;
                        _result = null;
                        _savedTo = null;
                      }),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.date_range_outlined,
                    size: 17,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _rangeLabel,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isPdf
                        ? 'A4 PDF, ready to share or save'
                        : 'Excel-compatible CSV (UTF-8 BOM, not .xlsx)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    isPdf
                        ? 'Income, spending, savings, category split, '
                            'month-by-month table, top merchants and highlights.'
                        : 'Date, type, category, account, amount, note and '
                            'merchant — CSV with a UTF-8 BOM so Excel shows ₹ '
                            'correctly. No .xlsx writer.',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11.5,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        size: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Exports always contain real amounts. Privacy mode '
                          'hides figures on screen only.',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 10.5,
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.danger,
                  fontSize: 12,
                ),
              ),
            ],
            if (_result != null) ...[
              const SizedBox(height: 14),
              _ResultCard(
                result: _result!,
                savedTo: _savedTo,
                busy: _busy,
                onShare: _share,
                onSaveToDevice: _saveToDevice,
              ),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _busy ? null : _export,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              icon: _busy && _result == null
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : Icon(
                      _result == null
                          ? Icons.ios_share_rounded
                          : Icons.refresh_rounded,
                      size: 20,
                    ),
              label: Text(
                _busy && _result == null
                    ? 'Preparing…'
                    : _result == null
                        ? 'Export ${_format == ExportFormat.pdf ? 'PDF' : 'CSV'}'
                        : 'Rebuild ${_format == ExportFormat.pdf ? 'PDF' : 'CSV'}',
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Creates ${_fileNameHint()} in app temp storage. '
              'Share it, or save it to a folder of your choice.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fileNameHint() {
    final base = switch (_range) {
      ExportRangeKind.month =>
        'arabinda-money-${widget.month.year}-'
            '${widget.month.month.toString().padLeft(2, '0')}',
      ExportRangeKind.year => 'arabinda-money-${widget.year}',
      ExportRangeKind.all => 'arabinda-money-all-<date>',
    };
    return '$base.${_format.name}';
  }

  TextStyle? _labelStyle(ColorScheme scheme) => TextStyle(
        color: scheme.onSurfaceVariant,
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      );
}

/// Shown after a file is built: surfaces the row count, file name and the
/// location of the built file, then offers Share and Save-to-device (SAF).
class _ResultCard extends StatelessWidget {
  final ExportResult result;
  final String? savedTo;
  final bool busy;
  final VoidCallback onShare;
  final VoidCallback onSaveToDevice;

  const _ResultCard({
    required this.result,
    required this.savedTo,
    required this.busy,
    required this.onShare,
    required this.onSaveToDevice,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('export-result-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.success,
                size: 18,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${result.title} ready',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${result.rowCount} '
            '${result.rowCount == 1 ? 'row' : 'rows'} · ${result.fileName}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          SelectableText(
            savedTo ?? result.path,
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 10.5,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            savedTo != null
                ? 'Saved to device'
                : 'Temporary copy in app storage — share it or save it to a folder',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: busy ? null : onShare,
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: const Text('Share'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy ? null : onSaveToDevice,
                  icon: const Icon(Icons.save_alt_rounded, size: 18),
                  label: const Text('Save to device'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
