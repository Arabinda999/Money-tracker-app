import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/formatting/money.dart';
import '../../domain/models/enums.dart';
import '../quick_entry/quick_entry_sheet.dart';
import 'sms_parser.dart';
import 'sms_reader.dart' show SmsMessage;

/// Paste / share import for the Play Store flavor (and an always-available
/// shortcut in the sideload flavor).
///
/// The user is in full control: they paste exactly one message, the app parses
/// it on-device, and nothing is saved until they confirm in Quick Entry.
/// No SMS permission, no inbox access, no upload.
Future<SmsCandidate?> showTransactionTextImport(
  BuildContext context, {
  String? initialText,
}) {
  return showModalBottomSheet<SmsCandidate>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _TextImportSheet(initialText: initialText),
  );
}

/// Opens the normal Quick Entry sheet for a parsed import, then saves through
/// the existing transaction flow. [suggestedCategoryId] lets the SMS screen
/// reuse the learned merchant→category mapping.
Future<void> addCandidateViaQuickEntry(
  BuildContext context,
  SmsCandidate candidate, {
  int? suggestedCategoryId,
  VoidCallback? onSaved,
}) {
  return QuickEntrySheet.show(
    context,
    prefill: QuickEntryPrefill(
      amountMinor: candidate.amountMinor,
      kind: candidate.kind,
      note: candidate.note,
      date: candidate.receivedAt,
      source: DataSource.sms,
      suggestedCategoryId: suggestedCategoryId,
    ),
    onSaved: onSaved,
  );
}

class _TextImportSheet extends StatefulWidget {
  final String? initialText;
  const _TextImportSheet({this.initialText});

  @override
  State<_TextImportSheet> createState() => _TextImportSheetState();
}

class _TextImportSheetState extends State<_TextImportSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initialText ?? '');
  SmsCandidate? _candidate;
  bool _parsed = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    if ((widget.initialText ?? '').trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _parse());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      setState(() => _message = 'Your clipboard is empty.');
      return;
    }
    _controller.text = text;
    _parse();
  }

  void _parse() {
    final text = _controller.text.trim();
    FocusScope.of(context).unfocus();
    if (text.isEmpty) {
      setState(() {
        _parsed = true;
        _candidate = null;
        _message = 'Paste a bank or UPI message first.';
      });
      return;
    }
    final candidate = const SmsTransactionParser().parse(
      SmsMessage(
        id: 'paste:${DateTime.now().microsecondsSinceEpoch}',
        sender: 'pasted',
        body: text,
        receivedAt: DateTime.now(),
      ),
    );
    setState(() {
      _parsed = true;
      _candidate = candidate;
      _message = candidate == null
          ? 'No clear debit or credit was found. Check the message and try '
              'again, or add the entry manually.'
          : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final insets = MediaQuery.viewInsetsOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: insets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.content_paste_go_rounded,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Paste a payment message',
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'You choose the message. It is parsed on this phone.',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _controller,
              minLines: 4,
              maxLines: 8,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              onChanged: (_) {
                if (_parsed) setState(() => _parsed = false);
              },
              decoration: InputDecoration(
                hintText: 'e.g. Rs.500.00 debited from A/c XX1234 to VPA '
                    'swiggy@ybl on 12-11-26',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: 'Paste from clipboard',
                  onPressed: _paste,
                  icon: const Icon(Icons.content_paste_rounded),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Nothing is uploaded. OTPs, failed payments and marketing '
              'messages are ignored.',
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
            if (_message != null) ...[
              const SizedBox(height: 10),
              Text(
                _message!,
                style: TextStyle(fontSize: 12.5, color: scheme.error),
              ),
            ],
            if (_candidate != null) ...[
              const SizedBox(height: 14),
              _ImportPreview(
                candidate: _candidate!,
                onAdd: () => Navigator.of(context).pop(_candidate),
              ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _paste,
                    icon: const Icon(Icons.content_paste_rounded),
                    label: const Text('Paste'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    onPressed: _parse,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Find transaction'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ImportPreview extends StatelessWidget {
  final SmsCandidate candidate;
  final VoidCallback onAdd;
  const _ImportPreview({required this.candidate, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isExpense = candidate.kind == TxKind.expense;
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isExpense
                      ? Icons.south_west_rounded
                      : Icons.north_east_rounded,
                  size: 18,
                  color: isExpense ? scheme.error : scheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  isExpense ? 'Expense' : 'Income',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  Money.inr(candidate.amountMinor, decimals: true),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              candidate.title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (candidate.merchant != null && candidate.merchant != candidate.title)
              Text(
                candidate.merchant!,
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Review & add'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
