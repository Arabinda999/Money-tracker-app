import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/formatting/money.dart';
import '../../core/widgets/snack.dart';
import '../quick_entry/quick_entry_sheet.dart';
import '../settings/theme_controller.dart';
import 'gst_invoice_parser.dart';
import 'gst_ocr_service.dart';
import 'gst_scan_service.dart';

/// Entry point: show the GST scanner screen.
Future<void> showGstScanScreen(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => const GstScanScreen()),
  );
}

/// Screen to pick/scan an invoice image, run OCR, and review the parsed fields.
class GstScanScreen extends ConsumerStatefulWidget {
  const GstScanScreen({super.key});

  @override
  ConsumerState<GstScanScreen> createState() => _GstScanScreenState();
}

class _GstScanScreenState extends ConsumerState<GstScanScreen> {
  bool _busy = false;
  String? _error;
  GstInvoice? _invoice;
  XFile? _pickedImage;
  Uint8List? _imageBytes;

  Future<void> _pickImage(ImageSource source) async {
    final picker = ImagePicker();
    try {
      final file = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;

      final bytes = await file.readAsBytes();
      setState(() {
        _pickedImage = file;
        _imageBytes = bytes;
        _invoice = null;
        _error = null;
        _busy = true;
      });
      await _scan(file, bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not pick image: $e';
      });
    }
    return;
  }

  Future<void> _scan(XFile file, Uint8List bytes) async {
    try {
      final invoice = await ref.read(gstScanServiceProvider).scanImage(file);
      if (!mounted) return;
      setState(() {
        _invoice = invoice;
        _busy = false;
      });
    } on GstOcrException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } on GstScanException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Scan failed: $e';
      });
    }
  }

  Future<void> _addAsExpense() async {
    final invoice = _invoice;
    if (invoice == null) {
      return;
    }

    final prefill = invoiceToPrefill(invoice);
    if (prefill == null) {
      if (!mounted) {
        return;
      }
      showSnack(
          ScaffoldMessenger.of(context), snack('Could not build a draft from this invoice.'));
      return;
    }

    if (!mounted) {
      return;
    }

    // Open Quick Entry over this screen (same pattern as SMS capture). The
    // sheet shows its own saved + Undo snackbar; we only track whether it
    // saved so a successful import returns the user to Settings.
    var saved = false;
    await QuickEntrySheet.show(
      context,
      prefill: prefill,
      onSaved: () async {
        saved = true;
      },
    );
    if (saved && mounted) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final invoice = _invoice;

    return Scaffold(
      appBar: AppBar(
        title: const Text('GST invoice scanner'),
        actions: [
          if (_pickedImage != null && !_busy && invoice != null)
            IconButton(
              tooltip: 'Re-scan',
              icon: const Icon(Icons.refresh_outlined),
              onPressed: () => _scan(_pickedImage!, _imageBytes!),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_pickedImage == null) ...[
                _PickerCard(
                  onCamera: () => _pickImage(ImageSource.camera),
                  onGallery: () => _pickImage(ImageSource.gallery),
                ),
              ] else ...[
                _ImagePreview(
                  bytes: _imageBytes,
                  onRetake: () => _pickImage(ImageSource.camera),
                  onRechoose: () => _pickImage(ImageSource.gallery),
                ),
                const SizedBox(height: 16),
                if (_busy) ...[
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        children: [
                          CircularProgressIndicator(),
                          SizedBox(height: 12),
                          Text('Reading invoice…'),
                        ],
                      ),
                    ),
                  ),
                ] else if (_error != null) ...[
                  _ErrorCard(message: _error!),
                ] else if (invoice != null) ...[
                  _ParsedCard(
                    invoice: invoice,
                    onAdd: _addAsExpense,
                  ),
                ] else ...[
                  const _EmptyResultCard(),
                ],
              ],
              const SizedBox(height: 16),
              _InfoBanner(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Initial card to pick camera or gallery.
class _PickerCard extends StatelessWidget {
  final VoidCallback onCamera;
  final VoidCallback onGallery;

  const _PickerCard({required this.onCamera, required this.onGallery});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: scheme.primary,
            ),
            const SizedBox(height: 12),
            const Text(
              'Scan a GST invoice',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Take a photo or choose an image. The app reads the text on this phone — nothing is uploaded.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 13.5,
                height: 1.45,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onCamera,
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Camera'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: onGallery,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Gallery'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the picked image with retake/rechoose actions.
class _ImagePreview extends StatelessWidget {
  final Uint8List? bytes;
  final VoidCallback onRetake;
  final VoidCallback onRechoose;

  const _ImagePreview({
    required this.bytes,
    required this.onRetake,
    required this.onRechoose,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          if (bytes != null)
            AspectRatio(
              aspectRatio: 4 / 3,
              child: Image.memory(bytes!, fit: BoxFit.cover),
            ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: onRetake,
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('Retake'),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: onRechoose,
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: const Text('Rechoose'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows an error with a retry hint.
class _ErrorCard extends StatelessWidget {
  final String message;

  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.error_outline, color: scheme.onErrorContainer),
                const SizedBox(width: 8),
                Text(
                  'Could not scan',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            const SizedBox(height: 8),
            Text(
              'Try a clearer photo with good lighting, or choose a different image.',
              style: TextStyle(
                color: scheme.onErrorContainer.withValues(alpha: 0.8),
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the parsed fields with an "Add as expense" button.
class _ParsedCard extends StatelessWidget {
  final GstInvoice invoice;
  final VoidCallback onAdd;

  const _ParsedCard({required this.invoice, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final fields = <_Field>[
      if (invoice.gstin != null)
        _Field('GSTIN', invoice.gstin!, Icons.badge_outlined),
      if (invoice.hsn != null)
        _Field('HSN/SAC', invoice.hsn!, Icons.tag_outlined),
      if (invoice.invoiceNumber != null)
        _Field('Invoice #', invoice.invoiceNumber.toString(), Icons.receipt_outlined),
      if (invoice.invoiceDate != null)
        _Field('Date', _formatDate(invoice.invoiceDate!), Icons.calendar_month_outlined),
      if (invoice.supplyType != null)
        _Field('Supply', invoice.supplyType!.toUpperCase(), Icons.swap_horiz_outlined),
      if (invoice.taxableAmountMinor != null)
        _Field('Taxable', _fmt(invoice.taxableAmountMinor!),
            Icons.attach_money_outlined,
            minor: invoice.taxableAmountMinor),
      if (invoice.cgstMinor != null)
        _Field('CGST', _fmt(invoice.cgstMinor!), Icons.percent_outlined,
            minor: invoice.cgstMinor),
      if (invoice.sgstMinor != null)
        _Field('SGST', _fmt(invoice.sgstMinor!), Icons.percent_outlined,
            minor: invoice.sgstMinor),
      if (invoice.igstMinor != null)
        _Field('IGST', _fmt(invoice.igstMinor!), Icons.percent_outlined,
            minor: invoice.igstMinor),
      if (invoice.totalTaxMinor != null)
        _Field('Total GST', _fmt(invoice.totalTaxMinor!), Icons.percent_outlined,
            minor: invoice.totalTaxMinor),
      if (invoice.grandTotalMinor != null)
        _Field('Grand Total', _fmt(invoice.grandTotalMinor!),
            Icons.monetization_on_outlined,
            minor: invoice.grandTotalMinor),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Parsed fields',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            if (fields.isEmpty)
              Text(
                'No GST fields were recognized. The image may be too blurry or not an invoice.',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final f in fields) _FieldChip(field: f),
                ],
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_task_outlined),
              label: const Text('Add as expense'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _fmt(int minor) => Money.inr(minor, decimals: true);

  static String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

class _Field {
  final String label;
  final String value;
  final IconData icon;

  /// Non-null when the value is a money amount, so privacy mode can mask it.
  final int? minor;

  const _Field(this.label, this.value, this.icon, {this.minor});
}

class _FieldChip extends ConsumerWidget {
  final _Field field;

  const _FieldChip({required this.field});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final privacy = ref.watch(themeControllerProvider).privacyMode;
    final value = (field.minor != null && privacy) ? '₹••••' : field.value;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(field.icon, size: 16, color: scheme.primary),
          const SizedBox(width: 8),
          Text(
            '${field.label}: ',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
              fontSize: 12.5,
            ),
          ),
          Flexible(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
                fontSize: 12.5,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Empty result (OCR ran but found nothing invoice-like).
class _EmptyResultCard extends StatelessWidget {
  const _EmptyResultCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(
              Icons.search_off_outlined,
              size: 40,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              'No invoice data found',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The image was read but no GSTIN, HSN or tax amounts were detected. '
              'Try a clearer photo of the invoice header.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 13.5,
                height: 1.45,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Footer info banner.
class _InfoBanner extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 17, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'All OCR happens on this device using Google ML Kit. The image never leaves your phone. '
              'Parsed amounts are shown for review before anything is saved.',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11.5,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
