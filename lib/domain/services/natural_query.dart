import '../../core/formatting/app_date.dart';
import '../../core/formatting/money.dart';
import '../models/enums.dart';

/// A structured, natural-language transaction query.
///
/// The parser lifts three kinds of constraint out of free text and keeps the
/// rest as free-text tokens:
/// * **kind** — expense / income / transfer;
/// * **amount** — a comparison (`> 500`, `under 200`, `between 100 and 500`,
///   `₹300`), stored as an inclusive minor-unit range;
/// * **date** — a relative or absolute window (`this month`, `last week`,
///   `in 2026`, `march 2025`, `last 3 months`), stored as `[startKey, endKey)`.
///
/// Everything the parser does not understand is left in [text] and matched
/// against merchant, note, category and account the same way the plain search
/// does, so existing behaviour is preserved for ordinary words.
class NaturalQuery {
  final TxKind? kind;

  /// Human label for [kind], e.g. `Expense`.
  final String? kindLabel;

  /// Inclusive dateKey for the resolved window.
  final String? startKey;

  /// Exclusive dateKey for the resolved window.
  final String? endKey;

  /// Human label for the date window, e.g. `Last month`, `March 2026`.
  final String? rangeLabel;

  /// Inclusive lower bound in minor units.
  final int? minMinor;

  /// Inclusive upper bound in minor units.
  final int? maxMinor;

  /// Human label for the amount range, e.g. `> ₹500`, `₹100–₹500`.
  final String? amountLabel;

  /// Lower-cased free-text tokens matched against merchant/note/category.
  final List<String> text;

  const NaturalQuery({
    this.kind,
    this.kindLabel,
    this.startKey,
    this.endKey,
    this.rangeLabel,
    this.minMinor,
    this.maxMinor,
    this.amountLabel,
    this.text = const [],
  });

  bool get hasStructured =>
      kind != null || startKey != null || minMinor != null || maxMinor != null;

  bool get hasText => text.isNotEmpty;

  /// Non-null filter labels, in display order (kind, amount, range).
  List<String> get chips => [
        ?kindLabel,
        ?amountLabel,
        ?rangeLabel,
      ];
}

/// Parses natural-language transaction queries into a [NaturalQuery].
///
/// Pure Dart (no Flutter dependency) so it is trivially unit-testable.
class NaturalQueryParser {
  NaturalQueryParser._();

  static const _monthWords = [
    'january', 'february', 'march', 'april', 'may', 'june',
    'july', 'august', 'september', 'october', 'november', 'december',
  ];
  static const _monthShorts = [
    'jan', 'feb', 'mar', 'apr', 'may', 'jun',
    'jul', 'aug', 'sep', 'sept', 'oct', 'nov', 'dec',
  ];

  static final _between = RegExp(
    r'\b(?:between\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)\s+and\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)'
    r'|from\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)\s+to\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?))\b',
    caseSensitive: false,
  );

  static final _minWord = RegExp(
    r'\b(?:more\s+than|greater\s+than|over|above|at\s+least|minimum|min)\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)\b',
    caseSensitive: false,
  );

  static final _maxWord = RegExp(
    r'\b(?:less\s+than|under|below|at\s+most|maximum|max|up\s+to)\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)\b',
    caseSensitive: false,
  );

  static final _minSymbol = RegExp(
    r'(?:>=|>)\s*(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static final _maxSymbol = RegExp(
    r'(?:<=|<)\s*(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)',
    caseSensitive: false,
  );

  static final _exact = RegExp(
    r'(?:₹|rs\.?)\s*(\d[\d,]*(?:\.\d{1,2})?)\b'
    r'|\b(\d[\d,]*(?:\.\d{1,2})?)\s*(?:rupees?|rs\.?|₹)\b',
    caseSensitive: false,
  );

  static final _monthYear = RegExp(
    r"\b(?:in\s+)?"
    r"(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sep|sept|oct|nov|dec)"
    r"\s+(\d{4}|'\d{2})\b",
    caseSensitive: false,
  );

  static final _year = RegExp(
    r'\b(?:in\s+)?(19[7-9]\d|20[0-9]\d|2100)\b',
    caseSensitive: false,
  );

  static final _monthOnly = RegExp(
    r'\b(?:in\s+)?'
    r'(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sep|sept|oct|nov|dec)\b',
    caseSensitive: false,
  );

  static final _lastMonths = RegExp(
    r'\b(?:last|past|previous)\s+(\d{1,2})\s+months?\b',
    caseSensitive: false,
  );
  static final _lastWeeks = RegExp(
    r'\b(?:last|past|previous)\s+(\d{1,2})\s+weeks?\b',
    caseSensitive: false,
  );
  static final _lastDays = RegExp(
    r'\b(?:last|past|previous)\s+(\d{1,2})\s+days?\b',
    caseSensitive: false,
  );

  /// Parses [input] into a [NaturalQuery]. [now] anchors all relative dates.
  static NaturalQuery parse(String input, {required DateTime now}) {
    var text = input.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
    TxKind? kind;
    String? kindLabel;
    String? startKey, endKey, rangeLabel;
    int? minMinor, maxMinor;
    String? amountLabel;

    void setRange(String start, String end, String label) {
      startKey = start;
      endKey = end;
      rangeLabel = label;
    }

    // ---------- amount ----------
    var (t, m) = _takeFirst(_between, text);
    if (m != null) {
      final a = m.group(1) ?? m.group(3);
      final b = m.group(2) ?? m.group(4);
      if (a != null && b != null) {
        final lo = Money.fromDouble(double.parse(a.replaceAll(',', '')));
        final hi = Money.fromDouble(double.parse(b.replaceAll(',', '')));
        minMinor = lo;
        maxMinor = hi;
        amountLabel = '${Money.inr(lo)}–${Money.inr(hi)}';
        text = t;
      }
    }

    if (minMinor == null) {
      (t, m) = _takeFirst(_minWord, text);
      if (m != null) {
        final minor =
            Money.fromDouble(double.parse(m.group(1)!.replaceAll(',', '')));
        minMinor = minor;
        amountLabel = '> ${Money.inr(minor)}';
        text = t;
      }
    }

    if (maxMinor == null) {
      (t, m) = _takeFirst(_maxWord, text);
      if (m != null) {
        final minor =
            Money.fromDouble(double.parse(m.group(1)!.replaceAll(',', '')));
        maxMinor = minor;
        amountLabel = '< ${Money.inr(minor)}';
        text = t;
      }
    }

    if (minMinor == null) {
      (t, m) = _takeFirst(_minSymbol, text);
      if (m != null) {
        final minor =
            Money.fromDouble(double.parse(m.group(1)!.replaceAll(',', '')));
        minMinor = minor;
        amountLabel = '> ${Money.inr(minor)}';
        text = t;
      }
    }

    if (maxMinor == null) {
      (t, m) = _takeFirst(_maxSymbol, text);
      if (m != null) {
        final minor =
            Money.fromDouble(double.parse(m.group(1)!.replaceAll(',', '')));
        maxMinor = minor;
        amountLabel = '< ${Money.inr(minor)}';
        text = t;
      }
    }

    if (minMinor == null && maxMinor == null) {
      (t, m) = _takeFirst(_exact, text);
      if (m != null) {
        final v = m.group(1) ?? m.group(2);
        if (v != null) {
          final minor = Money.fromDouble(double.parse(v.replaceAll(',', '')));
          minMinor = minor;
          maxMinor = minor;
          amountLabel = Money.inr(minor);
          text = t;
        }
      }
    }

    // ---------- date ----------
    final today = AppDate.civil(now);
    final thisMonthStart = DateTime(today.year, today.month, 1);
    final nextMonthStart = AppDate.addMonths(thisMonthStart, 1);

    (t, m) = _takeFirst(RegExp(r'\bthis\s+month\b'), text);
    if (m != null) {
      setRange(AppDate.dateKey(thisMonthStart), AppDate.dateKey(nextMonthStart),
          'This month');
      text = t;
    } else {
      (t, m) = _takeFirst(RegExp(r'\blast\s+month\b'), text);
      if (m != null) {
        final prev = AppDate.addMonths(thisMonthStart, -1);
        setRange(AppDate.dateKey(prev), AppDate.dateKey(thisMonthStart),
            'Last month');
        text = t;
      }
    }

    if (startKey == null) {
      final wk = MonthWindow.week(now);
      (t, m) = _takeFirst(RegExp(r'\bthis\s+week\b'), text);
      if (m != null) {
        setRange(wk.startKey, wk.endKey, 'This week');
        text = t;
      } else {
        (t, m) = _takeFirst(RegExp(r'\blast\s+week\b'), text);
        if (m != null) {
          final prev = MonthWindow.week(AppDate.addMonths(now, 0).subtract(
              const Duration(days: 7)));
          setRange(prev.startKey, prev.endKey, 'Last week');
          text = t;
        }
      }
    }

    if (startKey == null) {
      (t, m) = _takeFirst(RegExp(r'\bthis\s+year\b'), text);
      if (m != null) {
        setRange('${now.year}-01-01', '${now.year + 1}-01-01', 'This year');
        text = t;
      } else {
        (t, m) = _takeFirst(RegExp(r'\blast\s+year\b'), text);
        if (m != null) {
          setRange('${now.year - 1}-01-01', '${now.year}-01-01', 'Last year');
          text = t;
        }
      }
    }

    if (startKey == null) {
      (t, m) = _takeFirst(RegExp(r'\b(?:year\s+to\s+date|ytd)\b'), text);
      if (m != null) {
        setRange('${now.year}-01-01', AppDate.dateKey(today.add(const Duration(days: 1))),
            'Year to date');
        text = t;
      } else {
        (t, m) = _takeFirst(RegExp(r'\btoday\b'), text);
        if (m != null) {
          final win = MonthWindow.today(now);
          setRange(win.startKey, win.endKey, 'Today');
          text = t;
        } else {
          (t, m) = _takeFirst(RegExp(r'\byesterday\b'), text);
          if (m != null) {
            final y = today.subtract(const Duration(days: 1));
            setRange(AppDate.dateKey(y), AppDate.dateKey(today), 'Yesterday');
            text = t;
          }
        }
      }
    }

    if (startKey == null) {
      (t, m) = _takeFirst(_lastMonths, text);
      if (m != null) {
        final n = int.parse(m.group(1)!);
        final start = AppDate.addMonths(thisMonthStart, -(n - 1));
        setRange(AppDate.dateKey(start), AppDate.dateKey(nextMonthStart),
            'Last $n month${n == 1 ? '' : 's'}');
        text = t;
      } else {
        (t, m) = _takeFirst(_lastWeeks, text);
        if (m != null) {
          final n = int.parse(m.group(1)!);
          final start = today.subtract(Duration(days: 7 * n - 1));
          setRange(AppDate.dateKey(start),
              AppDate.dateKey(today.add(const Duration(days: 1))),
              'Last $n week${n == 1 ? '' : 's'}');
          text = t;
        } else {
          (t, m) = _takeFirst(_lastDays, text);
          if (m != null) {
            final n = int.parse(m.group(1)!);
            final start = today.subtract(Duration(days: n - 1));
            setRange(AppDate.dateKey(start),
                AppDate.dateKey(today.add(const Duration(days: 1))),
                'Last $n day${n == 1 ? '' : 's'}');
            text = t;
          }
        }
      }
    }

    // Month + year, e.g. "march 2025", "mar '25", "in march 2025".
    if (startKey == null) {
      (t, m) = _takeFirst(_monthYear, text);
      if (m != null) {
        final month = _monthOf(m.group(1)!);
        final year = _resolveYear(m.group(2)!);
        final start = DateTime(year, month, 1);
        setRange(AppDate.dateKey(start),
            AppDate.dateKey(AppDate.addMonths(start, 1)),
            AppDate.fmtMonthYear(start));
        text = t;
      }
    }

    // Bare year, e.g. "in 2026" or "2026".
    if (startKey == null) {
      (t, m) = _takeFirst(_year, text);
      if (m != null) {
        final year = int.parse(m.group(1)!);
        setRange('$year-01-01', '${year + 1}-01-01', '$year');
        text = t;
      }
    }

    // Bare month name, e.g. "in march" or "march".
    if (startKey == null) {
      (t, m) = _takeFirst(_monthOnly, text);
      if (m != null) {
        final month = _monthOf(m.group(1)!);
        final start = DateTime(now.year, month, 1);
        setRange(AppDate.dateKey(start),
            AppDate.dateKey(AppDate.addMonths(start, 1)),
            AppDate.monthsLong[month - 1]);
        text = t;
      }
    }

    // ---------- kind ----------
    (t, m) = _takeFirst(
      RegExp(r'\b(expense|expenses|spent|spending|outflow)\b'),
      text,
    );
    if (m != null) {
      kind = TxKind.expense;
      kindLabel = 'Expense';
      text = t;
    } else {
      (t, m) = _takeFirst(
        RegExp(r'\b(income|received|earned|inflow)\b'),
        text,
      );
      if (m != null) {
        kind = TxKind.income;
        kindLabel = 'Income';
        text = t;
      } else {
        (t, m) = _takeFirst(RegExp(r'\b(transfer|transfers)\b'), text);
        if (m != null) {
          kind = TxKind.transfer;
          kindLabel = 'Transfer';
          text = t;
        }
      }
    }

    final tokens =
        text.split(' ').where((w) => w.isNotEmpty).toList(growable: false);

    return NaturalQuery(
      kind: kind,
      kindLabel: kindLabel,
      startKey: startKey,
      endKey: endKey,
      rangeLabel: rangeLabel,
      minMinor: minMinor,
      maxMinor: maxMinor,
      amountLabel: amountLabel,
      text: tokens,
    );
  }

  static int _monthOf(String word) {
    final l = word.toLowerCase();
    final i = _monthWords.indexOf(l);
    if (i >= 0) return i + 1;
    final j = _monthShorts.indexOf(l);
    return j >= 0 ? (j == 12 ? 12 : j + 1) : 1;
  }

  static int _resolveYear(String raw) {
    if (raw.startsWith("'")) raw = raw.substring(1);
    final n = int.parse(raw);
    if (raw.length <= 2) return n >= 50 ? 1900 + n : 2000 + n;
    return n;
  }

  /// Removes the first match of [re] from [text], returning the match (if any)
  /// and the remaining text with the match replaced by a space.
  static (String, RegExpMatch?) _takeFirst(RegExp re, String text) {
    final m = re.firstMatch(text);
    if (m == null) return (text, null);
    final before = text.substring(0, m.start);
    final after = text.substring(m.end);
    return ('$before $after', m);
  }
}
