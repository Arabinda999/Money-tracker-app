import 'dart:typed_data';
import 'package:image/image.dart' as img;

class ImageQualityReport {
  final bool isBlurry;
  final bool hasGlare;
  final bool isTooDark;
  final bool isLowResolution;
  final double blurScore;
  final double glareRatio;
  final double meanBrightness;
  final int width;
  final int height;
  final List<String> warnings;

  const ImageQualityReport({
    required this.isBlurry,
    required this.hasGlare,
    required this.isTooDark,
    required this.isLowResolution,
    required this.blurScore,
    required this.glareRatio,
    required this.meanBrightness,
    required this.width,
    required this.height,
    required this.warnings,
  });

  bool get hasIssues => isBlurry || hasGlare || isTooDark || isLowResolution;
}

/// Evaluates image quality (blur, glare, darkness, low-res) to give clear
/// user feedback before OCR extraction.
class ImageQualityChecker {
  const ImageQualityChecker();

  static ImageQualityReport analyzeBytes(Uint8List bytes) {
    final image = img.decodeImage(bytes);
    if (image == null) {
      return const ImageQualityReport(
        isBlurry: false,
        hasGlare: false,
        isTooDark: false,
        isLowResolution: false,
        blurScore: 0,
        glareRatio: 0,
        meanBrightness: 128,
        width: 0,
        height: 0,
        warnings: ['Could not decode image.'],
      );
    }

    final width = image.width;
    final height = image.height;
    final isLowRes = width < 600 || height < 600;

    // Downsample for fast pixel iteration if large
    final sampleImg = (width > 800 || height > 800)
        ? img.copyResize(image, width: 400)
        : image;

    var totalLuminance = 0.0;
    var glarePixels = 0;
    final totalPixels = sampleImg.width * sampleImg.height;

    // Evaluate brightness & glare
    for (var y = 0; y < sampleImg.height; y++) {
      for (var x = 0; x < sampleImg.width; x++) {
        final pixel = sampleImg.getPixel(x, y);
        final r = pixel.r;
        final g = pixel.g;
        final b = pixel.b;
        final lum = 0.299 * r + 0.587 * g + 0.114 * b;
        totalLuminance += lum;

        if (r > 250 && g > 250 && b > 250) {
          glarePixels++;
        }
      }
    }

    final meanBrightness = totalPixels > 0 ? totalLuminance / totalPixels : 128.0;
    final glareRatio = totalPixels > 0 ? glarePixels / totalPixels : 0.0;

    // Variance of Laplacian approximation for blur detection on grayscale sample
    final grayscale = img.grayscale(sampleImg);
    var laplacianSum = 0.0;
    var laplacianCount = 0;

    for (var y = 1; y < grayscale.height - 1; y++) {
      for (var x = 1; x < grayscale.width - 1; x++) {
        final center = grayscale.getPixel(x, y).r;
        final top = grayscale.getPixel(x, y - 1).r;
        final bottom = grayscale.getPixel(x, y + 1).r;
        final left = grayscale.getPixel(x - 1, y).r;
        final right = grayscale.getPixel(x + 1, y).r;

        final lap = (4 * center - top - bottom - left - right).abs();
        laplacianSum += lap;
        laplacianCount++;
      }
    }

    final blurScore = laplacianCount > 0 ? laplacianSum / laplacianCount : 100.0;

    final isBlurry = blurScore < 4.5;
    final hasGlare = glareRatio > 0.12;
    final isTooDark = meanBrightness < 45.0;

    final warnings = <String>[];
    if (isBlurry) {
      warnings.add('Image is too blurry. Hold the phone steady and tap to focus.');
    }
    if (hasGlare) {
      warnings.add('High glare detected. Tilt away from bright direct light.');
    }
    if (isTooDark) {
      warnings.add('Image is too dark. Increase room light or enable flash.');
    }
    if (isLowRes) {
      warnings.add('Low resolution photo. Move closer or scan at higher quality.');
    }

    return ImageQualityReport(
      isBlurry: isBlurry,
      hasGlare: hasGlare,
      isTooDark: isTooDark,
      isLowResolution: isLowRes,
      blurScore: blurScore,
      glareRatio: glareRatio,
      meanBrightness: meanBrightness,
      width: width,
      height: height,
      warnings: warnings,
    );
  }
}
