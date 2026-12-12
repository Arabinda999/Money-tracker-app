import 'dart:math' as math;

/// Text helpers shared by the document extractor and the OCR service.
///
/// Everything here is pure Dart so it can run in a background isolate and be
/// unit-tested without a device or a plugin.

const _devanagariDigits = '०१२३४५६७८९';
const _odiaDigits = '୦୧୨୩୪୫୬୭୮୯';

/// Replaces Devanagari and Odia digits with ASCII digits and normalises the
/// punctuation ML Kit tends to emit (non-breaking spaces, rupee variants and
/// the Devanagari danda).
String normalizeDocumentText(String input) {
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    final dev = _devanagariDigits.indexOf(ch);
    final odia = _odiaDigits.indexOf(ch);
    if (dev >= 0) {
      buffer.write(dev);
    } else if (odia >= 0) {
      buffer.write(odia);
    } else if (ch == '\u00a0' || ch == '\u2007' || ch == '\u202f') {
      buffer.write(' ');
    } else if (ch == '\u0964' || ch == '\u0965') {
      buffer.write('\n');
    } else if (ch == '\u2013' || ch == '\u2014') {
      buffer.write('-');
    } else {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

/// One sensitive token that was masked.
class Redaction {
  final String kind;
  final String last4;

  const Redaction(this.kind, this.last4);
}

class RedactedText {
  final String text;
  final List<Redaction> redactions;

  const RedactedText(this.text, this.redactions);
}

final _pan = RegExp(r'\b[A-Z]{5}[0-9]{4}[A-Z]\b');
// Aadhaar is only masked when it is grouped or explicitly labelled: a bare
// 12-digit invoice/reference number is common and must not be mangled.
final _aadhaarGrouped = RegExp(r'\b[2-9][0-9]{3}\s[0-9]{4}\s[0-9]{4}\b');
final _aadhaarLabelled = RegExp(
  r'\b(?:aadhaar|aadhar|uid)\s*(?:no\.?|number)?\s*[:#-]?\s*([2-9][0-9]{11})\b',
  caseSensitive: false,
);
final _card = RegExp(r'\b(?:[0-9][ -]?){13,19}\b');
final _cvv = RegExp(
  r'\b(?:cvv|cvc)\s*[:#-]?\s*[0-9]{3,4}\b',
  caseSensitive: false,
);
final _accountFull = RegExp(
  r'\b(?:a/c|account|acct)\s*(?:no\.?|number)?\s*[:#-]?\s*([0-9]{8,18})\b',
  caseSensitive: false,
);

/// Masks PAN, Aadhaar, full card numbers, CVVs and full account numbers while
/// keeping a last-4 hint where the review screen can use it.
///
/// This runs **before** any text is persisted or handed to an optional LLM.
/// Card numbers, CVV, PAN and Aadhaar are never uploaded in any mode.
RedactedText redactSensitiveText(String input) {
  var text = input;
  final found = <Redaction>[];

  text = text.replaceAllMapped(_cvv, (m) {
    found.add(const Redaction('CVV', ''));
    return 'CVV: ***';
  });

  text = text.replaceAllMapped(_pan, (m) {
    final value = m.group(0)!;
    found.add(Redaction('PAN', value.substring(value.length - 4)));
    return 'PAN: ******${value.substring(value.length - 4)}';
  });

  // An explicitly labelled account number wins over the looser card matcher.
  text = text.replaceAllMapped(_accountFull, (m) {
    final digits = m.group(1)!;
    if (digits.length < 8) return m.group(0)!;
    found.add(Redaction('account', digits.substring(digits.length - 4)));
    return 'A/c XXXX${digits.substring(digits.length - 4)}';
  });

  // Card numbers: 13-19 digits, optionally grouped. Only mask groups that
  // survive the Luhn check or that sit next to a card keyword, so ordinary
  // long reference numbers on an invoice are not mangled.
  final lines = text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!_card.hasMatch(line)) continue;
    final cardish = RegExp(
      r'(card|debit|credit|visa|master|rupay)',
      caseSensitive: false,
    );
    final nearby =
        cardish.hasMatch(line) || (i > 0 && cardish.hasMatch(lines[i - 1]));
    lines[i] = line.replaceAllMapped(_card, (m) {
      final digits = m.group(0)!.replaceAll(RegExp(r'[^0-9]'), '');
      if (digits.length < 13 || digits.length > 19) return m.group(0)!;
      if (!nearby && !_luhn(digits)) return m.group(0)!;
      found.add(Redaction('card', digits.substring(digits.length - 4)));
      return 'XXXX XXXX XXXX ${digits.substring(digits.length - 4)}';
    });
  }
  text = lines.join('\n');

  // Aadhaar last, once card/account numbers are already masked.
  text = text.replaceAllMapped(_aadhaarGrouped, (m) {
    final digits = m.group(0)!.replaceAll(RegExp(r'\s'), '');
    found.add(Redaction('Aadhaar', digits.substring(digits.length - 4)));
    return 'XXXX XXXX ${digits.substring(digits.length - 4)}';
  });
  text = text.replaceAllMapped(_aadhaarLabelled, (m) {
    final digits = m.group(1)!;
    found.add(Redaction('Aadhaar', digits.substring(digits.length - 4)));
    return 'Aadhaar: XXXX XXXX ${digits.substring(digits.length - 4)}';
  });

  return RedactedText(text, found);
}

bool _luhn(String digits) {
  var sum = 0;
  var doubleIt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var d = digits.codeUnitAt(i) - 48;
    if (doubleIt) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
    doubleIt = !doubleIt;
  }
  return sum % 10 == 0;
}

/// True when the text contains a meaningful amount of Odia script. ML Kit's
/// bundled models cover Latin and Devanagari only, so the UI must say so
/// instead of pretending the scan worked.
bool looksLikeOdia(String text) {
  var odia = 0;
  for (final rune in text.runes) {
    if (rune >= 0x0B00 && rune <= 0x0B7F) odia++;
  }
  return odia > 8;
}

const _monthNames = <String, int>{
  'jan': 1,
  'january': 1,
  'feb': 2,
  'february': 2,
  'mar': 3,
  'march': 3,
  'apr': 4,
  'april': 4,
  'may': 5,
  'jun': 6,
  'june': 6,
  'jul': 7,
  'july': 7,
  'aug': 8,
  'august': 8,
  'sep': 9,
  'sept': 9,
  'september': 9,
  'oct': 10,
  'october': 10,
  'nov': 11,
  'november': 11,
  'dec': 12,
  'december': 12,
};

/// Parses the date formats printed on Indian financial documents.
///
/// Day-first is the default because that is what Indian lenders print. An
/// ISO `yyyy-mm-dd` is accepted first, then `dd/mm/yyyy`, `dd-mm-yyyy`,
/// `dd.mm.yyyy`, `dd MMM yyyy` and `dd MMM yy`. Returns null when the date is
/// not a real calendar date.
DateTime? parseIndianDate(String raw) {
  final text = raw.trim().replaceAll(RegExp(r'[,\u00a0]'), ' ');
  final iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(text);
  if (iso != null) {
    return _safeDate(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
  }

  final numeric = RegExp(
    r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{2,4})',
  ).firstMatch(text);
  if (numeric != null) {
    final a = int.parse(numeric.group(1)!);
    final b = int.parse(numeric.group(2)!);
    var year = int.parse(numeric.group(3)!);
    if (year < 100) year += year >= 70 ? 1900 : 2000;
    // Indian documents are day-first. If the first number cannot be a day,
    // fall back to month-first rather than throwing the date away.
    final day = a > 31 ? b : a;
    final month = a > 31 ? a : b;
    return _safeDate(year, month, day);
  }

  final named = RegExp(
    r'^(\d{1,2})[\s-]+([A-Za-z]{3,9})[\s,-]+(\d{2,4})',
  ).firstMatch(text);
  if (named != null) {
    final month = _monthNames[named.group(2)!.toLowerCase()];
    if (month == null) return null;
    var year = int.parse(named.group(3)!);
    if (year < 100) year += year >= 70 ? 1900 : 2000;
    return _safeDate(year, month, int.parse(named.group(1)!));
  }

  final monthFirst = RegExp(
    r'^([A-Za-z]{3,9})[\s-]+(\d{1,2})[\s,-]+(\d{4})',
  ).firstMatch(text);
  if (monthFirst != null) {
    final month = _monthNames[monthFirst.group(1)!.toLowerCase()];
    if (month == null) return null;
    return _safeDate(
      int.parse(monthFirst.group(3)!),
      month,
      int.parse(monthFirst.group(2)!),
    );
  }
  return null;
}

DateTime? _safeDate(int year, int month, int day) {
  if (year < 1900 || year > 2200 || month < 1 || month > 12) return null;
  if (day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

/// Finds the first date in a free-form string (used for label/value blocks).
DateTime? firstDateIn(String raw) {
  final matches = RegExp(
    r'(\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4}|\d{1,2}[\s-]+[A-Za-z]{3,9}[\s,-]+\d{2,4}|\d{4}[-/.]\d{1,2}[-/.]\d{1,2})',
  ).allMatches(raw);
  for (final m in matches) {
    final parsed = parseIndianDate(m.group(0)!);
    if (parsed != null) return parsed;
  }
  return null;
}

/// Parses Indian money notation: `₹1,23,456.78`, `Rs 5,00,000/-`, `5 lakh`,
/// `1.2 crore`, `75k`. Returns paise.
int? parseIndianMoneyMinor(String raw) {
  var text = raw.toLowerCase().replaceAll('\u20b9', ' ');
  text = text.replaceAll(RegExp(r'\b(rs\.?|inr|rupees?)\b'), ' ');
  text = text.replaceAll(',', '').replaceAll(' ', '');

  final match = RegExp(
    r'(-?\d+(?:\.\d{1,4})?)\s*(lakh|lakhs|lac|lacs|lack|lacks|crore|cr|k|thousand)?',
  ).firstMatch(text);
  if (match == null) return null;
  final number = double.tryParse(match.group(1)!);
  if (number == null) return null;
  final unit = match.group(2);
  var multiplier = 1.0;
  switch (unit) {
    case 'lakh':
    case 'lakhs':
    case 'lac':
    case 'lacs':
    case 'lack':
    case 'lacks':
      multiplier = 100000;
    case 'crore':
    case 'cr':
      multiplier = 10000000;
    case 'k':
    case 'thousand':
      multiplier = 1000;
  }
  return (number * multiplier * 100).round();
}

/// Parses a percentage rate and ignores "p.a.", "floating", "reducing", etc.
double? parsePercent(String raw) {
  final match = RegExp(r'(\d{1,2}(?:\.\d{1,4})?)\s*%?').firstMatch(raw.trim());
  if (match == null) return null;
  final value = double.tryParse(match.group(1)!);
  if (value == null || value > 100) return null;
  return value;
}

/// Parses tenure in months from "20 years", "240 months", "5 yrs", "18 mo", "240".
int? parseTenureMonths(String raw) {
  final text = raw.toLowerCase().trim();
  final years = RegExp(
    r'(\d{1,2}(?:\.\d+)?)\s*(?:years?|yrs?|y)\b',
  ).firstMatch(text);
  if (years != null) {
    final value = double.tryParse(years.group(1)!);
    if (value != null) return (value * 12).round();
  }
  final months = RegExp(r'(\d{1,3})\s*(?:months?|mos?|m)\b').firstMatch(text);
  if (months != null) return int.tryParse(months.group(1)!);
  // Fallback: bare number (treat as months)
  final bare = RegExp(r'^(\d{1,3})$').firstMatch(text);
  if (bare != null) return int.tryParse(bare.group(1)!);
  return null;
}

/// Parses a due day ("5th of every month", "due date 7", "EMI on 10th").
int? parseDueDay(String raw) {
  final match = RegExp(r'(\d{1,2})(?:st|nd|rd|th)?').firstMatch(raw);
  if (match == null) return null;
  final day = int.tryParse(match.group(1)!);
  if (day == null || day < 1 || day > 31) return null;
  return day;
}

/// Formats paise the way Indian lenders print them, without the rupee sign
/// (used in snippets and test expectations).
String formatRupees(int paise) {
  final sign = paise < 0 ? '-' : '';
  final value = paise.abs() / 100;
  final whole = value.floor();
  final fraction = value - whole;
  final digits = whole.toString();
  final last3 = digits.length <= 3
      ? digits
      : digits.substring(digits.length - 3);
  var head = digits.length <= 3 ? '' : digits.substring(0, digits.length - 3);
  final groups = <String>[];
  while (head.length > 2) {
    groups.insert(0, head.substring(head.length - 2));
    head = head.substring(0, head.length - 2);
  }
  if (head.isNotEmpty) groups.insert(0, head);
  final grouped = [...groups, last3].where((s) => s.isNotEmpty).join(',');
  if (fraction == 0) return '$sign$grouped';
  return '$sign$grouped.${(fraction * 100).round().toString().padLeft(2, '0')}';
}

/// Rounds a double percentage to one decimal place.
double roundRate(double rate) => (rate * 10).roundToDouble() / 10;

/// Median of a list, used by the extractor to reject a single stray number.
double? median(List<double> values) {
  if (values.isEmpty) return null;
  final sorted = [...values]..sort();
  final mid = sorted.length ~/ 2;
  if (sorted.length.isOdd) return sorted[mid];
  return (sorted[mid - 1] + sorted[mid]) / 2;
}

/// A tiny helper for tests and confidence scoring: closeness in [0, 1].
double closeness(double a, double b, {double tolerance = 0.05}) {
  if (tolerance <= 0) return a == b ? 1 : 0;
  final diff = (a - b).abs();
  return math.max(0, 1 - diff / tolerance);
}
