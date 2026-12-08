// Brand asset generator for Dhan Diary.
//
// Run with:  flutter test tool/gen_branding.dart
//
// It renders every raster asset (icons, adaptive layers, splash, notification,
// Play Store graphics, social card) with Flutter's own anti-aliased canvas and
// writes the matching SVG sources. Output is deterministic and commits cleanly.
//
// No personal data, no network. Safe to run in CI.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';

// ---------------------------------------------------------------------------
// Brand palette
// ---------------------------------------------------------------------------
const ink = Color(0xFF0B1220);
const indigo = Color(0xFF4F46E5);
const indigoDeep = Color(0xFF312E81);
const indigoBright = Color(0xFF6366F1);
const mint = Color(0xFF34D399);
const mintSoft = Color(0xFFA7F3D0);
const cloud = Color(0xFFF6F8FC);
const slate = Color(0xFF94A3B8);

const root = 'branding';

Future<void> _loadFont(String family, String path) async {
  final bytes = File(path).readAsBytesSync();
  final loader = FontLoader(family)
    ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  await loader.load();
}

void _ensureDir(String path) {
  Directory(path).createSync(recursive: true);
}

Future<void> _writePng(
  int width,
  int height,
  String path,
  void Function(Canvas canvas, Size size) paint,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = Size(width.toDouble(), height.toDouble());
  paint(canvas, size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  _ensureDir(File(path).parent.path);
  File(path).writeAsBytesSync(data!.buffer.asUint8List());
  image.dispose();
  picture.dispose();
}

// ---------------------------------------------------------------------------
// The glyph: two ledger bars + one arrow-bar + a baseline.
// Designed on a 1000 x 1000 grid, glyph bounds roughly x 180..830, y 290..850.
// ---------------------------------------------------------------------------
void _drawGlyph(
  Canvas canvas,
  Rect box,
  Color color, {
  double baselineOpacity = 0.55,
}) {
  final scale = (box.width < box.height ? box.width : box.height) / 1000.0;
  final dx = box.left + (box.width - 1000 * scale) / 2;
  final dy = box.top + (box.height - 1000 * scale) / 2 - 68 * scale;
  Offset p(double x, double y) => Offset(dx + x * scale, dy + y * scale);
  double s(double v) => v * scale;

  final paint = Paint()..color = color;
  final baselinePaint = Paint()..color = color.withValues(alpha: baselineOpacity);

  // Baseline / ledger line.
  final baseline = RRect.fromRectAndRadius(
    Rect.fromPoints(p(180, 800), p(830, 844)),
    Radius.circular(s(22)),
  );
  canvas.drawRRect(baseline, baselinePaint);

  // Bar 1 and bar 2.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromPoints(p(232, 606), p(344, 780)),
      Radius.circular(s(28)),
    ),
    paint,
  );
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromPoints(p(432, 512), p(544, 780)),
      Radius.circular(s(28)),
    ),
    paint,
  );

  // Arrow-bar (shaft + head).
  final shaft = RRect.fromRectAndRadius(
    Rect.fromPoints(p(632, 470), p(744, 780)),
    Radius.circular(s(28)),
  );
  canvas.drawRRect(shaft, paint);
  final head = Path()
    ..moveTo(p(586, 486).dx, p(586, 486).dy)
    ..lineTo(p(688, 292).dx, p(688, 292).dy)
    ..lineTo(p(790, 486).dx, p(790, 486).dy)
    ..close();
  canvas.drawPath(head, paint);
}

void _drawBadge(Canvas canvas, Rect rect, {bool rounded = true, double radius = 0.22}) {
  final rrect = rounded
      ? RRect.fromRectAndRadius(rect, Radius.circular(rect.width * radius))
      : RRect.fromRectAndRadius(rect, Radius.zero);
  final shader = ui.Gradient.linear(
    rect.topLeft,
    rect.bottomRight,
    const [indigoBright, indigo, indigoDeep],
    const [0.0, 0.55, 1.0],
  );
  canvas.drawRRect(rrect, Paint()..shader = shader);
  // Subtle inner highlight for depth.
  canvas.drawRRect(
    rrect.deflate(rect.width * 0.035),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = rect.width * 0.012
      ..color = Colors.white.withValues(alpha: 0.10),
  );
}

void _drawIcon(Canvas canvas, Size size, {bool rounded = true}) {
  final rect = Offset.zero & size;
  _drawBadge(canvas, rect, rounded: rounded);
  final g = size.width * 0.78;
  final box = Rect.fromCenter(
    center: Offset(size.width / 2, size.height / 2),
    width: g,
    height: g,
  );
  _drawGlyph(canvas, box, Colors.white);
}

void _drawSymbolOnly(Canvas canvas, Rect rect, {bool rounded = true}) {
  _drawBadge(canvas, rect, rounded: rounded);
  final g = rect.width * 0.70;
  _drawGlyph(
    canvas,
    Rect.fromCenter(
      center: rect.center,
      width: g,
      height: g,
    ),
    Colors.white,
  );
}

void _drawMonochromeGlyph(Canvas canvas, Size size, {Color color = Colors.white}) {
  final g = size.width * 0.78;
  _drawGlyph(
    canvas,
    Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: g,
      height: g,
    ),
    color,
  );
}

TextPainter _text(
  String text,
  TextStyle style, {
  double maxWidth = double.infinity,
  TextAlign align = TextAlign.left,
}) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    textAlign: align,
    maxLines: 1,
  )..layout(maxWidth: maxWidth);
  return tp;
}

void _drawWordmark(
  Canvas canvas,
  Offset at, {
  double size = 120,
  Color color = Colors.white,
  Color accent = mintSoft,
}) {
  final bold = _text(
    'Dhan',
    TextStyle(
      fontFamily: 'NotoBold',
      fontSize: size,
      height: 1.0,
      letterSpacing: -size * 0.02,
      color: color,
    ),
  );
  bold.paint(canvas, at);
  final light = _text(
    ' Diary',
    TextStyle(
      fontFamily: 'NotoRegular',
      fontSize: size,
      height: 1.0,
      letterSpacing: -size * 0.01,
      color: color,
    ),
  );
  light.paint(canvas, at + Offset(bold.width, 0));
  // Accent dot after the wordmark.
  canvas.drawCircle(
    at + Offset(bold.width + light.width + size * 0.10, size * 0.63),
    size * 0.075,
    Paint()..color = accent,
  );
}

// ---------------------------------------------------------------------------
// SVG sources (kept in sync with the rendered geometry above).
// ---------------------------------------------------------------------------
const _glyphSvg = '''
  <g fill="currentColor">
    <rect x="180" y="800" width="650" height="44" rx="22" opacity="0.55"/>
    <rect x="232" y="606" width="112" height="174" rx="28"/>
    <rect x="432" y="512" width="112" height="268" rx="28"/>
    <rect x="632" y="470" width="112" height="310" rx="28"/>
    <path d="M586 486 L688 292 L790 486 Z"/>
  </g>''';

String _symbolSvg({bool rounded = true}) => '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" width="1000" height="1000" role="img" aria-label="Dhan Diary symbol">
  <defs>
    <linearGradient id="badge" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#6366F1"/>
      <stop offset="0.55" stop-color="#4F46E5"/>
      <stop offset="1" stop-color="#312E81"/>
    </linearGradient>
  </defs>
  ${rounded ? '<rect width="1000" height="1000" rx="220" fill="url(#badge)"/>' : '<rect width="1000" height="1000" fill="url(#badge)"/>'}
  <g color="#FFFFFF">
$_glyphSvg
  </g>
</svg>''';

const _monochromeSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000" width="1000" height="1000" role="img" aria-label="Dhan Diary monochrome symbol">
  <g color="#FFFFFF">
$_glyphSvg
  </g>
</svg>''';

const _horizontalSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2400 640" width="2400" height="640" role="img" aria-label="Dhan Diary logo">
  <defs>
    <linearGradient id="badge" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#6366F1"/>
      <stop offset="0.55" stop-color="#4F46E5"/>
      <stop offset="1" stop-color="#312E81"/>
    </linearGradient>
  </defs>
  <rect x="40" y="40" width="560" height="560" rx="123" fill="url(#badge)"/>
  <g transform="translate(40 40) scale(0.56)" color="#FFFFFF">
$_glyphSvg
  </g>
  <text x="680" y="340" font-family="Noto Sans, Arial, sans-serif" font-size="150" font-weight="700" fill="#0B1220">Dhan<tspan font-weight="400"> Diary</tspan></text>
  <circle cx="2160" cy="300" r="16" fill="#34D399"/>
  <text x="682" y="450" font-family="Noto Sans, Arial, sans-serif" font-size="44" letter-spacing="4" fill="#64748B">TRACK EVERY RUPEE. GROW EVERY DAY.</text>
</svg>''';

const _horizontalDarkSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2400 640" width="2400" height="640" role="img" aria-label="Dhan Diary logo dark">
  <defs>
    <linearGradient id="badge" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#6366F1"/>
      <stop offset="0.55" stop-color="#4F46E5"/>
      <stop offset="1" stop-color="#312E81"/>
    </linearGradient>
  </defs>
  <rect x="40" y="40" width="560" height="560" rx="123" fill="url(#badge)"/>
  <g transform="translate(40 40) scale(0.56)" color="#FFFFFF">
$_glyphSvg
  </g>
  <text x="680" y="340" font-family="Noto Sans, Arial, sans-serif" font-size="150" font-weight="700" fill="#FFFFFF">Dhan<tspan font-weight="400"> Diary</tspan></text>
  <circle cx="2160" cy="300" r="16" fill="#34D399"/>
  <text x="682" y="450" font-family="Noto Sans, Arial, sans-serif" font-size="44" letter-spacing="4" fill="#94A3B8">TRACK EVERY RUPEE. GROW EVERY DAY.</text>
</svg>''';

void _writeText(String path, String content) {
  _ensureDir(File(path).parent.path);
  File(path).writeAsStringSync(content);
}

// ---------------------------------------------------------------------------
// Android vector drawables
// ---------------------------------------------------------------------------
const _adaptiveIconXml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background"/>
    <foreground android:drawable="@drawable/ic_launcher_foreground"/>
    <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
''';

const _adaptiveBackgroundXml = '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient
        android:angle="315"
        android:startColor="#6366F1"
        android:centerColor="#4F46E5"
        android:endColor="#312E81"
        android:type="linear" />
    <size android:width="108dp" android:height="108dp" />
</shape>
''';

// 108dp viewport; glyph placed inside the 66dp safe zone.
const _adaptiveForegroundXml = '''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <group android:translateX="16.3" android:translateY="11.3" android:scaleX="0.0754" android:scaleY="0.0754">
        <path android:fillColor="#FFFFFFFF" android:pathData="M180,800 h650 v44 h-650 z"/>
        <path android:fillColor="#FFFFFFFF" android:pathData="M232,606 h112 a28,28 0 0 1 28,28 v146 a28,28 0 0 1 -28,28 h-112 a28,28 0 0 1 -28,-28 v-146 a28,28 0 0 1 28,-28 z"/>
        <path android:fillColor="#FFFFFFFF" android:pathData="M432,512 h112 a28,28 0 0 1 28,28 v240 a28,28 0 0 1 -28,28 h-112 a28,28 0 0 1 -28,-28 v-240 a28,28 0 0 1 28,-28 z"/>
        <path android:fillColor="#FFFFFFFF" android:pathData="M632,470 h112 a28,28 0 0 1 28,28 v282 a28,28 0 0 1 -28,28 h-112 a28,28 0 0 1 -28,-28 v-282 a28,28 0 0 1 28,-28 z"/>
        <path android:fillColor="#FFFFFFFF" android:pathData="M586,486 L688,292 L790,486 Z"/>
    </group>
</vector>
''';

const _notificationVectorXml = '''<?xml version="1.0" encoding="utf-8"?>
<!-- White monochrome notification glyph. No background, no gradient. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M4,18.6 h16 v1 h-16 z" />
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M5.6,14.6 h2.7 v4 h-2.7 z" />
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M10.5,12.3 h2.7 v6.3 h-2.7 z" />
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M15.4,11.2 h2.7 v7.4 h-2.7 z" />
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M14.1,11.6 L16.75,6.8 L19.4,11.6 Z" />
</vector>
''';

void _writeAndroidRes() {
  const res = 'android/app/src/main/res';
  _writeText('$res/mipmap-anydpi-v26/launcher_icon.xml', _adaptiveIconXml);
  _writeText('$res/drawable/ic_launcher_background.xml', _adaptiveBackgroundXml);
  _writeText('$res/drawable/ic_launcher_foreground.xml', _adaptiveForegroundXml);
  _writeText('$res/drawable/ic_launcher_monochrome.xml', _adaptiveForegroundXml);
  _writeText('$res/drawable/ic_notification.xml', _notificationVectorXml);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render Dhan Diary brand assets', () async {
    await _loadFont('NotoBold', 'assets/fonts/NotoSans-Bold.ttf');
    await _loadFont('NotoRegular', 'assets/fonts/NotoSans-Regular.ttf');

    // --- SVG sources -------------------------------------------------------
    _writeText('$root/logo/dhan-diary-symbol.svg', _symbolSvg(rounded: true));
    _writeText(
      '$root/logo/dhan-diary-symbol-square.svg',
      _symbolSvg(rounded: false),
    );
    _writeText('$root/logo/dhan-diary-monochrome.svg', _monochromeSvg);
    _writeText('$root/logo/dhan-diary-horizontal-light.svg', _horizontalSvg);
    _writeText('$root/logo/dhan-diary-horizontal-dark.svg', _horizontalDarkSvg);
    _writeText('$root/adaptive/ic_launcher_foreground.xml', _adaptiveForegroundXml);
    _writeText('$root/adaptive/ic_launcher_background.xml', _adaptiveBackgroundXml);
    _writeText('$root/adaptive/launcher_icon.xml', _adaptiveIconXml);
    _writeText('$root/monochrome/ic_launcher_monochrome.xml', _adaptiveForegroundXml);
    _writeText('$root/notification/ic_notification.xml', _notificationVectorXml);

    // --- Brand PNG exports -------------------------------------------------
    await _writePng(1024, 1024, '$root/logo/symbol-1024.png', (c, s) {
      _drawSymbolOnly(c, Offset.zero & s);
    });
    await _writePng(1024, 1024, '$root/logo/symbol-dark-1024.png', (c, s) {
      _drawSymbolOnly(c, Offset.zero & s);
    });
    await _writePng(1024, 1024, '$root/logo/symbol-light-1024.png', (c, s) {
      _drawSymbolOnly(c, Offset.zero & s);
    });
    await _writePng(1024, 1024, '$root/logo/app-icon-1024.png', (c, s) {
      _drawIcon(c, s);
    });
    await _writePng(2400, 640, '$root/logo/horizontal-light.png', (c, s) {
      c.drawRect(Offset.zero & s, Paint()..color = Colors.white);
      _drawSymbolOnly(c, Rect.fromLTWH(40, 40, 560, 560));
      _drawWordmark(c, const Offset(680, 250), size: 150, color: ink,
          accent: mint);
    });
    await _writePng(2400, 640, '$root/logo/horizontal-dark.png', (c, s) {
      _drawSymbolOnly(c, Rect.fromLTWH(40, 40, 560, 560));
      _drawWordmark(c, const Offset(680, 250), size: 150, color: Colors.white,
          accent: mintSoft);
    });
    await _writePng(192, 192, '$root/notification/ic_notification-192.png', (c, s) {
      _drawMonochromeGlyph(c, s);
    });

    // --- Play Store graphics ----------------------------------------------
    await _writePng(512, 512, '$root/play-store/play-icon-512.png', (c, s) {
      _drawIcon(c, s, rounded: false);
    });
    await _writePng(1024, 500, '$root/play-store/feature-graphic-1024x500.png',
        (c, s) {
      // Background.
      final bg = ui.Gradient.linear(
        const Offset(0, 0),
        const Offset(1024, 500),
        const [ink, Color(0xFF171243), indigoDeep],
        const [0.0, 0.55, 1.0],
      );
      c.drawRect(Offset.zero & s, Paint()..shader = bg);
      // Decorative ascending bars on the right.
      final barPaint = Paint()..color = Colors.white.withValues(alpha: 0.06);
      for (var i = 0; i < 5; i++) {
        final h = 60.0 + i * 46;
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(700 + i * 56, 420 - h, 34, h),
            const Radius.circular(16),
          ),
          barPaint,
        );
      }
      c.drawCircle(
        const Offset(910, 120),
        150,
        Paint()..color = indigoBright.withValues(alpha: 0.18),
      );
      _drawSymbolOnly(c, Rect.fromLTWH(72, 145, 210, 210));
      _drawWordmark(c, const Offset(320, 168), size: 72, color: Colors.white,
          accent: mint);
      final tag = _text(
        'Track every rupee. Grow every day.',
        const TextStyle(
          fontFamily: 'NotoRegular',
          fontSize: 30,
          color: mintSoft,
          letterSpacing: 0.4,
        ),
      );
      tag.paint(c, const Offset(322, 268));
      final sub = _text(
        'Loans  ·  Assets  ·  Budgets  ·  Goals  ·  Private by design',
        const TextStyle(
          fontFamily: 'NotoRegular',
          fontSize: 21,
          color: slate,
          letterSpacing: 0.3,
        ),
      );
      sub.paint(c, const Offset(322, 318));
    });

    // --- Social card -------------------------------------------------------
    await _writePng(1200, 630, '$root/social/social-card-1200x630.png', (c, s) {
      final bg = ui.Gradient.linear(
        Offset.zero,
        const Offset(1200, 630),
        const [ink, Color(0xFF171243), indigoDeep],
        const [0.0, 0.55, 1.0],
      );
      c.drawRect(Offset.zero & s, Paint()..shader = bg);
      _drawSymbolOnly(c, Rect.fromLTWH(120, 96, 220, 220));
      _drawWordmark(c, const Offset(380, 130), size: 84, color: Colors.white,
          accent: mint);
      final tag = _text(
        'Track every rupee. Grow every day.',
        const TextStyle(
          fontFamily: 'NotoRegular',
          fontSize: 34,
          color: mintSoft,
        ),
      );
      tag.paint(c, const Offset(382, 240));
      final sub = _text(
        'Offline-first personal finance for Android.',
        const TextStyle(fontFamily: 'NotoRegular', fontSize: 24, color: slate),
      );
      sub.paint(c, const Offset(122, 420));
    });

    // --- Splash sources ----------------------------------------------------
    // Legacy: symbol artwork on transparent (background comes from color).
    await _writePng(1152, 1152, 'assets/splash/splash_screen.png', (c, s) {
      _drawSymbolOnly(c, Rect.fromLTWH(320, 320, 512, 512));
    });
    // Android 12: 1152 canvas, 768 logical icon in the middle.
    await _writePng(1152, 1152, 'assets/splash/splash_android12.png', (c, s) {
      _drawSymbolOnly(c, Rect.fromLTWH(256, 256, 640, 640));
    });

    // --- Launcher icon sources (used by flutter_launcher_icons) -------------
    await _writePng(1024, 1024, 'assets/icon/app_icon.png', (c, s) {
      _drawIcon(c, s);
    });
    await _writePng(1024, 1024, 'assets/icon/app_icon_foreground.png', (c, s) {
      _drawMonochromeGlyph(c, s);
    });
    await _writePng(1024, 1024, 'assets/icon/app_icon_monochrome.png', (c, s) {
      _drawMonochromeGlyph(c, s);
    });

    // --- Android density buckets --------------------------------------------
    const legacy = {
      'mdpi': 48,
      'hdpi': 72,
      'xhdpi': 96,
      'xxhdpi': 144,
      'xxxhdpi': 192,
    };
    const fg = {
      'mdpi': 108,
      'hdpi': 162,
      'xhdpi': 216,
      'xxhdpi': 324,
      'xxxhdpi': 432,
    };
    for (final entry in legacy.entries) {
      final px = entry.value;
      final dir = 'android/app/src/main/res/mipmap-${entry.key}';
      await _writePng(px, px, '$dir/launcher_icon.png', (c, s) {
        _drawIcon(c, s);
      });
      await _writePng(px, px, '$dir/ic_launcher.png', (c, s) {
        _drawIcon(c, s);
      });
    }
    for (final entry in fg.entries) {
      final px = entry.value;
      final dir = 'android/app/src/main/res/drawable-${entry.key}';
      await _writePng(px, px, '$dir/ic_launcher_foreground.png', (c, s) {
        _drawGlyph(
          c,
          Rect.fromCenter(
            center: Offset(s.width / 2, s.height / 2),
            width: s.width * 0.70,
            height: s.width * 0.70,
          ),
          Colors.white,
        );
      });
      await _writePng(px, px, '$dir/ic_launcher_monochrome.png', (c, s) {
        _drawGlyph(
          c,
          Rect.fromCenter(
            center: Offset(s.width / 2, s.height / 2),
            width: s.width * 0.70,
            height: s.width * 0.70,
          ),
          Colors.white,
        );
      });
    }

    // --- Brand kit ----------------------------------------------------------
    _writeText('$root/guidelines/brand-colors.json', '''{
  "ink": "#0B1220",
  "indigo": "#4F46E5",
  "indigoDeep": "#312E81",
  "indigoBright": "#6366F1",
  "mint": "#34D399",
  "mintSoft": "#A7F3D0",
  "cloud": "#F6F8FC",
  "slate": "#94A3B8"
}
''');
    _writeAndroidRes();
  });
}










