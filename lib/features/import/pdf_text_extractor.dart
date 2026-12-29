import 'dart:convert';
import 'dart:io' show Directory, File, ZLibCodec;
import 'dart:typed_data';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_pdf_text/flutter_pdf_text.dart';

/// Thrown when a PDF has no usable text layer.
class PdfTextException implements Exception {
  final String message;

  /// Stable identifier the UI can use to show a localized message.
  final String? code;

  /// Extra detail for codes that include an `{error}` placeholder.
  final String? detail;
  const PdfTextException(this.message, {this.code, this.detail});
  @override
  String toString() => message;
}

/// Thrown when a PDF is password-protected and needs a password to extract text.
class PdfPasswordException extends PdfTextException {
  const PdfPasswordException(super.message, {super.code, super.detail});
}

/// PDF text extractor with fallback chain:
/// 1. Fast custom extractor (FlateDecode streams, no dependencies)
/// 2. flutter_pdf_text for password-protected or complex PDFs
class PdfTextExtractor {
  const PdfTextExtractor();

  /// Extracts text from a PDF.
  ///
  /// [password] is optional; if the PDF is encrypted and no password is
  /// provided, [PdfPasswordException] is thrown.
  Future<String> extract(Uint8List bytes, {String? password}) async {
    if (bytes.isEmpty) {
      throw const PdfTextException('That file is empty.', code: 'pdfEmpty');
    }
    if (!_latin(bytes).contains('%PDF')) {
      throw const PdfTextException('That file is not a PDF.', code: 'pdfNotPdf');
    }

    // Check if PDF is encrypted first - go straight to flutter_pdf_text for encrypted PDFs.
    final encrypted = isEncrypted(bytes);

    // 1. Try fast custom extractor first (works for most bank statements).
    String? customText;
    try {
      customText = _extractCustom(bytes);
    } on PdfTextException {
      // Custom extractor failed to parse (e.g., exotic encoding) - fall through to flutter_pdf_text.
      customText = null;
    }

    // If custom extractor succeeded and found text, use it.
    if (customText != null && customText.trim().isNotEmpty && _looksLikeText(customText)) {
      return _normalize(customText);
    }

    // Custom extractor found no text but PDF is valid - throw helpful error
    // unless the PDF is encrypted (handled by flutter_pdf_text below).
    if (!encrypted) {
      throw const PdfTextException(
        'No selectable text was found. If this is a scanned PDF, export a CSV '
        'from your bank and import that instead.',
        code: 'pdfNoText',
      );
    }

    // 2. Fall back to flutter_pdf_text (handles encryption, exotic encodings).
    return await _extractWithFlutterPdfText(bytes, password: password);
  }

  /// Checks if a PDF appears to be encrypted without fully parsing it.
  bool isEncrypted(Uint8List bytes) {
    final latin = _latin(bytes);
    // Standard PDF encryption markers.
    return latin.contains('/Encrypt') ||
        latin.contains('/Filter') && latin.contains('Standard') ||
        latin.contains('V ') && latin.contains('R ') && latin.contains('P ');
  }

  // ---------------------------------------------------------------------------
  // Custom extractor (FlateDecode streams)

  String _extractCustom(Uint8List bytes) {
    final latin = _latin(bytes);
    final fontMaps = _fontMaps(latin, bytes);
    final buffer = StringBuffer();
    for (final stream in _streams(latin, bytes)) {
      final content = _latin(stream);
      if (!content.contains('BT')) continue;
      // Font binaries are also streams; only parse ones that actually paint
      // text so their glyph tables cannot leak into the output.
      if (!RegExp(r'\b(Tj|TJ)\b').hasMatch(content)) continue;
      final text = _extractText(content, fontMaps);
      if (text.trim().isNotEmpty) {
        buffer
          ..write(text)
          ..write('\n');
      }
    }
    return buffer.toString();
  }

  // ---------------------------------------------------------------------------
  // ToUnicode CMaps
  //
  // Bank PDFs are usually produced from Word, which embeds subset fonts and
  // writes glyph IDs (`<0102>`) instead of character codes. Those glyph IDs are
  // meaningless without the font's ToUnicode CMap, so a perfectly readable
  // letter looks like "no selectable text" and gets rejected. This resolves
  // each font resource to its CMap and decodes the strings as they are shown.

  Map<String, _FontCMap> _fontMaps(String latin, Uint8List bytes) {
    // Most PDFs use plain WinAnsi strings; skip the full object scan for them.
    if (!latin.contains('/ToUnicode')) return const {};
    final objects = _objects(latin);
    final byObject = <int, _FontCMap>{};

    for (final entry in objects.entries) {
      final header = entry.value;
      if (!RegExp(r'/Type\s*/Font\b').hasMatch(header)) continue;
      final toUnicode = RegExp(r'/ToUnicode\s+(\d+)\s+0\s+R').firstMatch(header);
      if (toUnicode == null) continue;
      final cmapText = _objectStreamText(latin, bytes, int.parse(toUnicode.group(1)!));
      if (cmapText == null) continue;
      final cmap = _parseCMap(cmapText);
      if (!cmap.isEmpty) byObject[entry.key] = cmap;
    }

    if (byObject.isEmpty) return const {};

    // Resource dictionaries map names such as /F1 to font object numbers.
    // They are often indirect (`/Font 26 0 R`), so both forms are resolved.
    final byName = <String, _FontCMap>{};
    void addDictionary(String body) {
      for (final ref in RegExp(r'/([A-Za-z0-9]+)\s+(\d+)\s+0\s+R').allMatches(body)) {
        final cmap = byObject[int.parse(ref.group(2)!)];
        if (cmap != null) byName[ref.group(1)!] = cmap;
      }
    }

    for (final body in objects.values) {
      for (final inline in RegExp(r'/Font\s*<<([\s\S]{0,6000}?)>>').allMatches(body)) {
        addDictionary(inline.group(1)!);
      }
      for (final indirect in RegExp(r'/Font\s+(\d+)\s+0\s+R').allMatches(body)) {
        final dictionary = objects[int.parse(indirect.group(1)!)];
        if (dictionary != null) addDictionary(dictionary);
      }
    }
    return byName;
  }

  /// Indexes indirect objects, keeping each dictionary head (stream payloads
  /// are dropped, since binary font data can contain arbitrary bytes).
  Map<int, String> _objects(String latin) {
    final objects = <int, String>{};
    for (final obj in RegExp(r'(\d+)\s+0\s+obj\b').allMatches(latin)) {
      final end = latin.indexOf('endobj', obj.end);
      if (end < 0) continue;
      var body = latin.substring(obj.end, end);
      final stream = body.indexOf('stream');
      if (stream >= 0) body = body.substring(0, stream);
      objects[int.parse(obj.group(1)!)] = body;
    }
    return objects;
  }

  String? _objectStreamText(String latin, Uint8List bytes, int id) {
    final obj = RegExp('(?:^|[^0-9])$id\\s+0\\s+obj\\b').firstMatch(latin);
    if (obj == null) return null;
    final streamAt = latin.indexOf('stream', obj.end);
    if (streamAt < 0) return null;
    final dictionary = latin.substring(obj.end, streamAt);

    var start = streamAt + 'stream'.length;
    if (start < latin.length && latin[start] == '\r') start++;
    if (start < latin.length && latin[start] == '\n') start++;
    final end = latin.indexOf('endstream', start);
    if (end < 0) return null;

    var dataEnd = end;
    if (dataEnd > start && latin[dataEnd - 1] == '\n') dataEnd--;
    if (dataEnd > start && latin[dataEnd - 1] == '\r') dataEnd--;
    if (dataEnd < start) return null;

    final raw = Uint8List.sublistView(bytes, start, dataEnd);
    if (dictionary.contains('/FlateDecode')) {
      final inflated = _inflate(raw);
      return inflated == null ? null : _latin(inflated);
    }
    return _latin(raw);
  }

  _FontCMap _parseCMap(String text) {
    final chars = <int, String>{};
    var codeBytes = 1;

    final space = RegExp(r'begincodespacerange([\s\S]*?)endcodespacerange').firstMatch(text);
    if (space != null) {
      final range = RegExp(r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>').firstMatch(space.group(1)!);
      if (range != null) codeBytes = range.group(1)!.length ~/ 2;
    }

    for (final block in RegExp(r'beginbfchar([\s\S]*?)endbfchar').allMatches(text)) {
      for (final pair in RegExp(r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>').allMatches(block.group(1)!)) {
        chars[int.parse(pair.group(1)!, radix: 16)] = _fromUtf16Hex(pair.group(2)!);
      }
    }

    for (final block in RegExp(r'beginbfrange([\s\S]*?)endbfrange').allMatches(text)) {
      final entry = RegExp(
        r'<([0-9A-Fa-f]+)>\s*<([0-9A-Fa-f]+)>\s*(?:<([0-9A-Fa-f]+)>|\[([\s\S]*?)\])',
      );
      for (final range in entry.allMatches(block.group(1)!)) {
        final low = int.parse(range.group(1)!, radix: 16);
        final high = int.parse(range.group(2)!, radix: 16);
        if (high < low || high - low > 0xFFFF) continue;

        final single = range.group(3);
        if (single != null) {
          final base = _fromUtf16Hex(single);
          for (var code = low; code <= high; code++) {
            chars[code] = _incrementUtf16(base, code - low);
          }
        } else {
          final list = RegExp(r'<([0-9A-Fa-f]+)>')
              .allMatches(range.group(4)!)
              .map((m) => _fromUtf16Hex(m.group(1)!))
              .toList();
          for (var code = low; code <= high; code++) {
            final index = code - low;
            if (index < list.length) chars[code] = list[index];
          }
        }
      }
    }

    return _FontCMap(chars, codeBytes);
  }

  /// Decodes a CMap destination such as `0048` (UTF-16BE code units).
  static String _fromUtf16Hex(String hex) {
    var even = hex.length.isOdd ? '0$hex' : hex;
    while (even.length % 4 != 0) {
      even = '0$even';
    }
    final units = <int>[];
    for (var i = 0; i + 3 < even.length; i += 4) {
      units.add(int.parse(even.substring(i, i + 4), radix: 16));
    }
    if (units.isEmpty) return '';
    if (units.length == 1) return String.fromCharCode(units.first);
    return String.fromCharCodes(units);
  }

  /// `bfrange` maps consecutive codes by incrementing the last code unit.
  static String _incrementUtf16(String base, int offset) {
    if (base.isEmpty || offset == 0) return base;
    final units = base.codeUnits.toList();
    units[units.length - 1] += offset;
    return String.fromCharCodes(units);
  }

  Iterable<Uint8List> _streams(String latin, Uint8List bytes) sync* {
    var i = 0;
    while (i < latin.length) {
      final at = latin.indexOf('stream', i);
      if (at < 0) break;

      // Skip the `stream` inside `endstream`.
      if (at >= 3 && latin.substring(at - 3, at) == 'end') {
        i = at + 6;
        continue;
      }

      var start = at + 'stream'.length;
      if (start < latin.length && latin[start] == '\r') start++;
      if (start < latin.length && latin[start] == '\n') start++;

      final end = latin.indexOf('endstream', start);
      if (end < 0) break;

      var dataEnd = end;
      if (dataEnd > start && latin[dataEnd - 1] == '\n') dataEnd--;
      if (dataEnd > start && latin[dataEnd - 1] == '\r') dataEnd--;
      if (dataEnd < start) dataEnd = start;

      // The filter lives in the dictionary just before `stream`.
      final dictStart = at > 600 ? at - 600 : 0;
      final dictionary = latin.substring(dictStart, at);
      final compressed = dictionary.contains('/FlateDecode');

      final raw = Uint8List.sublistView(bytes, start, dataEnd);
      if (!compressed) {
        yield raw;
      } else {
        final inflated = _inflate(raw);
        if (inflated != null) yield inflated;
      }

      i = end + 'endstream'.length;
    }
  }

  Uint8List? _inflate(Uint8List data) {
    try {
      return Uint8List.fromList(ZLibCodec().decode(data));
    } catch (_) {
      try {
        return Uint8List.fromList(ZLibCodec(raw: true).decode(data));
      } catch (_) {
        return null;
      }
    }
  }

  String _extractText(String content, Map<String, _FontCMap> fontMaps) {
    final sink = _TextSink();
    final operands = <Object>[];

    var i = 0;
    var lineY = 0.0;

    while (i < content.length) {
      final c = content[i];

      if (c == '%') {
        while (i < content.length && content[i] != '\n' && content[i] != '\r') {
          i++;
        }
        continue;
      }

      if (c == '(') {
        final result = _readLiteral(content, i);
        operands.add(result.$1);
        i = result.$2;
        continue;
      }

      if (c == '<' && i + 1 < content.length && content[i + 1] != '<') {
        final result = _readHex(content, i);
        operands.add(result.$1);
        i = result.$2;
        continue;
      }

      if (c == '[') {
        operands.add(const _ArrayStart());
        i++;
        continue;
      }

      if (c == ']') {
        operands.add(const _ArrayEnd());
        i++;
        continue;
      }

      if (c == '/') {
        i++;
        final start = i;
        while (i < content.length && !_isDelimiter(content[i])) {
          i++;
        }
        operands.add(_ResourceName(content.substring(start, i)));
        continue;
      }

      if (_isNumberStart(content, i)) {
        final result = _readNumber(content, i);
        operands.add(result.$1);
        i = result.$2;
        continue;
      }

      if (_isDelimiter(c)) {
        i++;
        continue;
      }

      final (word, next) = _readWord(content, i);
      i = next;
      if (word.isEmpty) continue;

      switch (word) {
        case 'Tj':
          sink.show(_lastString(operands));
        case 'TJ':
          _showArray(operands, sink);
        case 'Tf':
          final name = _lastName(operands);
          sink.font = name == null ? null : fontMaps[name];
        case "'":
        case '"':
          sink.lineBreak();
          sink.show(_lastString(operands));
        case 'Td':
        case 'TD':
          lineY += _numberAt(operands, 0);
          sink.position(lineY);
        case 'Tm':
          lineY = _numberAt(operands, 0);
          sink.position(lineY);
        case 'T*':
          sink.lineBreak();
        case 'BT':
          lineY = 0;
        case 'ET':
          break;
        default:
          break;
      }
      operands.clear();
    }

    return sink.toString();
  }

  void _showArray(List<Object> operands, _TextSink sink) {
    final start = operands.lastIndexWhere((o) => o is _ArrayStart);
    final items = start < 0 ? operands : operands.sublist(start + 1);
    for (final item in items) {
      if (item is String) {
        sink.show(item);
      } else if (item is double && item <= -100) {
        sink.space();
      }
    }
  }

  String _lastString(List<Object> operands) {
    for (var i = operands.length - 1; i >= 0; i--) {
      final value = operands[i];
      if (value is String) return value;
    }
    return '';
  }

  String? _lastName(List<Object> operands) {
    for (var i = operands.length - 1; i >= 0; i--) {
      final value = operands[i];
      if (value is _ResourceName) return value.name;
    }
    return null;
  }

  double _numberAt(List<Object> operands, int fromEnd) {
    var seen = 0;
    for (var i = operands.length - 1; i >= 0; i--) {
      final value = operands[i];
      if (value is double) {
        if (seen == fromEnd) return value;
        seen++;
      }
    }
    return 0;
  }

  static bool _isNumberStart(String s, int i) {
    final c = s[i];
    if (c == '+' || c == '-') {
      return i + 1 < s.length &&
          (s[i + 1].codeUnitAt(0) >= 0x30 && s[i + 1].codeUnitAt(0) <= 0x39);
    }
    return c.codeUnitAt(0) >= 0x30 && c.codeUnitAt(0) <= 0x39;
  }

  static bool _isDelimiter(String c) =>
      c == ' ' ||
      c == '\n' ||
      c == '\r' ||
      c == '\t' ||
      c == '\u0000' ||
      c == '(' ||
      c == ')' ||
      c == '<' ||
      c == '>' ||
      c == '[' ||
      c == ']' ||
      c == '{' ||
      c == '}' ||
      c == '/';

  static (String, int) _readWord(String s, int start) {
    var i = start;
    while (i < s.length && !_isDelimiter(s[i])) {
      i++;
    }
    return (s.substring(start, i), i);
  }

  static (double, int) _readNumber(String s, int start) {
    var i = start;
    if (i < s.length && (s[i] == '+' || s[i] == '-')) i++;
    while (i < s.length &&
        ((s.codeUnitAt(i) >= 0x30 && s.codeUnitAt(i) <= 0x39) || s[i] == '.')) {
      i++;
    }
    return (double.tryParse(s.substring(start, i)) ?? 0, i);
  }

  static (String, int) _readLiteral(String s, int start) {
    final buffer = StringBuffer();
    var depth = 1;
    var i = start + 1;
    while (i < s.length) {
      final c = s[i];
      if (c == '\\') {
        i++;
        if (i >= s.length) break;
        final escaped = s[i];
        switch (escaped) {
          case 'n':
            buffer.write('\n');
            i++;
          case 'r':
            buffer.write('\r');
            i++;
          case 't':
            buffer.write('\t');
            i++;
          case 'b':
            buffer.write('\b');
            i++;
          case 'f':
            buffer.write('\f');
            i++;
          case '(':
          case ')':
          case '\\':
            buffer.write(escaped);
            i++;
          case '\r':
            i++;
            if (i < s.length && s[i] == '\n') i++;
          case '\n':
            i++;
          default:
            if (_isOctal(escaped)) {
              var digits = '';
              var count = 0;
              while (i < s.length && count < 3 && _isOctal(s[i])) {
                digits += s[i];
                i++;
                count++;
              }
              final code = int.tryParse(digits, radix: 8) ?? 0;
              buffer.writeCharCode(code & 0xFF);
            } else {
              buffer.write(escaped);
              i++;
            }
        }
        continue;
      }
      if (c == '(') {
        depth++;
        buffer.write(c);
        i++;
        continue;
      }
      if (c == ')') {
        depth--;
        i++;
        if (depth == 0) break;
        buffer.write(c);
        continue;
      }
      buffer.write(c);
      i++;
    }
    return (buffer.toString(), i);
  }

  static (String, int) _readHex(String s, int start) {
    final buffer = StringBuffer();
    final digits = StringBuffer();
    var i = start + 1;
    while (i < s.length && s[i] != '>') {
      final c = s[i];
      if (_isHex(c)) digits.write(c);
      i++;
    }
    if (i < s.length) i++;
    var hex = digits.toString();
    if (hex.length.isOdd) hex = '${hex}0';
    for (var j = 0; j + 1 < hex.length; j += 2) {
      final code = int.tryParse(hex.substring(j, j + 2), radix: 16) ?? 0;
      buffer.writeCharCode(code);
    }
    return (buffer.toString(), i);
  }

  static bool _isOctal(String c) {
    final code = c.codeUnitAt(0);
    return code >= 0x30 && code <= 0x37;
  }

  static bool _isHex(String c) {
    final code = c.codeUnitAt(0);
    return (code >= 0x30 && code <= 0x39) ||
        (code >= 0x41 && code <= 0x46) ||
        (code >= 0x61 && code <= 0x66);
  }

  // ---------------------------------------------------------------------------
  // flutter_pdf_text fallback

  Future<String> _extractWithFlutterPdfText(Uint8List bytes, {String? password}) async {
    // flutter_pdf_text requires a file path, so we write bytes to a temp file.
    final tempDir = await Directory.systemTemp.createTemp('pdf_import_');
    final tempFile = File('${tempDir.path}/statement.pdf');
    await tempFile.writeAsBytes(bytes);

    try {
      final doc = await PDFDoc.fromFile(tempFile, password: password ?? '');
      final text = await doc.text;
      doc.deleteFile();

      final out = _normalize(text);
      if (out.trim().isEmpty) {
        throw const PdfTextException(
          'No selectable text was found. If this is a scanned PDF, export a CSV '
          'from your bank and import that instead.',
          code: 'pdfNoText',
        );
      }
      if (!_looksLikeText(out)) {
        throw const PdfTextException(
          'This statement uses a font encoding the app cannot read yet. Export a '
          'CSV from your bank and import that instead.',
          code: 'pdfFontEncoding',
        );
      }
      return out;
    } on PlatformException catch (e) {
      await _cleanupTempDir(tempDir);
      final msg = e.message?.toLowerCase() ?? '';
      if (msg.contains('password') || msg.contains('encrypted') || msg.contains('permission')) {
        throw const PdfPasswordException(
          'This PDF is password-protected. Please provide the password to import it.',
          code: 'pdfPassword',
        );
      }
      throw PdfTextException(
        'Could not read PDF: ${e.message}',
        code: 'pdfReadError',
        detail: '${e.message}',
      );
    } catch (e) {
      await _cleanupTempDir(tempDir);
      final msg = e.toString().toLowerCase();
      if (msg.contains('password') || msg.contains('encrypted') || msg.contains('permission')) {
        throw const PdfPasswordException(
          'This PDF is password-protected. Please provide the password to import it.',
          code: 'pdfPassword',
        );
      }
      throw PdfTextException(
        'Could not read PDF: $e',
        code: 'pdfReadError',
        detail: '$e',
      );
    }
  }

  Future<void> _cleanupTempDir(Directory dir) async {
    try {
      await dir.delete(recursive: true);
    } catch (_) {
      // Ignore cleanup errors.
    }
  }

  // ---------------------------------------------------------------------------
  // Output shaping

  static String _decodePdfString(String raw) {
    if (raw.length >= 2 &&
        raw.codeUnitAt(0) == 0xFE &&
        raw.codeUnitAt(1) == 0xFF) {
      final buffer = StringBuffer();
      for (var i = 2; i + 1 < raw.length; i += 2) {
        buffer.writeCharCode((raw.codeUnitAt(i) << 8) | raw.codeUnitAt(i + 1));
      }
      return buffer.toString();
    }
    return raw;
  }

  String _normalize(String raw) {
    final lines = <String>[];
    for (final line in raw.replaceAll('\r', '\n').split('\n')) {
      final cleaned = line.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (cleaned.isEmpty) continue;
      if (!cleaned.contains(RegExp(r'[A-Za-z0-9]'))) continue;
      lines.add(cleaned);
    }
    return lines.join('\n');
  }

  bool _looksLikeText(String text) {
    var alphanumeric = 0;
    var visible = 0;
    for (final code in text.codeUnits) {
      if (code == 0x20 || code == 0x0A) continue;
      visible++;
      final isDigit = code >= 0x30 && code <= 0x39;
      final isUpper = code >= 0x41 && code <= 0x5A;
      final isLower = code >= 0x61 && code <= 0x7A;
      if (isDigit || isUpper || isLower) alphanumeric++;
    }
    if (visible == 0) return false;
    return alphanumeric / visible >= 0.5;
  }
}

String _latin(Uint8List bytes) => latin1.decode(bytes, allowInvalid: true);

class _ResourceName {
  final String name;
  const _ResourceName(this.name);
}

/// A font's glyph-ID→text map, plus the width of its character codes.
class _FontCMap {
  final Map<int, String> _chars;
  final int codeBytes;

  const _FontCMap(this._chars, this.codeBytes);

  bool get isEmpty => _chars.isEmpty;

  String decode(String raw) {
    if (_chars.isEmpty) return raw;
    final buffer = StringBuffer();
    if (codeBytes >= 2) {
      for (var i = 0; i + 1 < raw.length; i += 2) {
        final code = (raw.codeUnitAt(i) << 8) | raw.codeUnitAt(i + 1);
        final text = _chars[code];
        if (text != null) buffer.write(text);
      }
    } else {
      for (var i = 0; i < raw.length; i++) {
        final text = _chars[raw.codeUnitAt(i)];
        if (text != null) buffer.write(text);
      }
    }
    return buffer.toString();
  }
}

class _ArrayStart {
  const _ArrayStart();
}

class _ArrayEnd {
  const _ArrayEnd();
}

/// Accumulates visible text and decides where spaces and line breaks belong.
///
/// Text objects are positioned absolutely (`Td`/`Tm` after `BT`), so the sink
/// compares Y positions: a different Y starts a new printed line, while a new
/// run on the same Y is joined with a space.
class _TextSink {
  final StringBuffer _out = StringBuffer();
  double _currentY = 0;
  bool _hasLine = false;
  bool _lineHadText = false;

  /// Font in effect for the current text object, resolved via ToUnicode.
  _FontCMap? font;

  void position(double y) {
    if (!_hasLine || (y - _currentY).abs() > 2) {
      lineBreak();
      _currentY = y;
      _hasLine = true;
      _lineHadText = false;
    } else if (_lineHadText) {
      space();
    }
  }

  void lineBreak() {
    if (_out.isEmpty) return;
    if (!_out.toString().endsWith('\n')) _out.write('\n');
    _lineHadText = false;
  }

  void space() {
    if (_out.isEmpty) return;
    final text = _out.toString();
    final last = text[text.length - 1];
    if (last != ' ' && last != '\n' && last != '\t') _out.write(' ');
  }

  void show(String raw) {
    final text = font?.decode(raw) ?? PdfTextExtractor._decodePdfString(raw);
    if (text.isEmpty) return;
    _out.write(text);
    _lineHadText = true;
  }

  @override
  String toString() => _out.toString();
}
