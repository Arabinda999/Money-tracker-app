import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/app_strings.dart';
import 'gst_invoice_parser.dart';
import 'gst_ocr_service.dart';
import '../quick_entry/quick_entry_sheet.dart';

String _t(String key) => AppStrings(AppStrings.currentLanguageCode).text(key);

/// Orchestrates the scan flow: image → OCR → parse → prefill.
///
/// This is intentionally thin — the parser and OCR are pure/testable; the
/// service just connects them and surfaces a friendly exception.
class GstScanService {
  final GstOcrService ocr;
  final GstInvoiceParser parser;

  const GstScanService(this.ocr, this.parser);

  /// Scan an image file and return a parsed invoice.
  Future<GstInvoice> scanImage(XFile image) async {
    final text = await ocr.recognizeImage(image);
    if (text.trim().isEmpty) {
      throw GstScanException(_t('gstNoTextFound'));
    }
    return parser.parse(text);
  }

  /// Scan raw bytes (e.g. from camera) and return a parsed invoice.
  Future<GstInvoice> scanBytes(Uint8List bytes) async {
    final text = await ocr.recognizeBytes(bytes);
    if (text.trim().isEmpty) {
      throw GstScanException(_t('gstNoTextFound'));
    }
    return parser.parse(text);
  }
}

/// Thrown when the scan pipeline cannot produce a usable invoice.
class GstScanException implements Exception {
  final String message;
  const GstScanException(this.message);
  @override
  String toString() => message;
}

final gstScanServiceProvider = Provider<GstScanService>((ref) {
  return GstScanService(
    ref.watch(gstOcrServiceProvider),
    const GstInvoiceParser(),
  );
});

/// Provider that turns a scanned invoice into a prefill for Quick Entry.
final gstInvoicePrefillProvider = FutureProvider.family<QuickEntryPrefill?, XFile>(
  (ref, image) async {
    final invoice = await ref.watch(gstScanServiceProvider).scanImage(image);
    return invoiceToPrefill(invoice);
  },
);
