import 'dart:io' show Platform, Directory, File;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/i18n/app_strings.dart';

String _t(String key) => AppStrings(AppStrings.currentLanguageCode).text(key);
String _f(String key, Map<String, String> params) =>
    AppStrings(AppStrings.currentLanguageCode).format(key, params);

/// Thrown when the image cannot be processed by OCR.
class GstOcrException implements Exception {
  final String message;
  const GstOcrException(this.message);
  @override
  String toString() => message;
}

/// On-device text recognition using Google ML Kit.
///
/// The recognizer is a native binary downloaded by the plugin; it never
/// uploads the image and works fully offline. Only the Latin script is used
/// because Indian invoices are in English.
class GstOcrService {
  const GstOcrService();

  static bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  /// Recognize text from an image file.
  ///
  /// Returns the full recognized text (all blocks concatenated).
  Future<String> recognizeImage(XFile image) async {
    if (!_isMobile) {
      throw GstOcrException(_t('gstOcrMobileOnly'));
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final input = InputImage.fromFilePath(image.path);
      final recognized = await recognizer.processImage(input);
      await recognizer.close();
      return recognized.text;
    } on Exception catch (e) {
      await recognizer.close();
      throw GstOcrException(_f('gstOcrReadFailed', {'error': '$e'}));
    }
  }

  /// Recognize text from raw bytes (e.g. from a camera frame or gallery pick).
  Future<String> recognizeBytes(Uint8List bytes) async {
    if (!_isMobile) {
      throw GstOcrException(_t('gstOcrMobileOnly'));
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      // ML Kit expects a file path; write a temp file.
      final tempDir = await Directory.systemTemp.createTemp('gst_ocr_');
      final file = File('${tempDir.path}/frame.jpg');
      await file.writeAsBytes(bytes);
      final input = InputImage.fromFilePath(file.path);
      final recognized = await recognizer.processImage(input);
      await recognizer.close();
      await tempDir.delete(recursive: true);
      return recognized.text;
    } on Exception catch (e) {
      await recognizer.close();
      throw GstOcrException(_f('gstOcrReadFailed', {'error': '$e'}));
    }
  }
}

/// Provider for the OCR service.
final gstOcrServiceProvider = Provider<GstOcrService>((ref) => const GstOcrService());
