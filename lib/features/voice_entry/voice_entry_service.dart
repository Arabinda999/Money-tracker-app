import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../domain/models/enums.dart';

/// Result of a voice entry session.
class VoiceEntryResult {
  /// The recognized text from speech.
  final String recognizedText;

  /// Whether the result is final or partial.
  final bool isFinal;

  /// Parsed transaction fields (if parsing succeeded).
  final VoiceParsedTransaction? parsed;

  const VoiceEntryResult({
    required this.recognizedText,
    required this.isFinal,
    this.parsed,
  });
}

/// Parsed transaction data from voice input.
class VoiceParsedTransaction {
  /// Transaction kind (expense/income/transfer).
  final TxKind kind;

  /// Amount in minor units (paise).
  final int amountMinor;

  /// Category name (optional).
  final String? category;

  /// Account name (optional).
  final String? account;

  /// Note text.
  final String? note;

  const VoiceParsedTransaction({
    required this.kind,
    required this.amountMinor,
    this.category,
    this.account,
    this.note,
  });
}

/// Voice entry service using platform speech recognition.
///
/// Uses the device's speech recogniser. When an offline language pack is
/// installed (Android) or on-device recognition is available (iOS), the
/// recognition runs fully offline; otherwise the platform may use the cloud.
/// The parsed transaction is still produced locally in all cases.
class VoiceEntryService {
  final stt.SpeechToText _speech = stt.SpeechToText();

  bool _initialized = false;
  bool _listening = false;
  String _localeId = 'en_IN'; // Indian English
  VoidCallback? _onComplete;
  Function(Object)? _onError;

  /// Initialize the speech recognition engine.
  ///
  /// Returns true if speech recognition is available on this device.
  Future<bool> initialize({
    stt.SpeechStatusListener? onStatus,
    stt.SpeechErrorListener? onError,
  }) async {
    if (_initialized) return true;

    _initialized = await _speech.initialize(
      onStatus: onStatus ?? _handleStatus,
      onError: onError ?? _handleError,
      debugLogging: kDebugMode,
    );

    if (_initialized) {
      final locales = await _speech.locales();
      final indianEnglish =
          locales.where((l) => l.localeId.startsWith('en_IN')).firstOrNull;
      if (indianEnglish != null) {
        _localeId = indianEnglish.localeId;
      } else {
        final english =
            locales.where((l) => l.localeId.startsWith('en_')).firstOrNull;
        if (english != null) _localeId = english.localeId;
      }
    }

    return _initialized;
  }

  void _handleStatus(String status) {
    debugPrint('Speech status: $status');
    if (status == 'done' || status == 'notListening') {
      _listening = false;
      final cb = _onComplete;
      _onComplete = null;
      cb?.call();
    }
  }

  void _handleError(Object error) {
    debugPrint('Speech error: $error');
    _listening = false;
    final onError = _onError;
    final cb = _onComplete;
    _onError = null;
    _onComplete = null;
    onError?.call(error);
    cb?.call();
  }

  /// Whether speech recognition is available.
  bool get isAvailable => _initialized;

  /// Whether currently listening.
  bool get isListening => _listening;

  /// Available locales for speech recognition.
  Future<List<stt.LocaleName>> get locales => _speech.locales();

  /// Current locale being used.
  String get currentLocale => _localeId;

  /// Set the recognition locale.
  void setLocale(String localeId) => _localeId = localeId;

  /// Start listening for speech.
  ///
  /// [onResult] is called with partial and final results.
  /// [onComplete] is called when listening stops (timeout or manual stop).
  /// [onError] is called when an error occurs.
  Future<void> startListening({
    required Function(VoiceEntryResult) onResult,
    required VoidCallback onComplete,
    Function(Object)? onError,
    Duration? listenDuration,
  }) async {
    if (!_initialized) {
      final ok = await initialize();
      if (!ok) {
        onComplete();
        return;
      }
    }

    if (_listening) return;

    _listening = true;
    _onComplete = onComplete;
    _onError = onError;

    try {
      await _speech.listen(
        onResult: (result) {
          final recognized = result.recognizedWords;
          if (recognized.isNotEmpty) {
            onResult(VoiceEntryResult(
              recognizedText: recognized,
              isFinal: result.finalResult,
              parsed: parseTransaction(recognized),
            ));
          }
        },
        listenOptions: stt.SpeechListenOptions(
          listenFor: listenDuration ?? const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 5),
          localeId: _localeId,
          partialResults: true,
          onDevice: false,
        ),
      );
    } catch (e) {
      _listening = false;
      _onComplete = null;
      _onError = null;
      onError?.call(e);
      onComplete();
    }
  }

  /// Stop listening.
  Future<void> stopListening() async {
    if (_listening) {
      await _speech.stop();
    }
  }

  /// Cancel listening (discards current utterance).
  Future<void> cancelListening() async {
    if (_listening) {
      await _speech.cancel();
    }
  }

  /// Dispose resources.
  void dispose() {
    _speech.stop();
    _initialized = false;
  }

  /// Parse a natural language transaction from text.
  ///
  /// Examples:
  /// - "spent 250 on groceries via UPI" -> expense 250, category "Groceries"
  /// - "received 5000 salary" -> income 5000, category "Salary"
  /// - "paid 1000 rent" -> expense 1000, category "Rent"
  /// - "transfer 2000 to savings" -> transfer 2000, account "Savings"
  VoiceParsedTransaction? parseTransaction(String text) {
    final lower = text.toLowerCase().trim();
    if (lower.isEmpty) return null;

    final amountMatch = RegExp(
      r'(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)\s*(?:rupees?|rs\.?|₹)?',
      caseSensitive: false,
    ).firstMatch(lower);

    final spentAmountMatch = RegExp(
      r'(?:spent|paid|spend|pay|bought|buy|cost)\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(lower);

    final incomeAmountMatch = RegExp(
      r'(?:received|got|earned|income|salary|credited)\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(lower);

    final transferAmountMatch = RegExp(
      r'(?:transfer|move|send)\s+(?:rs\.?|₹)?\s*(\d[\d,]*(?:\.\d{1,2})?)',
      caseSensitive: false,
    ).firstMatch(lower);

    int? amountMinor;
    var kind = TxKind.expense;

    if (incomeAmountMatch != null) {
      amountMinor = _parseAmount(incomeAmountMatch.group(1)!);
      kind = TxKind.income;
    } else if (transferAmountMatch != null) {
      amountMinor = _parseAmount(transferAmountMatch.group(1)!);
      kind = TxKind.transfer;
    } else if (spentAmountMatch != null) {
      amountMinor = _parseAmount(spentAmountMatch.group(1)!);
      kind = TxKind.expense;
    } else if (amountMatch != null) {
      amountMinor = _parseAmount(amountMatch.group(1)!);
      kind = TxKind.expense;
    }

    if (amountMinor == null || amountMinor <= 0) return null;

    String? category;
    String? account;
    final note = text.trim();

    final categoryPatterns = [
      RegExp(r'\bon\s+([a-zA-Z][a-zA-Z0-9\s&]{1,30})', caseSensitive: false),
      RegExp(r'\bfor\s+([a-zA-Z][a-zA-Z0-9\s&]{1,30})', caseSensitive: false),
      RegExp(r'\bat\s+([a-zA-Z][a-zA-Z0-9\s&]{1,30})', caseSensitive: false),
    ];

    for (final pattern in categoryPatterns) {
      final match = pattern.firstMatch(lower);
      if (match != null) {
        category = _cleanCategory(match.group(1)!);
        break;
      }
    }

    // For income/expense, a trailing noun often names the category, e.g.
    // "received 5000 salary" or "paid 1000 rent".
    if (category == null && kind != TxKind.transfer) {
      final trailing = RegExp(
        r'(?:received|got|earned|salary|credited|paid|spent|spend|pay|bought|buy|cost)\s+(?:rs\.?|₹)?\s*\d[\d,]*(?:\.\d{1,2})?\s+(?:rupees?\s+)?([a-zA-Z][a-zA-Z0-9\s&]{1,30})',
        caseSensitive: false,
      ).firstMatch(lower);
      if (trailing != null) {
        category = _cleanCategory(trailing.group(1)!);
      }
    }

    final accountPatterns = [
      RegExp(r'\bvia\s+([a-zA-Z][a-zA-Z0-9\s]{1,30})', caseSensitive: false),
      RegExp(r'\bfrom\s+([a-zA-Z][a-zA-Z0-9\s]{1,30})', caseSensitive: false),
    ];

    for (final pattern in accountPatterns) {
      final match = pattern.firstMatch(lower);
      if (match != null) {
        account = _cleanAccount(match.group(1)!);
        break;
      }
    }

    if (kind == TxKind.transfer) {
      final toMatch = RegExp(
        r'\bto\s+([a-zA-Z][a-zA-Z0-9\s]{1,30})',
        caseSensitive: false,
      ).firstMatch(lower);
      if (toMatch != null) {
        account = _cleanAccount(toMatch.group(1)!);
      }
    }

    return VoiceParsedTransaction(
      kind: kind,
      amountMinor: amountMinor,
      category: category,
      account: account,
      note: note,
    );
  }

  int _parseAmount(String amountStr) {
    final cleaned = amountStr.replaceAll(',', '');
    final parsed = double.tryParse(cleaned);
    if (parsed == null) return 0;
    return (parsed * 100).round();
  }

  String _cleanCategory(String raw) {
    var cleaned = raw.trim().toLowerCase();
    // Cut everything from the first connector word so "groceries via UPI"
    // becomes just "groceries".
    final cut = RegExp(r'\s+(?:via|from|to|using|with)\b');
    final match = cut.firstMatch(cleaned);
    if (match != null) {
      cleaned = cleaned.substring(0, match.start);
    }
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.isEmpty) return '';
    return cleaned
        .split(' ')
        .map((w) => w.isEmpty ? '' : w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  String _cleanAccount(String raw) {
    var cleaned = raw.trim();
    cleaned = cleaned.replaceAll(RegExp(r'\s+'), ' ').trim();
    return cleaned
        .split(' ')
        .map((w) => w.isEmpty ? '' : w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }
}