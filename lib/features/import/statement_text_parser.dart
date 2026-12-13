import '../../core/formatting/app_date.dart';
import '../../domain/models/enums.dart';
import 'bank_layout_presets.dart';

/// One transaction row read from a bank statement's text layer.
class StatementRow {
  final DateTime date;
  final int amountMinor;
  final TxKind kind;
  final String description;
  final String? merchant;

  const StatementRow({
    required this.date,
    required this.amountMinor,
    required this.kind,
    required this.description,
    this.merchant,
  });
}

/// Turns the plain text of a bank statement into transaction rows.
///
/// The parser is intentionally forgiving: banks print dates, narration,
/// amounts and running balances in slightly different orders, so it anchors on
/// the date at the start of a row and on decimal money tokens near the end.
/// Every row is later shown in the normal CSV import preview before anything is
/// written, which keeps a heuristic misread visible and reversible.
class StatementTextParser {
  final BankLayoutPreset preset;

  const StatementTextParser({this.preset = genericPreset});

  /// The generic preset used when no bank-specific one is selected.
  static const BankLayoutPreset genericPreset = BankLayoutPreset(
    name: 'Auto-detect (Generic)',
    key: 'generic',
    datePatterns: [
      r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
      r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      r'^(\d{4})-(\d{1,2})-(\d{1,2})',
    ],
    creditKeywords: [
      'cr',
      'credit',
      'deposit',
      'deposited',
      'received',
      'refund',
      'reversal',
      'salary',
      'interest',
      'cashback',
      'inward',
      'neft cr',
      'imps cr',
      'rtgs cr',
      'upi cr',
    ],
    debitKeywords: [
      'dr',
      'debit',
      'withdrawal',
      'withdrawn',
      'paid',
      'payment',
      'purchase',
      'sent',
      'emi',
      'charge',
      'fee',
      'atm',
      'pos',
      'outward',
      'neft dr',
      'imps dr',
      'rtgs dr',
      'upi dr',
    ],
    skipKeywords: [
      'opening balance',
      'closing balance',
      'brought forward',
      'carried forward',
      'statement period',
      'page',
      'account summary',
    ],
    narrationAfterAmount: true,
  );

  List<StatementRow> parse(String text) {
    final rows = <StatementRow>[];
    for (final line in _groupRows(text)) {
      final row = _parseRow(line);
      if (row != null) rows.add(row);
    }
    return rows;
  }

  /// A row can wrap across several printed lines; start a new group whenever a
  /// line begins with a date and append everything else to the current group.
  List<String> _groupRows(String text) {
    final groups = <String>[];
    StringBuffer? current;
    for (final raw in text.replaceAll('\r', '\n').split('\n')) {
      final line = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (line.isEmpty) continue;
      if (_dateAt(line) != null) {
        if (current != null) groups.add(current.toString().trim());
        current = StringBuffer(line);
      } else if (current != null) {
        current
          ..write(' ')
          ..write(line);
      }
    }
    if (current != null) groups.add(current.toString().trim());
    return groups;
  }

  StatementRow? _parseRow(String line) {
    final dateMatch = _dateAt(line);
    if (dateMatch == null) return null;

    var rest = line.substring(dateMatch.end).trim();
    if (rest.isEmpty) return null;

    // Currency prefixes would otherwise hide the amount behind a period.
    rest = rest
        .replaceAll(RegExp(r'\b(?:rs\.?|inr)\s*', caseSensitive: false), ' ')
        .replaceAll('₹', ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (rest.isEmpty) return null;

    // Ignore statement furniture that also carries a date (period headings).
    final head = rest.toLowerCase();
    if (_shouldSkipLine(head)) {
      return null;
    }

    final money = _moneyTokens(rest);
    if (money.isEmpty) return null;

    final decimals = [
      for (final token in money)
        if (token.text.contains('.') || token.text.contains(',')) token,
    ];

    // Prefer tokens printed with paise; the last one is normally the running
    // balance and the one before it the transaction amount.
    _MoneyToken amountToken;
    if (decimals.length >= 2) {
      amountToken = decimals[decimals.length - 2];
    } else if (decimals.length == 1) {
      amountToken = decimals.single;
    } else {
      amountToken = money.last;
    }

    final amountMinor = _parseAmount(amountToken.text);
    if (amountMinor == null || amountMinor <= 0) return null;

    var description = rest
        .substring(0, amountToken.start)
        .replaceAll(RegExp(r'[\s\-/|:]+$'), '')
        .trim();
    if (!description.contains(RegExp(r'[A-Za-z]')) ||
        preset.narrationAfterAmount) {
      // Some banks print the narration after the amount columns.
      final tail = rest.substring(money.last.start + money.last.text.length);
      final newDescription = tail
          .replaceAll(RegExp(r'^[\s\-/|:]+'), '')
          .replaceAll(RegExp(r'[\s\-/|:]+$'), '')
          .trim();
      if (newDescription.isNotEmpty) {
        description = newDescription;
      }
    }
    if (description.isEmpty) return null;

    final kind = _kind(description);
    final merchant = _merchant(description);

    return StatementRow(
      date: dateMatch.date,
      amountMinor: amountMinor,
      kind: kind,
      description: description.length > 140
          ? description.substring(0, 140).trim()
          : description,
      merchant: merchant,
    );
  }

  bool _shouldSkipLine(String lowerLine) {
    for (final keyword in preset.skipKeywords) {
      if (lowerLine.contains(keyword.toLowerCase())) return true;
    }
    return false;
  }

  TxKind _kind(String description) {
    final text = ' ${description.toLowerCase()} ';

    // Check for explicit CR/DR markers first if the preset supports it
    if (preset.hasExplicitCreditDebit) {
      final hasCr = RegExp(r'\b(cr|credit)\b').hasMatch(text);
      final hasDr = RegExp(r'\b(dr|debit)\b').hasMatch(text);
      if (hasCr && !hasDr) return TxKind.income;
      if (hasDr && !hasCr) return TxKind.expense;
    }

    // Check preset-specific keywords
    for (final keyword in preset.creditKeywords) {
      if (RegExp(r'\b' + RegExp.escape(keyword) + r'\b').hasMatch(text)) {
        return TxKind.income;
      }
    }
    for (final keyword in preset.debitKeywords) {
      if (RegExp(r'\b' + RegExp.escape(keyword) + r'\b').hasMatch(text)) {
        return TxKind.expense;
      }
    }

    // Fallback to generic detection
    final credit = RegExp(
      r'\b(cr|credit|deposit|deposited|received|refund|reversal|salary|'
      r'interest|cashback|inward)\b',
    ).hasMatch(text);
    final debit = RegExp(
      r'\b(dr|debit|withdrawal|withdrawn|paid|payment|purchase|sent|'
      r'emi|charges?|fee|atm|pos|outward)\b',
    ).hasMatch(text);

    if (credit && !debit) return TxKind.income;
    return TxKind.expense;
  }

  String? _merchant(String description) {
    // Try preset-specific merchant pattern first
    if (preset.merchantPattern != null) {
      final match = RegExp(preset.merchantPattern!).firstMatch(description);
      if (match != null && match.groupCount >= 1) {
        final merchant = match.group(1)!.trim();
        if (merchant.length >= 3) {
          return _titleCaseIfShouting(merchant);
        }
      }
    }

    // Fallback to generic extraction
    final segments = description
        .split(RegExp(r'[\/|\-–—]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (segments.isEmpty) return null;

    const noise = {
      'upi',
      'neft',
      'imps',
      'rtgs',
      'pos',
      'atm',
      'ach',
      'ecs',
      'si',
      'nach',
      'txn',
      'ref',
      'transfer',
      'payment',
      'paid',
      'sent',
      'received',
      'from',
      'to',
      'by',
      'dr',
      'cr',
      'in',
      'na',
    };

    String? best;
    var bestLetters = 0;
    for (final segment in segments) {
      var cleaned = segment.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
      // Drop reference tails and UPI handles, keep the human part.
      cleaned = cleaned.split('@').first.trim();
      cleaned = cleaned.replaceAll(RegExp(r'^[^A-Za-z0-9]+'), '');
      cleaned = cleaned.replaceAll(RegExp(r'[^A-Za-z0-9 ]+$'), '');
      cleaned = cleaned.replaceAll(RegExp(r'\b\d{3,}\b'), ' ');
      cleaned = cleaned.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
      if (cleaned.length < 3) continue;
      if (noise.contains(cleaned.toLowerCase())) continue;
      final letters = cleaned.replaceAll(RegExp(r'[^A-Za-z]'), '').length;
      if (letters < 3) continue;
      if (letters > bestLetters) {
        best = cleaned;
        bestLetters = letters;
      }
    }
    if (best == null) return null;
    if (best.length > 60) best = best.substring(0, 60).trim();
    return _titleCaseIfShouting(best);
  }

  static String _titleCaseIfShouting(String value) {
    final letters = value.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (letters.isEmpty || letters != letters.toUpperCase()) return value;
    return value
        .split(' ')
        .map(
          (word) => word.isEmpty
              ? word
              : '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  // ---------------------------------------------------------------------------
  // Dates

  _DateMatch? _dateAt(String line) {
    final trimmed = line.trimLeft();
    // Statements often print a serial number before the date.
    final serial = RegExp(r'^\d{1,3}[.)]\s+').firstMatch(trimmed);
    final offset = serial?.end ?? 0;
    final rest = trimmed.substring(offset);

    for (final patternStr in preset.datePatterns) {
      final pattern = RegExp(patternStr);
      final match = pattern.matchAsPrefix(rest);
      if (match == null) continue;
      final date = _buildDate(match);
      if (date == null) continue;
      return _DateMatch(date, offset + match.end);
    }
    return null;
  }

  DateTime? _buildDate(Match match) {
    final int year;
    final int? month;
    final int day;

    if (match.group(1)!.length == 4) {
      year = int.parse(match.group(1)!);
      month = int.parse(match.group(2)!);
      day = int.parse(match.group(3)!);
    } else {
      day = int.parse(match.group(1)!);
      final middle = match.group(2)!;
      month = int.tryParse(middle) ?? _monthNumber(middle);
      year = _year(match.group(3)!);
    }

    if (month == null || month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    return date;
  }

  static int _year(String raw) {
    final value = int.parse(raw);
    if (raw.length == 4) return value;
    return value < 70 ? 2000 + value : 1900 + value;
  }

  static int? _monthNumber(String name) {
    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final key = name.toLowerCase();
    return months[key.length >= 3 ? key.substring(0, 3) : key];
  }

  // ---------------------------------------------------------------------------
  // Money

  static final _moneyPattern = RegExp(
    r'(?<![\d,])(?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?(?![\d])',
  );

  static List<_MoneyToken> _moneyTokens(String text) {
    return [
      for (final match in _moneyPattern.allMatches(text))
        _MoneyToken(start: match.start, text: match.group(0)!),
    ];
  }

  static int? _parseAmount(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isEmpty) return null;
    final value = double.tryParse(cleaned);
    if (value == null || !value.isFinite || value <= 0) return null;
    final minor = (value * 100).round();
    return minor > 0 ? minor : null;
  }
}

class _DateMatch {
  final DateTime date;
  final int end;
  const _DateMatch(this.date, this.end);
}

class _MoneyToken {
  final int start;
  final String text;
  const _MoneyToken({required this.start, required this.text});
}

/// Convert parsed rows into the CSV shape understood by `CsvImportService`.
///
/// Reusing that pipeline gives PDF imports the same preview, duplicate
/// detection, category matching and write path as spreadsheet imports.
String statementRowsToCsv(
  List<StatementRow> rows, {
  required String accountName,
}) {
  final buffer = StringBuffer();

  void writeRow(List<String> cells) {
    buffer
      ..write(cells.map(_csvCell).join(','))
      ..write('\n');
  }

  writeRow(const [
    'Date',
    'Type',
    'Category',
    'Account',
    'To account',
    'Amount (INR)',
    'Currency',
    'Note',
    'Merchant',
  ]);
  for (final row in rows) {
    writeRow([
      AppDate.dateKey(row.date),
      row.kind == TxKind.income ? 'Income' : 'Expense',
      '',
      accountName,
      '',
      (row.amountMinor / 100).toStringAsFixed(2),
      'INR',
      row.description,
      row.merchant ?? '',
    ]);
  }
  return buffer.toString();
}

String _csvCell(String value) {
  if (value.contains(RegExp(r'[",\r\n]'))) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
