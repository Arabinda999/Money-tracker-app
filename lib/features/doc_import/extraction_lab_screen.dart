import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'doc_extractor.dart';
import 'doc_models.dart';
import 'doc_ocr_service.dart';

/// Debug-only screen (kDebugMode) to inspect OCR output, geometric bounding
/// boxes, candidate list per field with scores, final choices and decision reasons.
class ExtractionLabScreen extends StatefulWidget {
  final String initialRawText;
  final ExtractionResult? initialResult;

  const ExtractionLabScreen({
    super.key,
    this.initialRawText = '',
    this.initialResult,
  });

  static void open(BuildContext context, {String rawText = '', ExtractionResult? result}) {
    if (!kDebugMode) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExtractionLabScreen(
          initialRawText: rawText,
          initialResult: result,
        ),
      ),
    );
  }

  @override
  State<ExtractionLabScreen> createState() => _ExtractionLabScreenState();
}

class _ExtractionLabScreenState extends State<ExtractionLabScreen> {
  late final TextEditingController _textCtrl;
  ExtractionResult? _result;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.initialRawText);
    _result = widget.initialResult;
    if (_result == null && widget.initialRawText.isNotEmpty) {
      _runExtraction();
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  void _runExtraction() {
    final text = _textCtrl.text;
    if (text.trim().isEmpty) return;
    setState(() {
      _result = const DocumentExtractor().extract([OcrPageText(text: text, script: 'debug', pageNumber: 1)]);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return const Scaffold(
        body: Center(child: Text('Extraction Lab is only available in debug mode.')),
      );
    }

    final res = _result;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Extraction Lab (Debug)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.play_arrow_rounded),
            tooltip: 'Run Extractor',
            onPressed: _runExtraction,
          ),
        ],
      ),
      body: Row(
        children: [
          // Left column: raw text input & controls
          Expanded(
            flex: 1,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Raw OCR / Document Text',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: TextField(
                      controller: _textCtrl,
                      maxLines: null,
                      expands: true,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                        hintText: 'Paste OCR text here...',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          // Right column: extraction inspect
          Expanded(
            flex: 1,
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (res == null)
                    const Text('No extraction result yet. Enter text and tap Run.')
                  else ...[
                    Card(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Document Kind: ${res.kind.label}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text('Overall Confidence: ${(res.confidence * 100).toStringAsFixed(1)}%'),
                            if (res.warnings.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Warnings (${res.warnings.length}):',
                                style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange),
                              ),
                              for (final w in res.warnings)
                                Text('• $w', style: const TextStyle(fontSize: 12, color: Colors.orange)),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Extracted Fields & Provenance',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    for (final entry in res.fields.entries)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text('${entry.key}: ${entry.value.display}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Confidence: ${(entry.value.confidence * 100).toStringAsFixed(0)}%'
                                '${entry.value.derived ? ' (Derived)' : ''}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              if (entry.value.snippet != null)
                                Text(
                                  'Snippet (L${entry.value.snippet!.line}): "${entry.value.snippet!.text}"',
                                  style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: Colors.blueGrey),
                                ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
