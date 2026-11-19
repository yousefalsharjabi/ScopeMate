import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Runs in an isolate via compute(resizeJpegJob, [path, maxSide, quality]).
/// Downscales so the long side is at most [maxSide] px, applies the EXIF
/// rotation, and re-encodes as JPEG.
Uint8List resizeJpegJob(List<dynamic> args) {
  final path = args[0] as String;
  final maxSide = args[1] as int;
  final quality = args[2] as int;

  final decoded = img.decodeImage(File(path).readAsBytesSync());
  if (decoded == null) throw const FormatException('unreadable image');

  final upright = img.bakeOrientation(decoded);
  final longSide = upright.width > upright.height ? upright.width : upright.height;
  final resized = longSide <= maxSide
      ? upright
      : (upright.width >= upright.height
          ? img.copyResize(upright, width: maxSide)
          : img.copyResize(upright, height: maxSide));
  return Uint8List.fromList(img.encodeJpg(resized, quality: quality));
}
