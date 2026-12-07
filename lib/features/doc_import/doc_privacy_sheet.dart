import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/theme_controller.dart' show settingsStoreProvider;
import 'ai_assist.dart';

/// Privacy explainer for document scanning, plus the optional AI opt-in.
Future<void> showDocumentImportSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _DocumentImportSheet(ref: ref),
  );
}

class _DocumentImportSheet extends StatefulWidget {
  final WidgetRef ref;
  const _DocumentImportSheet({required this.ref});

  @override
  State<_DocumentImportSheet> createState() => _DocumentImportSheetState();
}

class _DocumentImportSheetState extends State<_DocumentImportSheet> {
  bool get _assistConfigured =>
      widget.ref.read(docAiAssistProvider).isConfigured;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = widget.ref.read(settingsStoreProvider);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.document_scanner_outlined, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Document import',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Read loan papers, receipts and statements without giving them to '
            'anyone. The scan happens entirely on this phone.',
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 16),
          const _Bullet(
            icon: Icons.phone_android_outlined,
            title: 'On-device only',
            body:
                'Photos are read with the phone’s own OCR engine. The image '
                'is never uploaded or shared.',
          ),
          const _Bullet(
            icon: Icons.visibility_off_outlined,
            title: 'Sensitive numbers are masked',
            body:
                'PAN, Aadhaar, card numbers, CVVs and full account numbers are '
                'reduced to a last-4 hint before any text is stored.',
          ),
          const _Bullet(
            icon: Icons.fact_check_outlined,
            title: 'You confirm every field',
            body:
                'Scanned values land in the normal editor. Nothing is created '
                'in your books until you tap Save.',
          ),
          const _Bullet(
            icon: Icons.lock_outline,
            title: 'Copies are optional and encrypted',
            body:
                'You choose whether to keep an encrypted copy of the document. '
                'It is sealed with a key held in Android Keystore.',
          ),
          const _Bullet(
            icon: Icons.translate,
            title: 'English and Hindi text',
            body:
                'Latin and Devanagari text is recognised. Odia script is not '
                'supported yet — the app will tell you instead of guessing.',
          ),
          if (_assistConfigured) ...[
            const Divider(height: 28),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const Icon(Icons.auto_awesome_outlined),
              title: const Text('Optional AI assist'),
              subtitle: const Text(
                'Sends masked document text to the configured helper. '
                'Never sends the image, PAN, Aadhaar, card numbers or CVV. '
                'Off by default.',
              ),
              value: store.docAiConsent,
              onChanged: (v) async {
                await store.setDocAiConsent(v);
                if (mounted) setState(() {});
              },
            ),
          ],
          const Divider(height: 28),
          Text(
            'Saving and backups',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Loans and assets you save are included in your normal encrypted '
            'backup. Document copies stay on this phone; they are not part of '
            'a backup file.',
            style: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Got it'),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'No analytics and no ads. See the privacy policy in Settings › '
            'Privacy & security.',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _Bullet({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  body,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
