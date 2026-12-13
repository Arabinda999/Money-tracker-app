import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// A bank-specific layout preset for parsing statement text.
class BankLayoutPreset {
  /// Display name (e.g., "HDFC Bank", "ICICI Bank", "Custom").
  final String name;

  /// Unique key for storage (lowercase, no spaces).
  final String key;

  /// Date regex patterns to try (in order).
  /// Each pattern must have capture groups for day, month, year.
  final List<String> datePatterns;

  /// Whether the statement prints credit/debit in separate columns.
  /// If true, the parser looks for explicit CR/DR markers.
  final bool hasExplicitCreditDebit;

  /// Keywords that indicate a credit (income) transaction.
  final List<String> creditKeywords;

  /// Keywords that indicate a debit (expense) transaction.
  final List<String> debitKeywords;

  /// Keywords to skip (balance headers, etc.).
  final List<String> skipKeywords;

  /// Whether the narration comes after the amount columns.
  final bool narrationAfterAmount;

  /// Regex to extract merchant from description.
  final String? merchantPattern;

  /// Whether this is a built-in preset (cannot be deleted).
  final bool builtIn;

  const BankLayoutPreset({
    required this.name,
    required this.key,
    required this.datePatterns,
    this.hasExplicitCreditDebit = false,
    this.creditKeywords = const [],
    this.debitKeywords = const [],
    this.skipKeywords = const [],
    this.narrationAfterAmount = false,
    this.merchantPattern,
    this.builtIn = false,
  });

  Map<String, Object?> toJson() => {
    'name': name,
    'key': key,
    'datePatterns': datePatterns,
    'hasExplicitCreditDebit': hasExplicitCreditDebit,
    'creditKeywords': creditKeywords,
    'debitKeywords': debitKeywords,
    'skipKeywords': skipKeywords,
    'narrationAfterAmount': narrationAfterAmount,
    'merchantPattern': merchantPattern,
    'builtIn': builtIn,
  };

  static BankLayoutPreset fromJson(
    Map<String, dynamic> json,
  ) => BankLayoutPreset(
    name: json['name'] as String,
    key: json['key'] as String,
    datePatterns: List<String>.from(json['datePatterns'] as List),
    hasExplicitCreditDebit: json['hasExplicitCreditDebit'] as bool? ?? false,
    creditKeywords: List<String>.from(json['creditKeywords'] as List? ?? []),
    debitKeywords: List<String>.from(json['debitKeywords'] as List? ?? []),
    skipKeywords: List<String>.from(json['skipKeywords'] as List? ?? []),
    narrationAfterAmount: json['narrationAfterAmount'] as bool? ?? false,
    merchantPattern: json['merchantPattern'] as String?,
    builtIn: json['builtIn'] as bool? ?? false,
  );
}

/// Device-local store for bank layout presets.
class BankLayoutPresetStore {
  static const _key = 'bank_layout_presets_v1';

  final SharedPreferences sp;

  BankLayoutPresetStore(this.sp);

  /// Built-in presets for major Indian banks.
  static List<BankLayoutPreset> get builtInPresets => [
    BankLayoutPreset(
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
      builtIn: true,
    ),
    BankLayoutPreset(
      name: 'HDFC Bank',
      key: 'hdfc',
      datePatterns: [
        r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
        r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      ],
      creditKeywords: [
        'cr',
        'credit',
        'salary',
        'interest',
        'refund',
        'cashback',
        'neft cr',
        'imps cr',
        'rtgs cr',
        'upi cr',
        'deposit',
      ],
      debitKeywords: [
        'dr',
        'debit',
        'atm',
        'pos',
        'emi',
        'charge',
        'fee',
        'neft dr',
        'imps dr',
        'rtgs dr',
        'upi dr',
        'withdrawal',
        'payment',
        'purchase',
        'sent',
      ],
      skipKeywords: [
        'opening balance',
        'closing balance',
        'brought forward',
        'carried forward',
        'statement period',
        'page',
      ],
      narrationAfterAmount: true,
      merchantPattern: r'(?i)(?:upi|neft|imps|rtgs|pos|atm)[\s\-/]+([^/\-@]+)',
      builtIn: true,
    ),
    BankLayoutPreset(
      name: 'ICICI Bank',
      key: 'icici',
      datePatterns: [
        r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
        r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      ],
      creditKeywords: [
        'cr',
        'credit',
        'salary',
        'interest',
        'refund',
        'cashback',
        'neft cr',
        'imps cr',
        'rtgs cr',
        'upi cr',
      ],
      debitKeywords: [
        'dr',
        'debit',
        'atm',
        'pos',
        'emi',
        'charge',
        'fee',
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
      ],
      narrationAfterAmount: false,
      builtIn: true,
    ),
    BankLayoutPreset(
      name: 'SBI (State Bank of India)',
      key: 'sbi',
      datePatterns: [
        r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
        r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      ],
      creditKeywords: [
        'cr',
        'credit',
        'salary',
        'pension',
        'interest',
        'refund',
        'neft cr',
        'imps cr',
        'rtgs cr',
        'upi cr',
        'deposit',
      ],
      debitKeywords: [
        'dr',
        'debit',
        'atm',
        'pos',
        'emi',
        'charge',
        'fee',
        'fine',
        'neft dr',
        'imps dr',
        'rtgs dr',
        'upi dr',
        'withdrawal',
      ],
      skipKeywords: [
        'opening balance',
        'closing balance',
        'brought forward',
        'carried forward',
        'statement period',
        'page',
        'mod bal',
      ],
      narrationAfterAmount: true,
      builtIn: true,
    ),
    BankLayoutPreset(
      name: 'Axis Bank',
      key: 'axis',
      datePatterns: [
        r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
        r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      ],
      creditKeywords: [
        'cr',
        'credit',
        'salary',
        'interest',
        'refund',
        'cashback',
        'neft cr',
        'imps cr',
        'rtgs cr',
        'upi cr',
      ],
      debitKeywords: [
        'dr',
        'debit',
        'atm',
        'pos',
        'emi',
        'charge',
        'fee',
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
      ],
      narrationAfterAmount: true,
      builtIn: true,
    ),
    BankLayoutPreset(
      name: 'Kotak Mahindra Bank',
      key: 'kotak',
      datePatterns: [
        r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
        r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      ],
      creditKeywords: [
        'cr',
        'credit',
        'salary',
        'interest',
        'refund',
        'cashback',
        'neft cr',
        'imps cr',
        'rtgs cr',
        'upi cr',
      ],
      debitKeywords: [
        'dr',
        'debit',
        'atm',
        'pos',
        'emi',
        'charge',
        'fee',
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
      ],
      narrationAfterAmount: true,
      builtIn: true,
    ),
    BankLayoutPreset(
      name: 'RBL Bank',
      key: 'rbl',
      datePatterns: [
        r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
        r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      ],
      creditKeywords: [
        'cr',
        'credit',
        'salary',
        'interest',
        'refund',
        'cashback',
        'neft cr',
        'imps cr',
        'rtgs cr',
        'upi cr',
      ],
      debitKeywords: [
        'dr',
        'debit',
        'atm',
        'pos',
        'emi',
        'charge',
        'fee',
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
      ],
      narrationAfterAmount: true,
      builtIn: true,
    ),
    BankLayoutPreset(
      name: 'Federal Bank',
      key: 'federal',
      datePatterns: [
        r'^(\d{1,2})[\/\-.](\d{1,2})[\/\-.](\d{2,4})',
        r'^(\d{1,2})[\s\-]+([A-Za-z]{3,9})[\s\-,]+(\d{2,4})',
      ],
      creditKeywords: [
        'cr',
        'credit',
        'salary',
        'interest',
        'refund',
        'cashback',
        'neft cr',
        'imps cr',
        'rtgs cr',
        'upi cr',
      ],
      debitKeywords: [
        'dr',
        'debit',
        'atm',
        'pos',
        'emi',
        'charge',
        'fee',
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
      ],
      narrationAfterAmount: true,
      builtIn: true,
    ),
  ];

  /// All presets (built-in + custom), with custom presets first.
  List<BankLayoutPreset> read() {
    final raw = sp.getString(_key);
    final custom = <BankLayoutPreset>[];
    if (raw != null && raw.isNotEmpty) {
      Object? decoded;
      try {
        decoded = jsonDecode(raw);
      } on FormatException {
        // Ignore corrupt data
      }
      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final preset = BankLayoutPreset.fromJson(item);
            if (!preset.builtIn) custom.add(preset);
          }
        }
      }
    }
    // Custom first, then built-in
    return [...custom, ...builtInPresets];
  }

  /// Get a preset by key.
  BankLayoutPreset? getByKey(String key) {
    for (final preset in read()) {
      if (preset.key == key) return preset;
    }
    return null;
  }

  /// Add or update a custom preset.
  Future<void> save(BankLayoutPreset preset) async {
    if (preset.builtIn) return; // Don't save built-in presets
    final list = [...read()];
    list.removeWhere((p) => p.key == preset.key && !p.builtIn);
    list.insert(0, preset);
    await sp.setString(_key, jsonEncode([for (final p in list) p.toJson()]));
  }

  /// Delete a custom preset.
  Future<void> delete(String key) async {
    final list = [...read()];
    list.removeWhere((p) => p.key == key && !p.builtIn);
    if (list.where((p) => !p.builtIn).isEmpty) {
      await sp.remove(_key);
    } else {
      await sp.setString(_key, jsonEncode([for (final p in list) p.toJson()]));
    }
  }

  /// Clear all custom presets.
  Future<void> clear() => sp.remove(_key);
}
