import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:arabinda_money/features/import/pdf_text_extractor.dart';

void _ensureBinding() {
  TestWidgetsFlutterBinding.ensureInitialized();
}

Future<Uint8List> _pdf(List<String> lines, {bool compress = true}) async {
  final doc = pw.Document(compress: compress);
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            pw.Text(line, style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    ),
  );
  return doc.save();
}

void main() {
  group('PdfTextExtractor', () {
    test('extracts statement lines from a Flate-compressed PDF', () async {
      _ensureBinding();
      final bytes = await _pdf([
        'HDFC BANK STATEMENT',
        '12/11/26 UPI-SWIGGY-swiggy@ybl 500.00 1,20,000.00',
        '13/11/26 NEFT CR-SALARY 50,000.00 1,70,000.00',
      ]);

      final text = await const PdfTextExtractor().extract(bytes);

      expect(text, contains('HDFC BANK STATEMENT'));
      expect(text, contains('SWIGGY'));
      expect(text, contains('500.00'));
      expect(text, contains('NEFT'));
      expect(text, contains('50,000.00'));
    });

    test('also reads an uncompressed content stream', () async {
      _ensureBinding();
      final bytes = await _pdf(
        ['12/11/26 POS-AMAZON 1,299.00 40,000.00'],
        compress: false,
      );

      final text = await const PdfTextExtractor().extract(bytes);

      expect(text, contains('AMAZON'));
      expect(text, contains('1,299.00'));
    });

    test('keeps each printed line on its own line', () async {
      _ensureBinding();
      final bytes = await _pdf([
        'HEADER LINE',
        '12/11/26 UPI-SWIGGY 500.00 1,20,000.00',
        'FOOTER LINE',
      ]);

      final text = await const PdfTextExtractor().extract(bytes);
      final lines = text.split('\n');

      expect(lines.where((l) => l.contains('HEADER')).length, 1);
      expect(lines.where((l) => l.contains('SWIGGY')).length, 1);
      expect(lines.where((l) => l.contains('FOOTER')).length, 1);
    });

    test('rejects a blank page with a helpful message', () async {
      _ensureBinding();
      final doc = pw.Document();
      doc.addPage(pw.Page(build: (context) => pw.SizedBox()));
      final bytes = await doc.save();

      expect(
        () async => await const PdfTextExtractor().extract(bytes),
        throwsA(
          isA<PdfTextException>().having(
            (e) => e.message,
            'message',
            contains('No selectable text'),
          ),
        ),
      );
    });

    test('rejects empty bytes', () async {
      _ensureBinding();
      expect(
        () async => await const PdfTextExtractor().extract(Uint8List(0)),
        throwsA(isA<PdfTextException>()),
      );
    });

    test('rejects files that are not PDFs', () async {
      _ensureBinding();
      final bytes = Uint8List.fromList('Date,Amount'.codeUnits);

      expect(
        () async => await const PdfTextExtractor().extract(bytes),
        throwsA(
          isA<PdfTextException>().having(
            (e) => e.message,
            'message',
            contains('not a PDF'),
          ),
        ),
      );
    });
  });
}
