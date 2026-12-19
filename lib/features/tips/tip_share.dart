import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/i18n/app_strings.dart';
import 'tip_icons.dart';
import 'tips_models.dart';

/// Clean, shareable tip image (no buttons, no app chrome). Fixed 360 dp wide
/// so the exported PNG is crisp at 2.5x regardless of the phone width.
class TipShareCard extends StatelessWidget {
  final Tip tip;
  final TipCategory? category;
  final String lang;
  final AppStrings strings;

  const TipShareCard({
    super.key,
    required this.tip,
    required this.category,
    required this.lang,
    required this.strings,
  });

  @override
  Widget build(BuildContext context) {
    final catLabel = category?.labelFor(lang) ?? '';
    return Container(
      width: 360,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B2350), Color(0xFF3B3F8F)],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFF4C95D).withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  tipIcon(category?.iconName),
                  size: 20,
                  color: const Color(0xFFF4C95D),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  strings.text('tipsTitle'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFF4C95D),
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const Text(
                'Dhan Diary',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            tip.textFor(lang),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  catLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  strings.text('tipsShareFooter'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 10.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Renders [TipShareCard] off-screen, captures it as PNG, and opens the
/// system share sheet. Throws on failure so the caller can show a message.
Future<void> shareTipAsImage({
  required BuildContext context,
  required Tip tip,
  required TipCategory? category,
  required String lang,
  required AppStrings strings,
}) async {
  final key = GlobalKey();
  final overlay = Overlay.of(context, rootOverlay: true);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: -2000,
      top: 0,
      child: Material(
        color: Colors.transparent,
        child: RepaintBoundary(
          key: key,
          child: TipShareCard(
            tip: tip,
            category: category,
            lang: lang,
            strings: strings,
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  try {
    await WidgetsBinding.instance.endOfFrame;
    final boundary =
        key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) throw StateError('Tip image is not ready');
    final image = await boundary.toImage(pixelRatio: 2.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (bytes == null) throw StateError('Tip image encoding failed');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/dhan_diary_tip_${tip.id}.png');
    await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        subject: strings.text('tipsShareSubject'),
        text: tip.textFor(lang),
      ),
    );
  } finally {
    entry.remove();
  }
}
