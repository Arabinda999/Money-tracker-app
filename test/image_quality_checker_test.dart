import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:dhan_diary/features/doc_import/image_quality_checker.dart';
import 'package:dhan_diary/features/doc_import/pdf_rasterizer.dart';

void main() {
  group('ImageQualityChecker', () {
    test('handles invalid image gracefully', () {
      final report = ImageQualityChecker.analyzeBytes(Uint8List.fromList([0, 1, 2, 3]));
      expect(report.hasIssues, isFalse);
      expect(report.warnings, contains('Could not decode image.'));
      expect(report.width, 0);
      expect(report.height, 0);
    });
  });

  group('PdfRasterizer', () {
    test('isUsableTextLayer rejects empty or short text', () {
      expect(PdfRasterizer.isUsableTextLayer(''), isFalse);
      expect(PdfRasterizer.isUsableTextLayer('Short text'), isFalse);
    });

    test('isUsableTextLayer accepts clean printable text', () {
      const cleanDoc = '''
HDFC BANK LIMITED
SANCTION LETTER FOR PERSONAL LOAN
Loan Account Number: 123456789
Sanctioned Amount: Rs. 5,00,000
Interest Rate: 12.5% p.a.
Loan Tenure: 60 Months
EMI Amount: Rs. 11,249
First EMI Date: 05/05/2026
''';
      expect(PdfRasterizer.isUsableTextLayer(cleanDoc), isTrue);
    });

    test('isUsableTextLayer rejects binary garbage text', () {
      final garbage = String.fromCharCodes(List.generate(100, (i) => (i * 37) % 256));
      expect(PdfRasterizer.isUsableTextLayer(garbage), isFalse);
    });
  });
}
