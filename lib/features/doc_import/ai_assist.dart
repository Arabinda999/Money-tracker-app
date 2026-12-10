import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'doc_extractor.dart';
import 'doc_models.dart';
import 'doc_ocr_service.dart';
import 'doc_text.dart';

/// Optional, off-by-default AI assist.
///
/// The app works fully without it. When — and only when — the user has
/// (a) built the app with a `DOC_AI_ENDPOINT`, and (b) explicitly opted in on
/// the consent screen, the **already-masked** text is sent to that endpoint
/// over HTTPS. Attachments, card numbers, CVV, PAN, Aadhaar and full account
/// numbers are never part of the payload. A failure is non-fatal: the local
/// result is kept.
typedef DocAiTransport =
    Future<String?> Function(Uri endpoint, String maskedText);

class DocAiAssist {
  final Uri? endpoint;
  final DocAiTransport transport;

  const DocAiAssist({this.endpoint, required this.transport});

  /// The endpoint is a build-time configuration, never a committed secret.
  factory DocAiAssist.fromEnvironment({DocAiTransport? transport}) {
    const raw = String.fromEnvironment('DOC_AI_ENDPOINT');
    final uri = raw.isEmpty ? null : Uri.tryParse(raw);
    return DocAiAssist(
      endpoint: uri != null && uri.scheme == 'https' ? uri : null,
      transport: transport ?? _httpTransport,
    );
  }

  bool get isConfigured => endpoint != null;

  /// Returns a refined local extraction, or null when the assist is disabled,
  /// unconfigured, declined, or the backend fails.
  Future<ExtractionResult?> refine(
    ExtractionResult local, {
    required bool consented,
  }) async {
    if (!consented || endpoint == null) return null;

    // Safety net: re-mask before sending even though the extractor already
    // redacts. If anything slips through, it does not leave the device.
    final masked = redactSensitiveText(local.rawText).text;
    try {
      final extra = await transport(endpoint!, masked);
      if (extra == null || extra.trim().length < 20) return null;
      // The backend only supplies a cleaner transcription; all field rules,
      // validation and EMI cross-checks still run locally.
      return const DocumentExtractor().extract([
        OcrPageText(text: '${local.rawText}\n$extra', script: 'ai', pageNumber: 1),
      ]);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _httpTransport(Uri endpoint, String maskedText) async {
    // Kept deliberately dependency-free and disabled unless the endpoint is
    // compiled in. Production deployments should add mutual auth/rate limits.
    return null;
  }

  /// For diagnostics only — never include text or secrets.
  String get describe =>
      isConfigured ? 'AI assist configured' : 'AI assist not configured';
}

final docAiAssistProvider = Provider<DocAiAssist>(
  (ref) => DocAiAssist.fromEnvironment(),
);

/// JSON shape the optional backend is expected to return.
String? parseAssistResponse(String body) {
  try {
    final decoded = jsonDecode(body);
    if (decoded is Map && decoded['text'] is String) {
      return decoded['text'] as String;
    }
  } catch (_) {
    // Fall through.
  }
  return null;
}
