import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/snack.dart';
import '../settings/theme_controller.dart' show settingsStoreProvider;
import 'ai_assist.dart';
import 'attachment_store.dart';
import 'doc_extractor.dart';
import 'doc_models.dart';
import 'doc_ocr_service.dart';
import 'doc_review_screen.dart';
import 'image_quality_checker.dart';

/// The confirmed result of a scan. Persistence is the caller's job; the flow
/// never writes a loan or an asset by itself.
class DocumentImportOutcome {
  final ExtractionResult result;
  final LoanDraft? loan;
  final AssetDraft? asset;
  final StoredAttachment? attachment;

  /// True when the user chose "Edit in form" on the review screen.
  final bool editInForm;

  /// Derived fields the user confirmed on the review screen.
  final Set<String> verifiedDerived;

  const DocumentImportOutcome({
    required this.result,
    this.loan,
    this.asset,
    this.attachment,
    this.editInForm = false,
    this.verifiedDerived = const {},
  });
}

/// Opens the privacy-first scan flow: pick photos/PDF/paste text, read on-device,
/// review every field, then hand back a confirmed draft.
class DocumentScanSheet extends ConsumerStatefulWidget {
  final DocTarget target;
  final Future<void> Function(DocumentImportOutcome outcome) onConfirmed;
  final bool keepCopyAllowed;
  final String? initialPastedText;

  const DocumentScanSheet({
    super.key,
    required this.target,
    required this.onConfirmed,
    this.keepCopyAllowed = true,
    this.initialPastedText,
  });

  static Future<void> show(
    BuildContext context, {
    required DocTarget target,
    required Future<void> Function(DocumentImportOutcome outcome) onConfirmed,
    bool keepCopyAllowed = true,
    String? initialPastedText,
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
        initialPastedText: initialPastedText,
      ),
    );
  }

  @override
  ConsumerState<DocumentScanSheet> createState() => _DocumentScanSheetState();
}

enum _Source { camera, gallery, pdf, paste }

class _PageItem {
  final XFile file;
  final ImageQualityReport quality;

  _PageItem({required this.file, required this.quality});
}

class _DocumentScanSheetState extends ConsumerState<DocumentScanSheet> {
  ScanCancellation _cancel = ScanCancellation();
  bool _scanning = false;
  String _progress = '';
  double? _progressValue;
  String? _error;

  final List<_PageItem> _stagedPages = [];
  Uint8List? _pdfBytes;
  String? _pdfName;
  bool _passwordRequired = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialPastedText != null &&
        widget.initialPastedText!.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _extractAndReview([
          OcrPageText(
            text: widget.initialPastedText!,
            script: 'pasted',
            pageNumber: 1,
          ),
        ]);
      });
    }
  }

  Future<void> _pick(_Source source) async {
    _cancel = ScanCancellation();
    setState(() => _error = null);
    try {
      if (source == _Source.paste) {
        await _showPasteDialog();
        return;
      }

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
        final bytes = await file.readAsBytes();
        final quality = ImageQualityChecker.analyzeBytes(bytes);
        setState(() {
          _stagedPages.add(_PageItem(file: file, quality: quality));
        });
      } else {
        final files = await picker.pickMultiImage(
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 90,
        );
        if (files.isEmpty) return;
        for (final f in files) {
          final bytes = await f.readAsBytes();
          final quality = ImageQualityChecker.analyzeBytes(bytes);
          _stagedPages.add(_PageItem(file: f, quality: quality));
        }
        setState(() {});
      }
    } on DocumentScanException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not open that document: $e');
      }
    }
  }

  Future<void> _showPasteDialog() async {
    final clipData = await Clipboard.getData(Clipboard.kTextPlain);
    final initialText = clipData?.text ?? '';
    if (!mounted) return;

    final textCtrl = TextEditingController(text: initialText);
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste document text'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: textCtrl,
            maxLines: 8,
            autofocus: true,
            decoration: const InputDecoration(
              hintText:
                  'Paste the letter/statement text from email or WhatsApp…',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text),
            child: const Text('Extract'),
          ),
        ],
      ),
    );
    textCtrl.dispose();

    if (text != null && text.trim().isNotEmpty) {
      await _extractAndReview([
        OcrPageText(text: text.trim(), script: 'pasted', pageNumber: 1),
      ]);
    }
  }

  Future<void> _startScanningStagedPages() async {
    if (_stagedPages.isEmpty) return;
    setState(() {
      _scanning = true;
      _error = null;
      _passwordRequired = false;
      _pdfBytes = null;
      _pdfName = null;
      _progress = 'Reading the pages…';
      _progressValue = null;
    });
    try {
      final pages = await ref
          .read(documentOcrServiceProvider)
          .recognizeImages(
            _stagedPages.map((p) => p.file).toList(),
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
      await _extractAndReview(pages);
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
      _stagedPages.clear();
      _pdfBytes = bytes;
      _pdfName = name;
      _progress = 'Reading PDF document…';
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
      await _extractAndReview(pages);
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

  Future<void> _extractAndReview(List<OcrPageText> pages) async {
    if (!mounted) return;
    setState(() {
      _progress = 'Finding loan fields…';
      _progressValue = null;
    });
    var result = await compute(_extractDocument, pages);
    if (!mounted) return;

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
        setState(() => _progress = 'Double-checking fields…');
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
    if (!mounted) return;
    if (outcome == null) {
      // The only way out of the review without a result is the explicit close
      // button (drag and barrier taps are disabled). Say so instead of leaving
      // the user on a scan sheet that looks like nothing happened.
      showSnack(
        ScaffoldMessenger.of(context),
        snack('Scan cancelled — nothing was added'),
      );
      return;
    }

    StoredAttachment? attachment;
    if (outcome.keepCopy) {
      try {
        final store = ref.read(attachmentStoreProvider);
        if (_stagedPages.isNotEmpty) {
          final file = _stagedPages.first.file;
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
            SnackBar(content: Text('Encrypted copy not saved: $e')),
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
        editInForm: outcome.editInForm,
        verifiedDerived: outcome.verifiedDerived,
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
          'The document text (with PAN, Aadhaar, account numbers masked) '
          'will be sent once to your configured backend to improve extraction accuracy. '
          'The raw image is never sent. You can disable this anytime in Settings.',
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
                setState(() => _error = 'Scan cancelled.');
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
                            ? 'Scan loan sanction letter'
                            : 'Scan asset document',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Processed 100% on this phone. PAN, Aadhaar, account numbers '
                  'are masked automatically.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 16),

                // Multi-page staging tray if images are picked
                if (_stagedPages.isNotEmpty) ...[
                  Text(
                    'Document Pages (${_stagedPages.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 120,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: _stagedPages.length + 1,
                      itemBuilder: (ctx, idx) {
                        if (idx == _stagedPages.length) {
                          return Container(
                            width: 90,
                            margin: const EdgeInsets.only(right: 8),
                            decoration: BoxDecoration(
                              border: Border.all(color: scheme.outlineVariant),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: InkWell(
                              onTap: () => _pick(_Source.camera),
                              borderRadius: BorderRadius.circular(12),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.add_a_photo_outlined,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Add page',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }

                        final item = _stagedPages[idx];
                        final q = item.quality;

                        return Container(
                          width: 90,
                          margin: const EdgeInsets.only(right: 8),
                          child: Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.file(
                                  File(item.file.path),
                                  width: 90,
                                  height: 120,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _stagedPages.removeAt(idx);
                                    });
                                  },
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: Colors.black54,
                                      shape: BoxShape.circle,
                                    ),
                                    padding: const EdgeInsets.all(4),
                                    child: const Icon(
                                      Icons.close,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                              if (q.hasIssues)
                                Positioned(
                                  bottom: 4,
                                  left: 4,
                                  right: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: palette.warning.withValues(
                                        alpha: 0.9,
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      q.isBlurry
                                          ? 'Blurry'
                                          : (q.hasGlare
                                                ? 'Glare'
                                                : 'Quality issue'),
                                      style: const TextStyle(
                                        fontSize: 9,
                                        color: Colors.black,
                                        fontWeight: FontWeight.bold,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _startScanningStagedPages,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(
                      'Read ${_stagedPages.length} ${_stagedPages.length == 1 ? "page" : "pages"}',
                    ),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (!supported)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: palette.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'On-device OCR is available on Android and iOS.',
                      style: TextStyle(color: palette.warning, height: 1.4),
                    ),
                  )
                else if (_stagedPages.isEmpty) ...[
                  _SourceTile(
                    icon: Icons.photo_camera_outlined,
                    title: 'Take a photo / scan page',
                    subtitle: 'Capture sanction letter page with camera',
                    onTap: () => _pick(_Source.camera),
                  ),
                  _SourceTile(
                    icon: Icons.photo_library_outlined,
                    title: 'Choose photo pages',
                    subtitle: 'Select multi-page images from gallery',
                    onTap: () => _pick(_Source.gallery),
                  ),
                  _SourceTile(
                    icon: Icons.picture_as_pdf_outlined,
                    title: 'Choose PDF document',
                    subtitle: 'Scanned or digital PDF sanction letter',
                    onTap: () => _pick(_Source.pdf),
                  ),
                  _SourceTile(
                    icon: Icons.paste_outlined,
                    title: 'Paste document text',
                    subtitle: 'Paste copied text from email or WhatsApp',
                    onTap: () => _pick(_Source.paste),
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
          'On-device · strictly private',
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

ExtractionResult _extractDocument(List<OcrPageText> pages) =>
    const DocumentExtractor().extract(pages);
