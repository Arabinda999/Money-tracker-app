import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../settings/theme_controller.dart' show settingsStoreProvider;
import 'ai_assist.dart';
import 'attachment_store.dart';
import 'doc_extractor.dart';
import 'doc_models.dart';
import 'doc_ocr_service.dart';
import 'doc_review_screen.dart';

/// The confirmed result of a scan. Persistence is the caller's job; the flow
/// never writes a loan or an asset by itself.
class DocumentImportOutcome {
  final ExtractionResult result;
  final LoanDraft? loan;
  final AssetDraft? asset;
  final StoredAttachment? attachment;

  const DocumentImportOutcome({
    required this.result,
    this.loan,
    this.asset,
    this.attachment,
  });
}

/// Opens the privacy-first scan flow: pick a photo/PDF, read it on-device,
/// review every field, then hand a confirmed draft back.
class DocumentScanSheet extends ConsumerStatefulWidget {
  final DocTarget target;
  final Future<void> Function(DocumentImportOutcome outcome) onConfirmed;
  final bool keepCopyAllowed;

  const DocumentScanSheet({
    super.key,
    required this.target,
    required this.onConfirmed,
    this.keepCopyAllowed = true,
  });

  static Future<void> show(
    BuildContext context, {
    required DocTarget target,
    required Future<void> Function(DocumentImportOutcome outcome) onConfirmed,
    bool keepCopyAllowed = true,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DocumentScanSheet(
        target: target,
        onConfirmed: onConfirmed,
        keepCopyAllowed: keepCopyAllowed,
      ),
    );
  }

  @override
  ConsumerState<DocumentScanSheet> createState() => _DocumentScanSheetState();
}

enum _Source { camera, gallery, pdf }

class _DocumentScanSheetState extends ConsumerState<DocumentScanSheet> {
  ScanCancellation _cancel = ScanCancellation();
  bool _scanning = false;
  String _progress = '';
  double? _progressValue;
  String? _error;

  List<XFile> _images = const [];
  Uint8List? _pdfBytes;
  String? _pdfName;
  bool _passwordRequired = false;

  Future<void> _pick(_Source source) async {
    _cancel = ScanCancellation();
    setState(() => _error = null);
    try {
      if (source == _Source.pdf) {
        final files = await FilePicker.pickFiles(
          dialogTitle: 'Choose a loan or asset document',
          type: FileType.custom,
          allowedExtensions: const ['pdf'],
        );
        if (files.isEmpty) return;
        final file = files.single;
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) {
          throw const DocumentScanException('That file is empty.');
        }
        await _scanPdf(bytes, name: file.name);
        return;
      }

      final picker = ImagePicker();
      if (source == _Source.camera) {
        final file = await picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 90,
        );
        if (file == null) return;
        await _scanImages([file]);
      } else {
        final files = await picker.pickMultiImage(
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 90,
        );
        if (files.isEmpty) return;
        await _scanImages(files);
      }
    } on DocumentScanException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not open that document: $e');
      }
    }
  }

  Future<void> _scanImages(List<XFile> files) async {
    setState(() {
      _scanning = true;
      _error = null;
      _passwordRequired = false;
      _images = files;
      _pdfBytes = null;
      _pdfName = null;
      _progress = 'Reading the document…';
      _progressValue = null;
    });
    try {
      final pages = await ref
          .read(documentOcrServiceProvider)
          .recognizeImages(
            files,
            cancellation: _cancel,
            onProgress: (p) {
              if (mounted) {
                setState(() {
                  _progress = p.label;
                  _progressValue = p.value;
                });
              }
            },
          );
      await _extractAndReview(pages.map((p) => p.text).join('\n\n'));
    } on DocumentScanException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Scan failed: $e');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _scanPdf(
    Uint8List bytes, {
    required String name,
    String? password,
  }) async {
    setState(() {
      _scanning = true;
      _error = null;
      _passwordRequired = false;
      _images = const [];
      _pdfBytes = bytes;
      _pdfName = name;
      _progress = 'Reading PDF text…';
      _progressValue = null;
    });
    try {
      final pages = await ref
          .read(documentOcrServiceProvider)
          .extractPdf(
            bytes,
            password: password,
            cancellation: _cancel,
            onProgress: (p) {
              if (mounted) {
                setState(() {
                  _progress = p.label;
                  _progressValue = p.value;
                });
              }
            },
          );
      await _extractAndReview(pages.map((p) => p.text).join('\n\n'));
    } on DocumentScanException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _passwordRequired = e.passwordRequired;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Scan failed: $e');
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _extractAndReview(String text) async {
    if (!mounted) return;
    setState(() {
      _progress = 'Finding the important fields…';
      _progressValue = null;
    });
    // Pure CPU work - keep the UI thread free.
    var result = await compute(_extractDocument, text);
    if (!mounted) return;

    // Optional assist: never on by default, only with an explicit consent and
    // only when the build has an endpoint configured. The local result is
    // always kept if the assist is declined or fails.
    final assist = ref.read(docAiAssistProvider);
    if (assist.isConfigured) {
      final store = ref.read(settingsStoreProvider);
      var consented = store.docAiConsent;
      if (!consented) {
        final allow = await _askAiConsent();
        if (allow) {
          await store.setDocAiConsent(true);
          consented = true;
        }
      }
      if (consented) {
        setState(() => _progress = 'Double-checking the fields.');
        final refined = await assist.refine(result, consented: true);
        if (refined != null) result = refined;
        if (!mounted) return;
      }
    }

    if (!mounted) return;

    final outcome = await DocumentReviewScreen.show(
      context,
      result: result,
      keepCopyAllowed: widget.keepCopyAllowed,
    );
    if (outcome == null || !mounted) return;

    StoredAttachment? attachment;
    if (outcome.keepCopy) {
      try {
        final store = ref.read(attachmentStoreProvider);
        if (_images.isNotEmpty) {
          final file = _images.first;
          attachment = await store.store(
            await file.readAsBytes(),
            mimeType: 'image/jpeg',
            extension: _extensionOf(file.path),
          );
        } else if (_pdfBytes != null) {
          attachment = await store.store(
            _pdfBytes!,
            mimeType: 'application/pdf',
            extension: 'pdf',
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('The encrypted copy was not saved: $e')),
          );
        }
      }
    }

    await widget.onConfirmed(
      DocumentImportOutcome(
        result: outcome.result,
        loan: outcome.loan,
        asset: outcome.asset,
        attachment: attachment,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _askAiConsent() async {
    if (!mounted) return false;
    final allow = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Use optional AI assist?'),
        content: const Text(
          'The text of this document — with PAN, Aadhaar, card numbers, CVVs '
          'and full account numbers already masked — will be sent once to the '
          'configured helper to improve the transcription. The document image '
          'is never sent. You can turn this off any time in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    return allow ?? false;
  }

  String _extensionOf(String path) {
    final name = path.split(Platform.pathSeparator).last;
    final dot = name.lastIndexOf('.');
    return dot < 0 ? 'jpg' : name.substring(dot + 1).toLowerCase();
  }

  Future<void> _askPassword() async {
    final bytes = _pdfBytes;
    if (bytes == null) return;
    final ctrl = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Password-protected PDF'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'PDF password'),
          onSubmitted: (v) => Navigator.of(ctx).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('Unlock'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (password != null && password.isNotEmpty) {
      await _scanPdf(
        bytes,
        name: _pdfName ?? 'document.pdf',
        password: password,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final supported = ref.watch(documentOcrSupportedProvider);

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: _scanning
          ? _ScanningView(
              progress: _progress,
              value: _progressValue,
              onCancel: () {
                _cancel.cancel();
                setState(() => _error = 'Scan cancelled. Nothing was saved.');
              },
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.document_scanner_outlined,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.target == DocTarget.loan
                            ? 'Scan a loan document'
                            : 'Scan an asset document',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'The photo or PDF is read entirely on this phone. Nothing '
                  'is uploaded, and PAN, Aadhaar, CVVs and full account '
                  'numbers are masked before anything is kept.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),
                if (!supported)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'On-device OCR is available on Android and iOS. On this '
                      'platform you can still add the details manually.',
                      style: TextStyle(color: palette.warning, height: 1.4),
                    ),
                  )
                else ...[
                  _SourceTile(
                    icon: Icons.photo_camera_outlined,
                    title: 'Take a photo',
                    subtitle: 'One page, held flat in good light',
                    onTap: () => _pick(_Source.camera),
                  ),
                  _SourceTile(
                    icon: Icons.photo_library_outlined,
                    title: 'Choose photos',
                    subtitle: 'Select one or more pages from the gallery',
                    onTap: () => _pick(_Source.gallery),
                  ),
                  _SourceTile(
                    icon: Icons.picture_as_pdf_outlined,
                    title: 'Choose a PDF',
                    subtitle: 'Reads the text layer; no upload',
                    onTap: () => _pick(_Source.pdf),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _error!,
                          style: TextStyle(
                            color: palette.danger,
                            height: 1.4,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (_passwordRequired)
                          TextButton.icon(
                            onPressed: _askPassword,
                            icon: const Icon(Icons.lock_open_rounded),
                            label: const Text('Enter PDF password'),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
    );
  }
}

class _SourceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _SourceTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _ScanningView extends StatelessWidget {
  final String progress;
  final double? value;
  final VoidCallback onCancel;

  const _ScanningView({
    required this.progress,
    required this.value,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 20),
        SizedBox(
          width: 44,
          height: 44,
          child: CircularProgressIndicator(value: value),
        ),
        const SizedBox(height: 18),
        Text(progress, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(
          'On-device · nothing is uploaded',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        TextButton(onPressed: onCancel, child: const Text('Cancel scan')),
        const SizedBox(height: 10),
      ],
    );
  }
}

/// Top-level for `compute`, so the extractor runs off the UI isolate.
ExtractionResult _extractDocument(String text) =>
    const DocumentExtractor().extract(text);
