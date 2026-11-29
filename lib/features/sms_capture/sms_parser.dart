import '../../core/formatting/money.dart';
import '../../domain/models/enums.dart';
import 'sms_reader.dart';
import 'sms_sender.dart';
import 'sms_sender_allow_list.dart';

/// A parsed, user-reviewable transaction draft from one bank/UPI SMS.
class SmsCandidate {
  final String messageId;
  final String sender;
  final String rawBody;
  final int amountMinor;
  final TxKind kind;

  /// Merchant, VPA or narration — null when the message does not name one.
  final String? merchant;
  final DateTime receivedAt;

  /// Whether the sender matched a known bank / payment operator. Advisory only:
  /// unverified candidates are still parsed and reviewable, just flagged.
  final bool senderVerified;

  const SmsCandidate({
    required this.messageId,
    required this.sender,
    required this.rawBody,
    required this.amountMinor,
    required this.kind,
    required this.merchant,
    required this.receivedAt,
    this.senderVerified = true,
  });

  bool get isExpense => kind == TxKind.expense;

  /// Human title for the review card.
  String get title {
    final m = merchant?.trim();
    if (m != null && m.isNotEmpty) return m;
    return isExpense ? 'SMS payment' : 'SMS credit';
  }

  /// Note pre-filled into Quick Entry.
  String? get note {
    final m = merchant?.trim();
    return m == null || m.isEmpty ? null : m;
  }

  /// Compact JSON form for the on-device pending-drafts store.
  Map<String, Object?> toJson() => {
        'id': messageId,
        'sender': sender,
        'body': rawBody,
        'amount': amountMinor,
        'kind': kind.name,
        'merchant': merchant,
        'at': receivedAt.millisecondsSinceEpoch,
        'verified': senderVerified,
      };

  /// Tolerant inverse of [toJson]; returns null for malformed rows so one bad
  /// entry can never wipe the whole pending queue.
  static SmsCandidate? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id']?.toString();
    final body = raw['body']?.toString();
    final amount = (raw['amount'] as num?)?.toInt();
    final at = (raw['at'] as num?)?.toInt();
    if (id == null || id.isEmpty || body == null || amount == null || at == null) {
      return null;
    }
    final kindName = raw['kind']?.toString();
    TxKind? kind;
    for (final k in TxKind.values) {
      if (k.name == kindName) {
        kind = k;
        break;
      }
    }
    if (kind == null) return null;
    final merchant = raw['merchant']?.toString();
    // Older cached drafts predate sender verification; default them to
    // verified so existing queues are never re-flagged by an upgrade.
    final verified = raw['verified'];
    return SmsCandidate(
      messageId: id,
      sender: raw['sender']?.toString() ?? '',
      rawBody: body,
      amountMinor: amount,
      kind: kind,
      merchant: merchant == null || merchant.isEmpty ? null : merchant,
      receivedAt: DateTime.fromMillisecondsSinceEpoch(at),
      senderVerified: verified is bool ? verified : true,
    );
  }
}

/// Bank/UPI SMS → transaction candidate.
///
/// This is intentionally conservative: a message must contain a currency
/// amount **and** an unambiguous debit/credit verb. OTPs, failed payments and
/// promotional blasts are rejected. The result is always shown to the user for
/// confirmation before anything is written to the database.
///
/// Supported shapes include:
/// - `Rs.500.00 debited from A/c XX1234 ... to VPA swiggy@ybl`
/// - `INR 2,499.00 debited ... Info: FLIPKART`
/// - `Rs.5,000.00 credited to A/c ... Info: SALARY`
/// - `Sent Rs.200 to abc@okaxis ...`
/// - `INR 1,234.50 spent ... at SWIGGY`
class SmsTransactionParser {
  const SmsTransactionParser();

  static final _otp = RegExp(
    r'\b(?:otp|one[\s-]?time\s+password|verification\s+code)\b',
    caseSensitive: false,
  );

  static final _failed = RegExp(
    r'\b(?:failed|declined|unsuccessful|not\s+processed|reversed|cancelled|canceled)\b',
    caseSensitive: false,
  );

  /// Marketing language that never appears in a real transaction confirmation.
  /// Some promos carry an amount *and* a verb ("Rs.500 debited… apply now"), so
  /// the verb/amount test alone is not enough — this keeps them out.
  static final _promo = RegExp(
    r"\b(?:apply\s+now|click\s+here|click\s+the\s+link|to\s+unsubscribe|unsubscribe|"
    r"opt[\s-]?out|to\s+stop\s+receiving|terms\s+and\s+conditions|t&c|"
    r"limited\s+period|hurry|last\s+chance|cashback\s+offer|pre[\s-]?approved|"
    r"apply\s+for|download\s+the\s+app|install\s+the\s+app|offer\s+valid|"
    r"free\s+for\s+life|availing|don.t\s+miss)\b",
    caseSensitive: false,
  );

  /// Senders that are explicitly promotional routes rather than banks.
  static final _promoSender = RegExp(
    r'(?:OFFER|PROMO|ADVERT|ADVT)',
    caseSensitive: false,
  );

  static final _expense = RegExp(
    r'\b(?:debited|debit|deducted|charged|paid|payment\s+of|sent|spent|'
    r'purchas(?:e|ed)|withdrawn|withdrew|withdrawal|transferred|txn\s+of|'
    r'transaction\s+of)\b',
    caseSensitive: false,
  );

  static final _income = RegExp(
    r'\b(?:credited|credit\s+of|received|deposited|deposit|refund(?:ed)?|reversal)\b',
    caseSensitive: false,
  );

  static final _amount = RegExp(
    r'(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
    caseSensitive: false,
  );

  /// Balance/limit clause markers. An amount preceded by one of these is
  /// almost always "Avl Bal" rather than the transaction value.
  static final _balancePrefix = RegExp(
    r'\b(?:avl|available|bal|balance|limit|due|outstanding)\b',
    caseSensitive: false,
  );

  static final _toAt = RegExp(
    r'\b(?:to|at)\s+(?:vpa\s*[:\-]?\s*)?(.{1,60}?)(?=\s+(?:on|for|via|using|through|ref|upi|txn|transaction|info|avl|available|balance|dated|was|is|has|successful|successfully|completed)\b|\s*[.;,(]|$)',
    caseSensitive: false,
  );

  static final _info = RegExp(
    r'\b(?:info|name|merchant|narration)\s*[:\-]\s*([^.;\n]{2,60})',
    caseSensitive: false,
  );

  static final _genericMerchant = RegExp(
    r'^(?:upi|imps|neft|rtgs|pos|atm|mb|ib|net\s*banking|mobile\s*banking|credit\s*card|debit\s*card|payment|transfer|txn|transaction|ref|na|not\s*available)$',
    caseSensitive: false,
  );

  SmsCandidate? parse(SmsMessage message) {
    return parseWithAllowList(message, null);
  }

  /// Parses with optional user allow/block list override.
  ///
  /// When [allowList] is provided, it can:
  /// - Force a sender to be treated as verified (user allowed it)
  /// - Reject the message entirely (user blocked it)
  /// If [allowList] is null, falls back to classifier-only behaviour.
  SmsCandidate? parseWithAllowList(
    SmsMessage message,
    SmsSenderAllowListStore? allowList,
  ) {
    final body = message.body.trim();
    if (body.isEmpty) return null;
    final lower = body.toLowerCase();
    final sender = SmsSenderClassifier.classify(message.sender);

    // Never turn a security code into money.
    if (_otp.hasMatch(lower)) return null;
    // Failed/declined/reversed messages describe no movement of money.
    if (_failed.hasMatch(lower)) return null;
    // Reject marketing blasts — even when they borrow a transactional verb.
    if (_promo.hasMatch(lower)) return null;
    if (_promoSender.hasMatch(sender.normalized)) return null;

    // User block overrides everything — silently drop.
    if (allowList != null) {
      final userAction = allowList.actionFor(sender.normalized);
      if (userAction == SmsSenderAction.block) return null;
    }

    TxKind kind;
    if (_expense.hasMatch(lower)) {
      kind = TxKind.expense;
    } else if (_income.hasMatch(lower)) {
      kind = TxKind.income;
    } else {
      return null;
    }

    final amountMinor = _amountMinor(body);
    if (amountMinor <= 0) return null;

    // User allow overrides classifier; otherwise use classifier result.
    bool verified = sender.isVerified;
    if (allowList != null) {
      final userAction = allowList.actionFor(sender.normalized);
      if (userAction == SmsSenderAction.allow) verified = true;
    }

    return SmsCandidate(
      messageId: message.id,
      sender: message.sender,
      rawBody: body,
      amountMinor: amountMinor,
      kind: kind,
      merchant: _merchant(body),
      receivedAt: message.receivedAt,
      senderVerified: verified,
    );
  }

  /// The transaction amount, skipping "Avl Bal Rs…" and similar clauses.
  int _amountMinor(String body) {
    for (final match in _amount.allMatches(body)) {
      final start = match.start;
      final prefix = body.substring(start > 32 ? start - 32 : 0, start);
      if (_balancePrefix.hasMatch(prefix)) continue;
      final value = Money.parse(match.group(1)!);
      if (value > 0) return value;
    }
    return 0;
  }

  String? _merchant(String body) {
    for (final match in _toAt.allMatches(body)) {
      final candidate = _clean(match.group(1)!);
      if (_usableMerchant(candidate)) return candidate;
    }
    for (final match in _info.allMatches(body)) {
      final candidate = _clean(match.group(1)!);
      if (_usableMerchant(candidate)) return candidate;
    }
    return null;
  }

  static String _clean(String raw) {
    var s = raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
    s = s
        .split(RegExp(
          r'\s+(?:on|for|via|using|through|dated|was|is|has|have|successful|successfully|completed)\b',
          caseSensitive: false,
        ))
        .first;
    s = s
        .split(RegExp(
          r'\s+(?:ref|upi|txn|transaction)\b',
          caseSensitive: false,
        ))
        .first;
    s = s.replaceAll(RegExp(r'[.;,()\[\]]+$'), '').trim();
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static bool _usableMerchant(String c) {
    if (c.length < 2 || c.length > 48) return false;
    if (RegExp(r'^(?:a\/c|account|your|the|vpa|upi|bank|ac)\b',
            caseSensitive: false)
        .hasMatch(c)) {
      return false;
    }
    if (RegExp(r'^\d[\d\s\-]*$').hasMatch(c)) return false;
    // Account suffixes such as "XX1234".
    if (RegExp(r'^[a-z]{0,2}\d{3,}$', caseSensitive: false).hasMatch(c)) {
      return false;
    }
    if (_genericMerchant.hasMatch(c)) return false;
    return true;
  }
}
