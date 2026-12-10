import 'dart:typed_data';
import 'package:pdfx/pdfx.dart';

/// Utilities for inspecting and rasterizing PDF files for OCR extraction.
class PdfRasterizer {
  const PdfRasterizer();

  /// Checks if extracted PDF text is high-quality readable text.
  /// Returns false if it's empty, too short, or mostly unreadable binary garbage.
  static bool isUsableTextLayer(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 50) return false;

    // Count non-printable or suspicious characters
    var cleanCount = 0;
    var totalCount = 0;
    for (final rune in trimmed.runes) {
      totalCount++;
      // Standard printable ASCII + common Latin/Devanagari + whitespace
      if ((rune >= 32 && rune <= 126) ||
          rune == 10 ||
          rune == 13 ||
          rune == 9 ||
          (rune >= 0x0900 && rune <= 0x097F) ||
          (rune >= 0x0B00 && rune <= 0x0B7F)) {
        cleanCount++;
      }
    }

    if (totalCount == 0) return false;
    final ratio = cleanCount / totalCount;
    return ratio >= 0.85;
  }

  /// Rasterizes each page of a PDF document at high resolution (~300 DPI)
  /// into JPEG image bytes for ML Kit OCR processing.
  static Future<List<Uint8List>> rasterizePages(
    Uint8List pdfBytes, {
    String? password,
  }) async {
    final pageImages = <Uint8List>[];
    PdfDocument? doc;
    try {
      doc = await PdfDocument.openData(pdfBytes, password: password);
      for (var i = 1; i <= doc.pagesCount; i++) {
        final page = await doc.getPage(i);
        try {
          final rendered = await page.render(
            width: (page.width * 3.0).clamp(1200, 3600),
            height: (page.height * 3.0).clamp(1200, 3600),
            format: PdfPageImageFormat.jpeg,
            backgroundColor: '#FFFFFF',
          );
          if (rendered != null) {
            pageImages.add(rendered.bytes);
          }
        } finally {
          await page.close();
        }
      }
    } catch (e) {
      if (e.toString().toLowerCase().contains('password') ||
          e.toString().toLowerCase().contains('encrypted')) {
        throw const PdfRasterizerException(
          'PDF is password protected.',
          isPasswordRequired: true,
        );
      }
      rethrow;
    } finally {
      await doc?.close();
    }
    return pageImages;
  }
}

class PdfRasterizerException implements Exception {
  final String message;
  final bool isPasswordRequired;

  const PdfRasterizerException(
    this.message, {
    this.isPasswordRequired = false,
  });

  @override
  String toString() => message;
}
