import 'package:camera/camera.dart';

class FrameStats {
  const FrameStats(this.sharpness, this.brightness);

  /// Variance of the Laplacian on the centre of the frame (higher = sharper).
  final double sharpness;

  /// Mean luminance 0-255.
  final double brightness;
}

/// Cheap per-frame focus and lighting measurement on the luma channel.
/// Samples every [step]-th pixel of the central 60% to stay fast on the UI isolate.
class ImageQuality {
  static FrameStats analyze(CameraImage img) {
    final plane = img.planes[0];
    final bytes = plane.bytes;
    final stride = plane.bytesPerRow;
    final isBgra = img.format.group == ImageFormatGroup.bgra8888;
    final w = img.width;
    final h = img.height;
    const step = 5;

    final x0 = (w * 0.2).toInt() + step;
    final x1 = (w * 0.8).toInt() - step;
    final y0 = (h * 0.2).toInt() + step;
    final y1 = (h * 0.8).toInt() - step;

    int lum(int x, int y) {
      if (!isBgra) return bytes[y * stride + x];
      final i = y * stride + x * 4;
      return (bytes[i + 2] * 299 + bytes[i + 1] * 587 + bytes[i] * 114) ~/ 1000;
    }

    double sum = 0, sumSq = 0, bright = 0;
    var n = 0;
    for (var y = y0; y < y1; y += step) {
      for (var x = x0; x < x1; x += step) {
        final c = lum(x, y);
        final lap = 4 * c -
            lum(x - step, y) -
            lum(x + step, y) -
            lum(x, y - step) -
            lum(x, y + step);
        sum += lap;
        sumSq += lap * lap;
        bright += c;
        n++;
      }
    }
    if (n == 0) return const FrameStats(0, 0);
    final mean = sum / n;
    return FrameStats(sumSq / n - mean * mean, bright / n);
  }
}
