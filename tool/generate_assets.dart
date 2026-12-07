import 'dart:io';
import 'dart:math';
import 'package:image/image.dart' as img;

void main() {
  // Generate app icon (512x512)
  final icon = generateIcon(512);
  final iconFile = File('assets/icon/app_icon.png');
  iconFile.parent.createSync(recursive: true);
  iconFile.writeAsBytesSync(img.encodePng(icon));
  stdout.writeln('Generated app icon: ${iconFile.path}');

  // Generate adaptive icon foreground (432x432 for safe zone)
  final foreground = generateIcon(432);
  final foregroundFile = File('assets/icon/app_icon_foreground.png');
  foregroundFile.writeAsBytesSync(img.encodePng(foreground));
  stdout.writeln('Generated adaptive icon foreground: ${foregroundFile.path}');

  // Generate splash screen (1080x1920)
  final splash = generateSplash(1080, 1920);
  final splashFile = File('assets/splash/splash_screen.png');
  splashFile.parent.createSync(recursive: true);
  splashFile.writeAsBytesSync(img.encodePng(splash));
  stdout.writeln('Generated splash screen: ${splashFile.path}');
}

img.Image generateIcon(int size) {
  final image = img.Image(width: size, height: size);
  
  // Deep blue gradient background
  for (int y = 0; y < size; y++) {
    final t = y / size;
    final r = (0x1A + (0x16 - 0x1A) * t).round();
    final g = (0x1A + (0x21 - 0x1A) * t).round();
    final b = (0x2E + (0x3E - 0x2E) * t).round();
    for (int x = 0; x < size; x++) {
      image.setPixel(x, y, img.ColorRgb8(r, g, b));
    }
  }
  
  // Draw â‚¹ symbol (using a simple geometric representation)
  final centerX = size ~/ 2;
  final centerY = size ~/ 2;
  final symbolSize = size ~/ 2;
  
  // Draw the â‚¹ symbol as a path
  // â‚¹ = R with two horizontal lines through it
  final strokeWidth = (size / 25).ceil();
  final white = img.ColorRgb8(255, 255, 255);
  
  // Vertical stem
  drawLine(image, centerX - strokeWidth ~/ 2, centerY - symbolSize ~/ 2, 
           centerX - strokeWidth ~/ 2, centerY + symbolSize ~/ 2, white, strokeWidth);
  
  // Top horizontal bar
  drawLine(image, centerX - symbolSize ~/ 2, centerY - symbolSize ~/ 3, 
           centerX + symbolSize ~/ 3, centerY - symbolSize ~/ 3, white, strokeWidth);
  
  // Middle horizontal bar
  drawLine(image, centerX - symbolSize ~/ 2, centerY + symbolSize ~/ 6, 
           centerX + symbolSize ~/ 3, centerY + symbolSize ~/ 6, white, strokeWidth);
  
  // Right curve of R
  for (double angle = -0.5; angle < 1.5; angle += 0.02) {
    final x = (centerX + symbolSize ~/ 4 + (symbolSize ~/ 6) * cos(angle)).round();
    final y = (centerY - symbolSize ~/ 6 + (symbolSize ~/ 6) * sin(angle)).round();
    if (x >= 0 && x < size && y >= 0 && y < size) {
      image.setPixel(x, y, white);
    }
  }
  
  // Diagonal leg of R
  drawLine(image, centerX, centerY + symbolSize ~/ 6, 
           centerX + symbolSize ~/ 3, centerY + symbolSize ~/ 2, white, strokeWidth);
  
  return image;
}

img.Image generateSplash(int width, int height) {
  final image = img.Image(width: width, height: height);
  
  // Deep blue gradient background
  for (int y = 0; y < height; y++) {
    final t = y / height;
    final r = (0x1A + (0x16 - 0x1A) * t).round();
    final g = (0x1A + (0x21 - 0x1A) * t).round();
    final b = (0x2E + (0x3E - 0x2E) * t).round();
    for (int x = 0; x < width; x++) {
      image.setPixel(x, y, img.ColorRgb8(r, g, b));
    }
  }
  
  // Draw â‚¹ symbol in center
  final centerX = width ~/ 2;
  final centerY = height ~/ 2 - 100;
  final symbolSize = 200;
  final strokeWidth = 10;
  final white = img.ColorRgb8(255, 255, 255);
  
  // Vertical stem
  drawLine(image, centerX - strokeWidth ~/ 2, centerY - symbolSize ~/ 2, 
           centerX - strokeWidth ~/ 2, centerY + symbolSize ~/ 2, white, strokeWidth);
  
  // Top horizontal bar
  drawLine(image, centerX - symbolSize ~/ 2, centerY - symbolSize ~/ 3, 
           centerX + symbolSize ~/ 3, centerY - symbolSize ~/ 3, white, strokeWidth);
  
  // Middle horizontal bar
  drawLine(image, centerX - symbolSize ~/ 2, centerY + symbolSize ~/ 6, 
           centerX + symbolSize ~/ 3, centerY + symbolSize ~/ 6, white, strokeWidth);
  
  // Right curve of R
  for (double angle = -0.5; angle < 1.5; angle += 0.02) {
    final x = (centerX + symbolSize ~/ 4 + (symbolSize ~/ 6) * cos(angle)).round();
    final y = (centerY - symbolSize ~/ 6 + (symbolSize ~/ 6) * sin(angle)).round();
    if (x >= 0 && x < width && y >= 0 && y < height) {
      image.setPixel(x, y, white);
    }
  }
  
  // Diagonal leg of R
  drawLine(image, centerX, centerY + symbolSize ~/ 6, 
           centerX + symbolSize ~/ 3, centerY + symbolSize ~/ 2, white, strokeWidth);
  
  // Draw "Arabinda Money" text below
  final textY = centerY + symbolSize ~/ 2 + 80;
  final text = "Arabinda Money";
  // Simple text rendering - draw placeholder rectangles for each character
  final charWidth = 35;
  final textWidth = text.length * charWidth;
  final textStartX = centerX - textWidth ~/ 2;
  
  for (int i = 0; i < text.length; i++) {
    final x = textStartX + i * charWidth;
    // Draw simple character blocks
    for (int dy = 0; dy < 40; dy++) {
      for (int dx = 5; dx < charWidth - 5; dx++) {
        final px = x + dx;
        final py = textY + dy;
        if (px >= 0 && px < width && py >= 0 && py < height) {
          // Light gray
          image.setPixel(px, py, img.ColorRgb8(180, 180, 180));
        }
      }
    }
  }
  
  return image;
}

void drawLine(img.Image image, int x0, int y0, int x1, int y1, img.Color color, int width) {
  final dx = (x1 - x0).abs();
  final dy = (y1 - y0).abs();
  final sx = x0 < x1 ? 1 : -1;
  final sy = y0 < y1 ? 1 : -1;
  int err = dx - dy;
  
  int x = x0;
  int y = y0;
  
  while (true) {
    // Draw with width
    for (int wx = -width ~/ 2; wx <= width ~/ 2; wx++) {
      for (int wy = -width ~/ 2; wy <= width ~/ 2; wy++) {
        final px = x + wx;
        final py = y + wy;
        if (px >= 0 && px < image.width && py >= 0 && py < image.height) {
          image.setPixel(px, py, color);
        }
      }
    }
    
    if (x == x1 && y == y1) break;
    
    final e2 = 2 * err;
    if (e2 > -dy) {
      err -= dy;
      x += sx;
    }
    if (e2 < dx) {
      err += dx;
      y += sy;
    }
  }
}
