import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../import/pdf_text_extractor.dart';
import 'image_quality_checker.dart';
import 'pdf_rasterizer.dart';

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

/// Cooperative cancellation.
class ScanCancellation {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class OcrLine {
  final String text;
  final Rect boundingBox;
  final double confidence;

  const OcrLine({
    required this.text,
    required this.boundingBox,
    this.confidence = 1.0,
  });
}

class OcrBlock {
  final String text;
  final Rect boundingBox;
  final List<OcrLine> lines;

  const OcrBlock({
    required this.text,
    required this.boundingBox,
    required this.lines,
  });
}

class OcrPageText {
  final String text;
  final String script;
  final int pageNumber;
  final List<OcrBlock> blocks;
  final ImageQualityReport? qualityReport;

  const OcrPageText({
    required this.text,
    required this.script,
    required this.pageNumber,
    this.blocks = const [],
    this.qualityReport,
  });
}

/// Pure on-device OCR + PDF text extraction engine.
class DocumentOcrService {
  const DocumentOcrService();

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Recognises one or more images as a multi-page document with full bounding geometry.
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
          files.length == 1 ? null : (i / files.length),
          files.length == 1
              ? 'Reading the document…'
              : 'Reading page ${i + 1} of ${files.length}…',
        ),
      );

      final bytes = await files[i].readAsBytes();
      final quality = ImageQualityChecker.analyzeBytes(bytes);
      final pageResult = await _recognizeFileWithGeometry(files[i], i + 1, quality);
      out.add(pageResult);
    }
    onProgress?.call(const ScanProgress(1.0, 'Read complete'));
    return out;
  }

  /// Extracts PDF text layer if valid, otherwise rasterizes PDF pages at 300 DPI and runs OCR.
  Future<List<OcrPageText>> extractPdf(
    Uint8List bytes, {
    String? password,
    void Function(ScanProgress)? onProgress,
    ScanCancellation? cancellation,
  }) async {
    onProgress?.call(const ScanProgress(null, 'Reading PDF text layer…'));

    // Step 1: Try native text layer
    String? extractedText;
    try {
      extractedText = await const PdfTextExtractor().extract(
        bytes,
        password: password,
      );
    } on PdfPasswordException {
      throw const DocumentScanException(
        'This PDF is password-protected. Enter the password to continue.',
        passwordRequired: true,
      );
    } catch (_) {
      // Fall through to rasterizer
    }

    if (cancellation?.isCancelled ?? false) {
      throw const DocumentScanException('Scan cancelled.');
    }

    if (extractedText != null && PdfRasterizer.isUsableTextLayer(extractedText)) {
      onProgress?.call(const ScanProgress(1.0, 'Read complete'));
      return [
        OcrPageText(
          text: extractedText,
          script: 'pdf-text',
          pageNumber: 1,
        ),
      ];
    }

    // Step 2: Fallback to high-DPI rasterization + ML Kit OCR
    onProgress?.call(const ScanProgress(0.2, 'Rasterizing scanned PDF pages…'));
    List<Uint8List> pageImages;
    try {
      pageImages = await PdfRasterizer.rasterizePages(bytes, password: password);
    } on PdfRasterizerException catch (e) {
      throw DocumentScanException(e.message, passwordRequired: e.isPasswordRequired);
    } catch (e) {
      throw DocumentScanException('Could not process scanned PDF: $e');
    }

    if (pageImages.isEmpty) {
      throw const DocumentScanException('No pages found in this PDF.');
    }

    final out = <OcrPageText>[];
    final tempDir = await getTemporaryDirectory();

    for (var i = 0; i < pageImages.length; i++) {
      if (cancellation?.isCancelled ?? false) {
        throw const DocumentScanException('Scan cancelled.');
      }
      onProgress?.call(
        ScanProgress(
          0.2 + (0.8 * (i / pageImages.length)),
          'OCR reading scanned PDF page ${i + 1} of ${pageImages.length}…',
        ),
      );

      final tempFile = File('${tempDir.path}/pdf_page_${DateTime.now().millisecondsSinceEpoch}_$i.jpg');
      await tempFile.writeAsBytes(pageImages[i]);

      final quality = ImageQualityChecker.analyzeBytes(pageImages[i]);
      final pageRes = await _recognizeFileWithGeometry(
        XFile(tempFile.path),
        i + 1,
        quality,
      );
      out.add(pageRes);

      try {
        await tempFile.delete();
      } catch (_) {}
    }

    onProgress?.call(const ScanProgress(1.0, 'Read complete'));
    return out;
  }

  Future<OcrPageText> _recognizeFileWithGeometry(
    XFile file,
    int pageNum,
    ImageQualityReport quality,
  ) async {
    final latin = TextRecognizer(script: TextRecognitionScript.latin);
    final devanagari = TextRecognizer(script: TextRecognitionScript.devanagiri);
    try {
      final input = InputImage.fromFilePath(file.path);
      var textResult = await latin.processImage(input);
      var script = 'latin';

      if (textResult.text.trim().length < 24 && textResult.blocks.isEmpty) {
        final devText = await devanagari.processImage(input);
        if (devText.text.trim().isNotEmpty) {
          textResult = devText;
          script = 'devanagari';
        }
      }

      if (textResult.text.trim().isEmpty) {
        throw const DocumentScanException(
          'No readable text was found. Try again in brighter light, hold the '
          'phone flat, and keep the whole page in the frame.',
        );
      }

      final blocks = <OcrBlock>[];
      for (final b in textResult.blocks) {
        final lines = <OcrLine>[];
        for (final l in b.lines) {
          lines.add(
            OcrLine(
              text: l.text,
              boundingBox: l.boundingBox,
              confidence: l.confidence ?? 1.0,
            ),
          );
        }
        blocks.add(
          OcrBlock(
            text: b.text,
            boundingBox: b.boundingBox,
            lines: lines,
          ),
        );
      }

      return OcrPageText(
        text: textResult.text,
        script: script,
        pageNumber: pageNum,
        blocks: blocks,
        qualityReport: quality,
      );
    } finally {
      await latin.close();
      await devanagari.close();
    }
  }
}

final documentOcrServiceProvider = Provider<DocumentOcrService>(
  (ref) => const DocumentOcrService(),
);

final documentOcrSupportedProvider = Provider<bool>(
  (ref) => DocumentOcrService.isSupported,
);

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

DocumentOcrService get defaultDocumentOcrService => const DocumentOcrService();
