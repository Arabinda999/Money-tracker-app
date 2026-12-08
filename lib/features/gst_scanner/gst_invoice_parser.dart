import '../../domain/models/enums.dart';
import '../quick_entry/quick_entry_sheet.dart';

/// Parsed invoice fields extracted from OCR text.
///
/// The parser is deliberately forgiving: invoices come in many layouts and the
/// OCR may mis-read a character or two. It anchors on the canonical field
/// names (GSTIN, HSN, SGST/CGST/IGST, totals) and accepts a small window of
/// noise around them.
class GstInvoice {
  final String? gstin;
  final String? hsn;
  final int? invoiceNumber;
  final DateTime? invoiceDate;
  final int? taxableAmountMinor;
  final int? cgstMinor;
  final int? sgstMinor;
  final int? igstMinor;
  final int? totalTaxMinor;
  final int? grandTotalMinor;
  final List<GstInvoiceLineItem> lineItems;
  final String rawText;

  const GstInvoice({
    this.gstin,
    this.hsn,
    this.invoiceNumber,
    this.invoiceDate,
    this.taxableAmountMinor,
    this.cgstMinor,
    this.sgstMinor,
    this.igstMinor,
    this.totalTaxMinor,
    this.grandTotalMinor,
    this.lineItems = const [],
    required this.rawText,
  });

  /// Total GST (CGST + SGST + IGST) in minor units.
  int? get totalGstMinor {
    final parts = <int>[
      ?cgstMinor,
      ?sgstMinor,
      ?igstMinor,
    ];
    if (parts.isEmpty) return null;
    int sum = 0;
    for (final v in parts) {
      sum += v;
    }
    return sum;
  }

  /// Whether the invoice looks like an intra-state (CGST+SGST) or inter-state (IGST) supply.
  String? get supplyType {
    if (igstMinor != null && igstMinor! > 0) return 'inter-state';
    if ((cgstMinor != null && cgstMinor! > 0) || (sgstMinor != null && sgstMinor! > 0)) {
      return 'intra-state';
    }
    return null;
  }

  /// Sum of taxable amounts from line items (if available).
  int? get lineItemsTaxableSum {
    if (lineItems.isEmpty) return null;
    int sum = 0;
    for (final item in lineItems) {
      if (item.taxableAmountMinor != null) sum += item.taxableAmountMinor!;
    }
    return sum > 0 ? sum : null;
  }

  /// Sum of CGST from line items (if available).
  int? get lineItemsCgstSum {
    if (lineItems.isEmpty) return null;
    int sum = 0;
    for (final item in lineItems) {
      if (item.cgstMinor != null) sum += item.cgstMinor!;
    }
    return sum > 0 ? sum : null;
  }

  /// Sum of SGST from line items (if available).
  int? get lineItemsSgstSum {
    if (lineItems.isEmpty) return null;
    int sum = 0;
    for (final item in lineItems) {
      if (item.sgstMinor != null) sum += item.sgstMinor!;
    }
    return sum > 0 ? sum : null;
  }

  /// Sum of IGST from line items (if available).
  int? get lineItemsIgstSum {
    if (lineItems.isEmpty) return null;
    int sum = 0;
    for (final item in lineItems) {
      if (item.igstMinor != null) sum += item.igstMinor!;
    }
    return sum > 0 ? sum : null;
  }
}

/// Represents a single line item in a GST invoice.
///
/// Line items typically include: description, quantity, unit, rate, HSN/SAC,
/// taxable amount, and per-line tax breakdown (CGST/SGST/IGST with rates).
class GstInvoiceLineItem {
  final String? description;
  final double? quantity;
  final String? unit;
  final int? rateMinor; // per unit
  final String? hsnSac;
  final int? taxableAmountMinor;
  final int? cgstMinor;
  final int? sgstMinor;
  final int? igstMinor;
  final double? cgstRate; // e.g., 9.0 for 9%
  final double? sgstRate; // e.g., 9.0 for 9%
  final double? igstRate; // e.g., 18.0 for 18%
  final bool isExempt; // true if line is GST exempt

  const GstInvoiceLineItem({
    this.description,
    this.quantity,
    this.unit,
    this.rateMinor,
    this.hsnSac,
    this.taxableAmountMinor,
    this.cgstMinor,
    this.sgstMinor,
    this.igstMinor,
    this.cgstRate,
    this.sgstRate,
    this.igstRate,
    this.isExempt = false,
  });

  /// Total tax for this line (CGST + SGST + IGST).
  int? get totalTaxMinor {
    final parts = <int>[
      ?cgstMinor,
      ?sgstMinor,
      ?igstMinor,
    ];
    // For exempt items, all tax fields are null, so parts will be empty
    if (parts.isEmpty) return isExempt ? 0 : null;
    int sum = 0;
    for (final v in parts) {
      sum += v;
    }
    return sum;
  }

  /// Whether this line has any tax (not exempt).
  /// Returns true if tax fields are present (including 0% tax), false only if all tax fields are null.
  bool get hasTax => cgstMinor != null || sgstMinor != null || igstMinor != null;

  /// Supply type for this line.
  String? get supplyType {
    if (isExempt) return 'exempt';
    if (igstMinor != null) return 'inter-state';
    if (cgstMinor != null || sgstMinor != null) return 'intra-state';
    return null;
  }

  /// Total amount for this line (taxable + tax).
  int? get totalAmountMinor {
    final taxable = taxableAmountMinor ?? 0;
    final tax = totalTaxMinor ?? 0;
    return taxable + tax > 0 ? taxable + tax : null;
  }
}

/// Extracts GST-relevant fields from OCR text.
class GstInvoiceParser {
  const GstInvoiceParser();

  /// Normalize text: uppercase, replace borders/bullets, collapse horizontal whitespace.
  String _normalize(String text) {
    return text
        .toUpperCase() // <-- key: uppercase everything first
        .replaceAll(RegExp(r'[│┃┊┋║]'), '|') // table borders
        .replaceAll(RegExp(r'[\u2022\u2023\u25E6\u2043\u2219]'), ' ') // bullets
        .replaceAll('\r', '\n')
        .replaceAll('\u00A0', ' ') // NBSP
        // Collapse horizontal whitespace (spaces, tabs) but preserve newlines
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  }

  /// For testing: expose private _normalize
  String normalizeForTest(String text) => _normalize(text);

  GstInvoice parse(String text) {
    final normalized = _normalize(text);
    return GstInvoice(
      gstin: _gstin(normalized),
      hsn: _hsn(normalized),
      invoiceNumber: _invoiceNumber(normalized),
      invoiceDate: _invoiceDate(normalized),
      taxableAmountMinor: _amount(normalized, _taxablePatterns),
      cgstMinor: _amount(normalized, _cgstPatterns),
      sgstMinor: _amount(normalized, _sgstPatterns),
      igstMinor: _amount(normalized, _igstPatterns),
      totalTaxMinor: _amount(normalized, _totalTaxPatterns),
      grandTotalMinor: _amount(normalized, _grandTotalPatterns),
      lineItems: _parseLineItems(normalized),
      rawText: text,
    );
  }

  // ---------------------------------------------------------------------------
  // Line item parsing
  // ---------------------------------------------------------------------------

  /// Attempts to extract line items from the normalized OCR text.
  ///
  /// Uses a robust heuristic approach that works with OCR-collapsed whitespace.
  /// Looks for lines that contain a description followed by numeric values.
  List<GstInvoiceLineItem> _parseLineItems(String text) {
    final lines = text.split('\n');
    final items = <GstInvoiceLineItem>[];

    // Find the table header region by looking for common column labels
    int headerIndex = -1;
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (_looksLikeTableHeader(line)) {
        headerIndex = i;
        break;
      }
    }

    if (headerIndex == -1) {
      return items; // No table found
    }

    // Analyze header to understand what columns to expect
    final columnTypes = _analyzeHeaderStructure(lines[headerIndex]);
    final hasHsn = columnTypes.contains('hsn');
    final hasQty = columnTypes.contains('qty');
    final hasUnit = columnTypes.contains('unit');
    final hasRate = columnTypes.contains('rate');
    final hasTaxable = columnTypes.contains('taxable');
    final hasCgst = columnTypes.contains('cgst');
    final hasSgst = columnTypes.contains('sgst');
    final hasIgst = columnTypes.contains('igst');

    // Parse rows after header until we hit a totals section or empty lines
    for (int i = headerIndex + 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;

      // Stop at totals / grand total / signature lines
      if (_isTotalsLine(line)) break;

      // Stop if we've gone too far (likely past the table)
      if (i - headerIndex > 50) break;

      final item = _parseLineItemHeuristic(line, 
        expectHsn: hasHsn,
        expectQty: hasQty,
        expectUnit: hasUnit,
        expectRate: hasRate,
        expectTaxable: hasTaxable,
        expectCgst: hasCgst,
        expectSgst: hasSgst,
        expectIgst: hasIgst,
      );
      if (item != null) {
        items.add(item);
      }
    }

    return items;
  }

  /// For testing
  bool looksLikeTableHeaderForTest(String line) => _looksLikeTableHeader(line);

  bool _looksLikeTableHeader(String line) {
    final upper = line.toUpperCase();
    // Common header keywords in GST invoices
    final keywords = [
      'DESCRIPTION', 'ITEM', 'PARTICULAR', 'PARTICULARS',
      'HSN', 'SAC',
      'QTY', 'QUANTITY', 'QNTY',
      'UNIT', 'UOM', 'U.QTY',
      'RATE', 'PRICE', 'PER',
      'TAXABLE', 'VALUE', 'AMOUNT', 'AMT',
      'CGST', 'SGST', 'IGST',
      'TOTAL',
    ];

    int matches = 0;
    for (final kw in keywords) {
      if (upper.contains(kw)) matches++;
    }
    // Need at least 3 column indicators to consider it a header
    return matches >= 3;
  }

  /// For testing
  List<String> analyzeHeaderStructureForTest(String headerLine) => _analyzeHeaderStructure(headerLine);

  /// Analyzes the header line to understand column order and types.
  /// Returns a list of column types in order from left to right.
  List<String> _analyzeHeaderStructure(String headerLine) {
    final upper = headerLine.toUpperCase();

    // Define column patterns with their keywords (in order of specificity)
    final columnPatterns = [
      ('description', ['DESCRIPTION', 'ITEM', 'PARTICULAR', 'PARTICULARS']),
      ('hsn', ['HSN', 'SAC', 'HSN/SAC']),
      ('qty', ['QTY', 'QUANTITY', 'QNTY']),
      ('unit', ['UNIT', 'UOM', 'U.QTY']),
      ('rate', ['RATE', 'PRICE', 'PER']),
      ('taxable', ['TAXABLE', 'VALUE', 'AMT', 'AMOUNT']),
      ('cgst', ['CGST']),
      ('sgst', ['SGST']),
      ('igst', ['IGST']),
      ('total', ['TOTAL']),
    ];

    // Find positions of all detected columns
    final detected = <String, int>{};
    for (final (colType, keywords) in columnPatterns) {
      for (final kw in keywords) {
        final idx = upper.indexOf(kw);
        if (idx >= 0) {
          detected[colType] = idx;
          break;
        }
      }
    }

    // Sort by position to get left-to-right order
    final sorted = detected.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    return sorted.map((e) => e.key).toList();
  }

  /// For testing
  Map<String, int> detectColumnsForTest(String headerLine) {
    final upper = headerLine.toUpperCase();
    final columnKeywords = {
      'description': ['DESCRIPTION', 'ITEM', 'PARTICULAR', 'PARTICULARS'],
      'hsn': ['HSN', 'SAC', 'HSN/SAC'],
      'qty': ['QTY', 'QUANTITY', 'QNTY'],
      'unit': ['UNIT', 'UOM', 'U.QTY'],
      'rate': ['RATE', 'PRICE', 'PER'],
      'taxable': ['TAXABLE', 'VALUE', 'AMT', 'AMOUNT'],
      'cgst': ['CGST'],
      'sgst': ['SGST'],
      'igst': ['IGST'],
      'total': ['TOTAL'],
    };

    final positions = <String, int>{};
    for (final entry in columnKeywords.entries) {
      int earliestPos = -1;
      for (final kw in entry.value) {
        final idx = upper.indexOf(kw);
        if (idx >= 0 && (earliestPos == -1 || idx < earliestPos)) {
          earliestPos = idx;
        }
      }
      if (earliestPos >= 0) {
        positions[entry.key] = earliestPos;
      }
    }
    return positions;
  }

  /// For testing
  bool isTotalsLineForTest(String line) => _isTotalsLine(line);

  bool _isTotalsLine(String line) {
    final upper = line.toUpperCase();
    final totalsKeywords = [
      'TOTAL', 'GRAND TOTAL', 'SUB TOTAL', 'NET AMOUNT',
      'ROUND OFF', 'ROUNDOFF', 'AMOUNT PAYABLE',
      'IN WORDS', 'AMOUNT IN WORDS',
      'TAXABLE VALUE', 'ASSESSABLE VALUE', 'ASSESSABLE AMT',
      'CGST:', 'SGST:', 'IGST:', 'CGST ', 'SGST ', 'IGST ',
      'TOTAL GST', 'TOTAL TAX',
    ];
    for (final kw in totalsKeywords) {
      if (upper.contains(kw)) return true;
    }
    return false;
  }

  /// For testing
  GstInvoiceLineItem? parseLineItemHeuristicForTest(String line, {
    bool expectHsn = true,
    bool expectQty = true,
    bool expectUnit = true,
    bool expectRate = true,
    bool expectTaxable = true,
    bool expectCgst = true,
    bool expectSgst = true,
    bool expectIgst = false,
  }) => _parseLineItemHeuristic(line, 
    expectHsn: expectHsn,
    expectQty: expectQty,
    expectUnit: expectUnit,
    expectRate: expectRate,
    expectTaxable: expectTaxable,
    expectCgst: expectCgst,
    expectSgst: expectSgst,
    expectIgst: expectIgst,
  );

  /// Heuristic parsing for lines when column detection fails.
  /// 
  /// Expects a line format like: "Description HSN QTY UNIT RATE TAXABLE CGST SGST IGST TOTAL"
  /// where description is text and the rest are numbers.
  GstInvoiceLineItem? _parseLineItemHeuristic(String line, {
    bool expectHsn = true,
    bool expectQty = true,
    bool expectUnit = true,
    bool expectRate = true,
    bool expectTaxable = true,
    bool expectCgst = true,
    bool expectSgst = true,
    bool expectIgst = false,
  }) {
    // Split by whitespace
    final tokens = line.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
    if (tokens.length < 3) return null; // Need at least description + 2 numbers

    // Find the first token that looks like a number (start of numeric columns)
    int numericStart = -1;
    for (int i = 0; i < tokens.length; i++) {
      if (_looksLikeNumber(tokens[i])) {
        numericStart = i;
        break;
      }
    }
    if (numericStart <= 0) return null; // No numeric columns found

    // Description is everything before the first number
    final description = tokens.take(numericStart).join(' ');
    if (description.trim().isEmpty) return null;

    // Numeric tokens after description
    final nums = tokens.skip(numericStart).where(_looksLikeNumber).toList();
    if (nums.isEmpty) return null;

    // Extract HSN/SAC from the line if present (might be in description area)
    final hsnMatch = RegExp(r'\b(?:HSN|SAC)[:#\s]*([0-9]{4,8})\b').firstMatch(line);
    final hsnSac = hsnMatch?.group(1);

    // Check for exempt
    final isExempt = _isExemptLine(line);

    // Now parse the numeric tokens based on expected columns
    // Typical order: [HSN] [QTY] [UNIT] [RATE] [TAXABLE] [CGST] [SGST] [IGST] [TOTAL]
    // But UNIT is text, not a number, so we expect numbers at specific positions
    
    int numIndex = 0;
    String? hsnFromNums;
    double? quantity;
    int? rateMinor;
    int? taxableAmountMinor;
    int? cgstMinor;
    int? sgstMinor;
    int? igstMinor;

    // If HSN is expected and first numeric token looks like HSN (4-8 digits, no decimal)
    if (expectHsn && nums.isNotEmpty && _looksLikeHsn(nums[0])) {
      hsnFromNums = nums[0];
      numIndex++;
    }

    // If QTY is expected
    if (expectQty && numIndex < nums.length) {
      quantity = _parseQty(nums[numIndex]);
      numIndex++;
    }

    // UNIT is text, skip it in numeric parsing (it would have been in description)

    // If RATE is expected
    if (expectRate && numIndex < nums.length) {
      rateMinor = _parseAmountMinor(nums[numIndex]);
      numIndex++;
    }

    // If TAXABLE is expected
    if (expectTaxable && numIndex < nums.length) {
      taxableAmountMinor = _parseAmountMinor(nums[numIndex]);
      numIndex++;
    }

    // Tax columns - expect either CGST+SGST (intra-state) or IGST (inter-state)
    // We determine this from the invoice-level supply type if available, 
    // but here we infer from presence of numbers
    if (expectCgst && expectSgst && numIndex + 1 < nums.length) {
      // Two tax columns likely CGST and SGST
      cgstMinor = _parseAmountMinor(nums[numIndex]);
      sgstMinor = _parseAmountMinor(nums[numIndex + 1]);
      numIndex += 2;
    } else if (expectIgst && numIndex < nums.length) {
      // Single tax column likely IGST
      igstMinor = _parseAmountMinor(nums[numIndex]);
      numIndex++;
    } else if (expectCgst && numIndex < nums.length) {
      // Only CGST
      cgstMinor = _parseAmountMinor(nums[numIndex]);
      numIndex++;
    } else if (expectSgst && numIndex < nums.length) {
      // Only SGST
      sgstMinor = _parseAmountMinor(nums[numIndex]);
      numIndex++;
    }

    // Try to compute rates from amounts
    double? cgstRate;
    double? sgstRate;
    double? igstRate;

    if (taxableAmountMinor != null && taxableAmountMinor > 0) {
      if (cgstMinor != null && cgstMinor > 0) {
        cgstRate = (cgstMinor / taxableAmountMinor * 100);
        cgstRate = _roundToGstRate(cgstRate);
      }
      if (sgstMinor != null && sgstMinor > 0) {
        sgstRate = (sgstMinor / taxableAmountMinor * 100);
        sgstRate = _roundToGstRate(sgstRate);
      }
      if (igstMinor != null && igstMinor > 0) {
        igstRate = (igstMinor / taxableAmountMinor * 100);
        igstRate = _roundToGstRate(igstRate);
      }
    }

    // If we got HSN from the line regex, prefer it
    final finalHsn = hsnSac ?? hsnFromNums;

    // For exempt lines, tax is not applicable (null), not zero
    final cgstFinal = isExempt ? null : cgstMinor;
    final sgstFinal = isExempt ? null : sgstMinor;
    final igstFinal = isExempt ? null : igstMinor;
    final cgstRateFinal = isExempt ? null : cgstRate;
    final sgstRateFinal = isExempt ? null : sgstRate;
    final igstRateFinal = isExempt ? null : igstRate;

    return GstInvoiceLineItem(
      description: description.trim(),
      quantity: quantity,
      // Unit is not captured in heuristic parsing
      rateMinor: rateMinor,
      hsnSac: finalHsn?.trim(),
      taxableAmountMinor: taxableAmountMinor,
      cgstMinor: cgstFinal,
      sgstMinor: sgstFinal,
      igstMinor: igstFinal,
      cgstRate: cgstRateFinal,
      sgstRate: sgstRateFinal,
      igstRate: igstRateFinal,
      isExempt: isExempt,
    );
  }

  bool _looksLikeNumber(String s) {
    return RegExp(r'^[\d,\.]+$').hasMatch(s.replaceAll(',', ''));
  }

  /// Checks if a token looks like an HSN/SAC code (4-8 digits, no decimal)
  bool _looksLikeHsn(String s) {
    final cleaned = s.replaceAll(',', '');
    return RegExp(r'^\d{4,8}$').hasMatch(cleaned);
  }

  double? _parseQty(String? s) {
    if (s == null) return null;
    final cleaned = s.replaceAll(',', '').trim();
    return double.tryParse(cleaned);
  }

  int? _parseAmountMinor(String? s) {
    if (s == null) return null;
    final m = RegExp(r'(?:RS\.?|INR|₹)?\s*(\d{1,3}(?:,\d{2,3})+|\d+)(?:\.(\d{1,2}))?')
        .firstMatch(s);
    if (m == null) return null;
    final rupees = int.tryParse(m.group(1)!.replaceAll(',', '')) ?? 0;
    final paise = m.group(2) != null
        ? int.tryParse(m.group(2)!.padRight(2, '0')) ?? 0
        : 0;
    final minor = rupees * 100 + paise;
    return minor; // Return 0 for explicit 0.00, null only when no match
  }

  double _roundToGstRate(double rate) {
    // Common GST rates: 0, 0.25, 1.5, 2.5, 3, 5, 6, 9, 12, 14, 18, 28
    const commonRates = [0.0, 0.25, 1.5, 2.5, 3.0, 5.0, 6.0, 9.0, 12.0, 14.0, 18.0, 28.0];
    double closest = commonRates.first;
    double minDiff = (rate - closest).abs();
    for (final r in commonRates) {
      final diff = (rate - r).abs();
      if (diff < minDiff) {
        minDiff = diff;
        closest = r;
      }
    }
    return closest;
  }

  bool _isExemptLine(String line) {
    final upper = line.toUpperCase();
    final exemptKeywords = ['EXEMPT', 'NIL', 'ZERO RATED', 'NON-GST', 'NO GST'];
    for (final kw in exemptKeywords) {
      if (upper.contains(kw)) return true;
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // GSTIN — 2(state) + 10(PAN) + 1(entity) + 1('Z') + 1(checksum) = 15 chars
  // ---------------------------------------------------------------------------

  static final _gstinPattern = RegExp(
    r'\b(?:GSTIN|GST\s*IN|GST\s*NO)[::\s]*([0-9]{2}[A-Z0-9]{10}[A-Z0-9]{3})\b',
  );

  String? _gstin(String text) {
    final match = _gstinPattern.firstMatch(text);
    if (match != null) {
      final cleaned = _cleanGstin(match.group(1)!);
      if (_looksLikeGstin(cleaned)) return cleaned;
    }
    // Fallback: scan for any 15-char alnum that looks like a GSTIN
    for (final m in RegExp(r'\b[0-9]{2}[A-Z0-9]{13}\b').allMatches(text)) {
      final cleaned = _cleanGstin(m.group(0)!);
      if (_looksLikeGstin(cleaned)) return cleaned;
    }
    return null;
  }

  static String _cleanGstin(String raw) => raw.replaceAll(RegExp(r'[^A-Z0-9]'), '').toUpperCase();

  static bool _looksLikeGstin(String v) {
    if (v.length != 15) return false;
    // First two digits = state code (01-38)
    final state = int.tryParse(v.substring(0, 2));
    if (state == null || state < 1 || state > 38) return false;
    // PAN-like middle 10
    return RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$').hasMatch(v.substring(2, 12));
  }

  // ---------------------------------------------------------------------------
  // HSN / SAC — 4/6/8 digits, often preceded by "HSN" or "SAC"
  // ---------------------------------------------------------------------------

  static final _hsnPattern = RegExp(
    r'\b(?:HSN|SAC)[:#]*\s*([0-9]{4,8})\b',
  );

  String? _hsn(String text) {
    final match = _hsnPattern.firstMatch(text);
    if (match != null) return match.group(1);
    return null;
  }

  // ---------------------------------------------------------------------------
  // Invoice number & date
  // ---------------------------------------------------------------------------

  static final _invNoPattern = RegExp(
    r'\b(?:INVOICE|BILL|INV)\s*(?:NO|NUM|NUMBER|#)?[:#\s]*([A-Z0-9\-\/]{3,20})\b',
  );

  int? _invoiceNumber(String text) {
    final match = _invNoPattern.firstMatch(text);
    if (match == null) return null;
    final raw = match.group(1)!;
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits);
  }

  static final _datePatterns = <RegExp>[
    RegExp(r'\b(?:INVOICE|BILL|DATE)[:]\s*(\d{1,2}[./-]\d{1,2}[./-]\d{2,4})'),
    RegExp(r'\b(?:DATED?)[:]\s*(\d{1,2}[./-]\d{1,2}[./-]\d{2,4})'),
    RegExp(r'\b(\d{1,2}[./-]\d{1,2}[./-]\d{4})\b'),
  ];

  DateTime? _invoiceDate(String text) {
    for (final p in _datePatterns) {
      final m = p.firstMatch(text);
      if (m != null) {
        final d = _parseDate(m.group(1)!);
        if (d != null) return d;
      }
    }
    return null;
  }

  static DateTime? _parseDate(String raw) {
    final parts = raw.split(RegExp(r'[/.-]'));
    if (parts.length != 3) return null;
    int d = int.tryParse(parts[0]) ?? 0;
    int m = int.tryParse(parts[1]) ?? 0;
    int y = int.tryParse(parts[2]) ?? 0;
    if (y < 100) y += y < 50 ? 2000 : 1900;
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    if (dt.year != y || dt.month != m || dt.day != d) return null;
    return dt;
  }

  // ---------------------------------------------------------------------------
  // Amounts — each field has multiple label variants.
  // ---------------------------------------------------------------------------

  static final _taxablePatterns = <RegExp>[
    RegExp(r'\b(?:TAXABLE|ASSESSABLE)\s*(?:VALUE|AMOUNT|AMT)[:]\s*'),
    RegExp(r'\b(?:SUB\s*TOTAL|NET\s*AMOUNT)[:]\s*'),
  ];

  static final _cgstPatterns = <RegExp>[
    RegExp(r'\bCGST[:]\s*'),
    RegExp(r'\bCENTRAL\s*GST[:]\s*'),
  ];

  static final _sgstPatterns = <RegExp>[
    RegExp(r'\bSGST[:]\s*'),
    RegExp(r'\bSTATE\s*GST[:]\s*'),
  ];

  static final _igstPatterns = <RegExp>[
    RegExp(r'\bIGST[:]\s*'),
    RegExp(r'\bINTEGRATED\s*GST[:]\s*'),
  ];

  static final _totalTaxPatterns = <RegExp>[
    RegExp(r'\bTOTAL\s*GST[:]\s*'),
    RegExp(r'\bTAX\s*(?:AMOUNT|AMT)[:]\s*'),
  ];

  static final _grandTotalPatterns = <RegExp>[
    RegExp(r'\b(?:GRAND\s*TOTAL|INVOICE\s*TOTAL|TOTAL\s*AMOUNT|AMOUNT\s*PAYABLE)[:]\s*'),
    RegExp(r'\b(?:TOTAL|PAYABLE)[:]\s*'),
  ];

  int? _amount(String text, List<RegExp> patterns) {
    for (final p in patterns) {
      final m = p.firstMatch(text);
      if (m != null) {
        final after = text.substring(m.end).trim();
        final amt = _firstAmount(after);
        if (amt != null) return amt;
      }
    }
    return null;
  }

  static int? _firstAmount(String text) {
    // INR with optional lakh commas, optional paise
    final m = RegExp(r'(?:RS\.?|INR|₹)?\s*(\d{1,3}(?:,\d{2,3})+|\d+)(?:\.(\d{1,2}))?').firstMatch(text);
    if (m == null) return null;
    final rupees = int.tryParse(m.group(1)!.replaceAll(',', '')) ?? 0;
    final paise = m.group(2) != null
        ? int.tryParse(m.group(2)!.padRight(2, '0')) ?? 0
        : 0;
    final minor = rupees * 100 + paise;
    return minor > 0 ? minor : null;
  }
}

/// Convenience: turn a parsed invoice into a prefill for the Quick Entry sheet.
QuickEntryPrefill? invoiceToPrefill(GstInvoice inv) {
  final amount = inv.grandTotalMinor ?? inv.totalGstMinor ?? inv.taxableAmountMinor;
  if (amount == null || amount <= 0) return null;

  final parts = <String>[];
  if (inv.gstin != null) parts.add('GSTIN: ${inv.gstin}');
  if (inv.hsn != null) parts.add('HSN: ${inv.hsn}');
  if (inv.invoiceNumber != null) parts.add('Inv: ${inv.invoiceNumber}');
  if (inv.invoiceDate != null) parts.add('Date: ${_dmy(inv.invoiceDate!)}');
  if (inv.supplyType != null) parts.add(inv.supplyType!);

  // Add line items summary if present
  if (inv.lineItems.isNotEmpty) {
    final taxableLines = inv.lineItems.where((l) => !l.isExempt).length;
    final exemptLines = inv.lineItems.where((l) => l.isExempt).length;
    final hsnCodes = inv.lineItems
        .map((l) => l.hsnSac)
        .whereType<String>()
        .toSet()
        .join(', ');
    if (taxableLines > 0) parts.add('$taxableLines taxable line(s)');
    if (exemptLines > 0) parts.add('$exemptLines exempt line(s)');
    if (hsnCodes.isNotEmpty) parts.add('HSN: $hsnCodes');
  }

  final note = parts.join(' · ');

  return QuickEntryPrefill(
    amountMinor: amount,
    kind: TxKind.expense,
    note: note.isEmpty ? null : note,
    date: inv.invoiceDate,
    source: DataSource.import,
  );
}

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
