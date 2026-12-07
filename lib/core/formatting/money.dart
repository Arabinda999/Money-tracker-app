/// Money handling for Arabinda Money.
///
/// Every amount in the app is stored as an **integer minor unit** (paise for
/// INR). Never store money as double. Formatting is done here so the Indian
/// lakh/crore digit grouping ("₹1,25,000") is consistent everywhere and fully
/// unit-testable without any locale data dependency.
library;

/// Pure money math + formatting helpers.
class Money {
  Money._();

  static const int paisePerRupee = 100;

  /// Indian digit grouping: 125000 -> "1,25,000", 1234 -> "1,234".
  static String group(int rupees) {
    final negative = rupees < 0;
    final digits = rupees.abs().toString();
    String out;
    if (digits.length <= 3) {
      out = digits;
    } else {
      final last3 = digits.substring(digits.length - 3);
      var rest = digits.substring(0, digits.length - 3);
      final groups = <String>[];
      while (rest.length > 2) {
        groups.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) groups.insert(0, rest);
      out = '${groups.join(',')},$last3';
    }
    return negative ? '-$out' : out;
  }

  /// "₹1,25,000" (or "1,25,000.50" with decimals / "1,25,000" without symbol).
  static String inr(
    int minor, {
    bool decimals = false,
    bool withSymbol = true,
    bool withSign = false,
  }) {
    final negative = minor < 0;
    final abs = minor.abs();
    final rupees = abs ~/ paisePerRupee;
    final paise = abs % paisePerRupee;
    var s = withSymbol ? '₹${group(rupees)}' : group(rupees);
    if (decimals) s = '$s.${paise.toString().padLeft(2, '0')}';    if (withSign) {
      s = negative ? '-$s' : '+$s';
    } else if (negative) {
      s = '-$s';
    }
    return s;
  }

  /// Compact chart format: >=1 crore -> "₹2.5Cr", >=1 lakh -> "₹1.25L".
  static String compact(int minor, {bool withSymbol = true}) {
    final sym = withSymbol ? '₹' : '';
    if (minor == 0) return '${sym}0';
    final abs = minor.abs();
    final sign = minor < 0 ? '-' : '';
    if (abs >= 1000000000) return '$sign$sym${_trim2(abs / 1000000000)}Cr';
    if (abs >= 10000000) return '$sign$sym${_trim2(abs / 10000000)}L';
    return inr(minor, withSymbol: withSymbol);
  }

  /// 1.25 -> "1.25", 2.50 -> "2.5", 3.00 -> "3".
  static String _trim2(double v) {
    var s = v.toStringAsFixed(2);
    if (s.endsWith('00')) s = s.substring(0, s.length - 3);
    if (s.endsWith('0')) s = s.substring(0, s.length - 1);
    return s;
  }

  /// Parse free text into minor units: "1,25,000.50" -> 12500050.
  /// Tolerates ₹, spaces, plus/minus signs and stray letters.
  static int parse(String raw) {
    var s = raw.replaceAll(RegExp(r'[,\s₹]'), '');
    if (s.startsWith('+')) s = s.substring(1);
    final negative = s.startsWith('-');
    if (negative) s = s.substring(1);
    s = s.replaceAll(RegExp(r'[^0-9.]'), '');
    if (s.isEmpty || s == '.') return 0;
    final parts = s.split('.');
    final rupees = int.tryParse(parts[0].isEmpty ? '0' : parts[0]) ?? 0;
    var paise = 0;
    if (parts.length > 1 && parts[1].isNotEmpty) {
      final frac =
          parts[1].length >= 2 ? parts[1].substring(0, 2) : parts[1].padRight(2, '0');
      paise = int.tryParse(frac) ?? 0;
    }
    final v = rupees * paisePerRupee + paise;
    return negative ? -v : v;
  }

  static int fromDouble(double rupees) => (rupees * paisePerRupee).round();
  static double toDouble(int minor) => minor / paisePerRupee;

  /// Convert paise to a human-readable rupee string (e.g. 125000 -> "1,25,000").
  static String paiseToRupeesString(int minor) => inr(minor, withSymbol: false);

  /// Parse a rupee string to paise (e.g. "1,25,000" -> 12500000).
  static int rupeesStringToPaise(String raw) => parse(raw);
}
