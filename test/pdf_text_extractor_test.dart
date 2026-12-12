import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:dhan_diary/features/import/pdf_text_extractor.dart';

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

/// A hand-built PDF whose strings are glyph IDs, as Word/Chrome emit after
/// subsetting a font. Only the ToUnicode CMap can turn them back into text.
Uint8List _subsetFontPdf() {
  const content = 'BT /F1 12 Tf 72 700 Td '
      '<00010002000300040005001000110012001300050020002100220023> Tj ET';
  const cmap = '''
/CIDInit /ProcSet findresource begin
12 dict begin
begincmap
1 begincodespacerange
<0000> <FFFF>
endcodespacerange
1 beginbfchar
<0001> <0048>
<0002> <0044>
<0003> <0046>
<0004> <0043>
<0005> <0020>
<0010> <0042>
<0011> <0041>
<0012> <004E>
<0013> <004B>
endbfchar
1 beginbfrange
<0020> <0023> <0030>
endbfrange
endcmap
end
end''';

  final pdf = StringBuffer()
    ..writeln('%PDF-1.4')
    ..writeln('1 0 obj')
    ..writeln('<< /Type /Catalog /Pages 2 0 R >>')
    ..writeln('endobj')
    ..writeln('2 0 obj')
    ..writeln('<< /Type /Pages /Kids [3 0 R] /Count 1 >>')
    ..writeln('endobj')
    ..writeln('3 0 obj')
    ..writeln('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 5 0 R >> >> /Contents 6 0 R >>')
    ..writeln('endobj')
    ..writeln('5 0 obj')
    ..writeln('<< /Type /Font /Subtype /TrueType /BaseFont /ABCDEF+Carlito '
        '/ToUnicode 7 0 R >>')
    ..writeln('endobj')
    ..writeln('6 0 obj')
    ..writeln('<< /Length ${content.length} >>')
    ..writeln('stream')
    ..writeln(content)
    ..writeln('endstream')
    ..writeln('endobj')
    ..writeln('7 0 obj')
    ..writeln('<< /Length ${cmap.length} >>')
    ..writeln('stream')
    ..writeln(cmap)
    ..writeln('endstream')
    ..writeln('endobj')
    ..writeln('trailer')
    ..writeln('<< /Root 1 0 R >>')
    ..writeln('%%EOF');
  return Uint8List.fromList(latin1.encode(pdf.toString()));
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

    test('decodes glyph IDs through a subset font ToUnicode CMap', () async {
      _ensureBinding();
      final text = await const PdfTextExtractor().extract(_subsetFontPdf());

      expect(text, contains('HDFC BANK 0123'));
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
