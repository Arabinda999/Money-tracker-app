import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../import/pdf_text_extractor.dart';

/// A user-facing failure from the on-device scanner.
class DocumentScanException implements Exception {
  final String message;
  final bool passwordRequired;

  const DocumentScanException(this.message, {this.passwordRequired = false});

  @override
  String toString() => message;
}

/// Progress for the scan UI. `value` is 0..1, or null for indeterminate.
class ScanProgress {
  final double? value;
  final String label;

  const ScanProgress(this.value, this.label);
}

/// Cooperative cancellation. ML Kit cannot abort a single in-flight frame,
/// but the service checks between pages and stops before the next one.
class ScanCancellation {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class OcrPageText {
  final String text;

  /// Which ML Kit script produced the best result.
  final String script;
  final int pageNumber;

  const OcrPageText({
    required this.text,
    required this.script,
    required this.pageNumber,
  });
}

/// Pure OCR + PDF text extraction. Nothing leaves the device: ML Kit is an
/// on-device model and the PDF parser reads bytes locally.
class DocumentOcrService {
  const DocumentOcrService();

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Recognises one or more images as a single multi-page document.
  Future<List<OcrPageText>> recognizeImages(
    List<XFile> files, {
    void Function(ScanProgress)? onProgress,
    ScanCancellation? cancellation,
  }) async {
    if (!isSupported) {
      throw const DocumentScanException(
        'On-device OCR is available on Android and iOS.',
      );
    }
    final out = <OcrPageText>[];
    for (var i = 0; i < files.length; i++) {
      if (cancellation?.isCancelled ?? false) {
        throw const DocumentScanException('Scan cancelled.');
      }
      onProgress?.call(
        ScanProgress(
          files.length == 1 ? null : i / files.length,
          files.length == 1
              ? 'Reading the document…'
              : 'Reading page ${i + 1}…',
        ),
      );
      final text = await _recognizeFile(files[i]);
      out.add(
        OcrPageText(text: text, script: 'latin+devanagari', pageNumber: i + 1),
      );
    }
    onProgress?.call(const ScanProgress(1, 'Read complete'));
    return out;
  }

  /// Extracts the text layer of a PDF. Scanned (image-only) PDFs have no text
  /// layer; the UI tells the user to photograph the pages instead of
  /// pretending the extraction worked.
  Future<List<OcrPageText>> extractPdf(
    Uint8List bytes, {
    String? password,
    void Function(ScanProgress)? onProgress,
    ScanCancellation? cancellation,
  }) async {
    onProgress?.call(const ScanProgress(null, 'Reading PDF text…'));
    try {
      final text = await const PdfTextExtractor().extract(
        bytes,
        password: password,
      );
      if (cancellation?.isCancelled ?? false) {
        throw const DocumentScanException('Scan cancelled.');
      }
      if (text.trim().length < 20) {
        throw const DocumentScanException(
          'This PDF has no text layer (it is a scan). Photograph the pages '
          'instead — the on-device OCR will read them.',
        );
      }
      onProgress?.call(const ScanProgress(1, 'Read complete'));
      return [OcrPageText(text: text, script: 'pdf-text', pageNumber: 1)];
    } on PdfPasswordException {
      throw const DocumentScanException(
        'This PDF is password-protected. Enter the password to continue.',
        passwordRequired: true,
      );
    } on DocumentScanException {
      rethrow;
    } on PdfTextException catch (e) {
      throw DocumentScanException(e.message);
    } catch (e) {
      throw DocumentScanException('Could not read this PDF: $e');
    }
  }

  Future<String> _recognizeFile(XFile file) async {
    // ML Kit respects the EXIF orientation, so photos taken in portrait or
    // landscape are read upright without a manual rotate step.
    final latin = TextRecognizer(script: TextRecognitionScript.latin);
    final devanagari = TextRecognizer(script: TextRecognitionScript.devanagiri);
    try {
      final input = InputImage.fromFilePath(file.path);
      final latinText = await latin.processImage(input);
      if (latinText.text.trim().length >= 24 || latinText.blocks.isNotEmpty) {
        await devanagari.close();
        return latinText.text;
      }
      final devText = await devanagari.processImage(input);
      if (devText.text.trim().isEmpty) {
        throw const DocumentScanException(
          'No readable text was found. Try again in brighter light, hold the '
          'phone flat, and keep the whole page in the frame.',
        );
      }
      return devText.text;
    } finally {
      await latin.close();
      await devanagari.close();
    }
  }
}

final documentOcrServiceProvider = Provider<DocumentOcrService>(
  (ref) => const DocumentOcrService(),
);

/// True when the running platform can do on-device OCR at all. The UI uses
/// this to hide the scan entry point on desktop/test builds.
final documentOcrSupportedProvider = Provider<bool>(
  (ref) => DocumentOcrService.isSupported,
);

/// Convenience for the "any file chosen" case.
Future<List<OcrPageText>> readAnyDocument({
  required DocumentOcrService service,
  List<XFile> images = const [],
  Uint8List? pdfBytes,
  String? pdfPassword,
  void Function(ScanProgress)? onProgress,
  ScanCancellation? cancellation,
}) async {
  if (images.isNotEmpty) {
    return service.recognizeImages(
      images,
      onProgress: onProgress,
      cancellation: cancellation,
    );
  }
  if (pdfBytes != null) {
    return service.extractPdf(
      pdfBytes,
      password: pdfPassword,
      onProgress: onProgress,
      cancellation: cancellation,
    );
  }
  throw const DocumentScanException('Choose a photo or a PDF first.');
}

/// Exposed for tests: a file-backed reader is not available on CI, but the
/// pure extraction path is. This keeps the service injectable.
DocumentOcrService get defaultDocumentOcrService => const DocumentOcrService();

/// A small helper for the scan sheet: `File` paths from the file picker.
List<XFile> filesFromPaths(Iterable<String> paths) => [
  for (final path in paths) XFile(path),
];
