/// Advisory classification of an SMS sender id (for example `AD-HDFCBK`,
/// `VK-SBIINB`, `+91-…`).
///
/// The parser never rejects a message *purely* because the sender is unfamiliar
/// — small banks and wallets use ids we have not listed. A recognised sender
/// only raises confidence; the review card flags the rest so the user can
/// double-check before adding.
class SmsSender {
  /// The raw sender id exactly as the inbox reports it.
  final String raw;

  /// Uppercased, alphanumeric key with the `+91` country code removed.
  final String normalized;

  /// Friendly bank / operator name, or null when the sender is not recognised.
  final String? bank;

  const SmsSender({
    required this.raw,
    required this.normalized,
    this.bank,
  });

  /// True when [normalized] matched a known bank / payment operator.
  bool get isVerified => bank != null;
}

/// Heuristic, dependency-free sender classifier.
///
/// It is deliberately forgiving: any known token appearing inside the sender
/// id counts as a match, so route prefixes (`AD-`, `VK-`, `AX-`, …) and small
/// variations in spelling do not defeat recognition.
class SmsSenderClassifier {
  const SmsSenderClassifier();

  static SmsSender classify(String raw) {
    final normalized = normalize(raw);
    var bank = _matchBank(normalized);
    // Only strip a delivery-route prefix if the full id did not already match,
    // so ids that legitimately begin with such letters (e.g. `AXISBK`) are
    // never mistaken for a prefixed unknown sender.
    if (bank == null) {
      final stripped = normalized.replaceFirst(_routePrefix, '');
      if (stripped != normalized) bank = _matchBank(stripped);
    }
    return SmsSender(raw: raw, normalized: normalized, bank: bank);
  }

  /// Upper-cases, drops separators and a leading `+91` country code, leaving a
  /// compact alphanumeric key. Numeric senders are left untouched.
  static String normalize(String raw) {
    var s = raw.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    if (RegExp(r'^91[A-Z]{2,}').hasMatch(s)) s = s.substring(2);
    return s;
  }

  static String? _matchBank(String normalized) {
    if (normalized.isEmpty) return null;
    for (final entry in _known) {
      if (normalized.contains(entry.$1)) return entry.$2;
    }
    return null;
  }

  /// DLT / operator route prefixes (e.g. `AD-`, `VK-`, `AX-`). They describe
  /// the delivery route, not the bank.
  static final _routePrefix = RegExp(
    r'^(?:AD|VM|VK|AX|JD|TM|BZ|CP|AW|BT|DM|GX|IM|MM|MS|OC|RP|SD|SM|TK|UN|VD|WE|WT|XX)(?=[A-Z]{2,})',
  );

  /// `(token, displayName)` pairs matched as substrings. More specific codes are
  /// listed before shorter prefixes of the same bank.
  static const List<(String, String)> _known = [
    ('HDFC', 'HDFC Bank'),
    ('ICICI', 'ICICI Bank'),
    ('SBIINB', 'SBI'),
    ('SBICRD', 'SBI Card'),
    ('SBISMS', 'SBI'),
    ('SBIPSG', 'SBI'),
    ('SBITUP', 'SBI'),
    ('SBI', 'SBI'),
    ('AXIS', 'Axis Bank'),
    ('KOTAK', 'Kotak Mahindra Bank'),
    ('PUNB', 'Punjab National Bank'),
    ('PNB', 'Punjab National Bank'),
    ('BOBTXN', 'Bank of Baroda'),
    ('BOB', 'Bank of Baroda'),
    ('CANBNK', 'Canara Bank'),
    ('CNRB', 'Canara Bank'),
    ('CANARA', 'Canara Bank'),
    ('UNIONB', 'Union Bank of India'),
    ('IDBIBK', 'IDBI Bank'),
    ('YESBNK', 'Yes Bank'),
    ('INDUSB', 'IndusInd Bank'),
    ('FEDBNK', 'Federal Bank'),
    ('FEDERAL', 'Federal Bank'),
    ('IDFC', 'IDFC First Bank'),
    ('RBLBNK', 'RBL Bank'),
    ('CITIBK', 'Citibank'),
    ('HSBC', 'HSBC'),
    ('DBSBNK', 'DBS Bank'),
    ('BANDHN', 'Bandhan Bank'),
    ('AUBANK', 'AU Small Finance Bank'),
    ('PAYTMB', 'Paytm'),
    ('PAYTM', 'Paytm'),
    ('PHONEPE', 'PhonePe'),
    ('GPAY', 'Google Pay'),
    ('GOOGLEPAY', 'Google Pay'),
    ('AMAZONPAY', 'Amazon Pay'),
    ('AMZNPAY', 'Amazon Pay'),
    ('BHIM', 'BHIM'),
    ('MOBIKWIK', 'MobiKwik'),
    ('FREECHARGE', 'Freecharge'),
    ('JUPITER', 'Jupiter'),
    ('FAMPAY', 'FamPay'),
  ];
}
