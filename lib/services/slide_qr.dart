import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/slide.dart';

/// QR payload = "MSL1:" + base64url(gzip(json)).
/// It carries the slide's INFORMATION only (not the image file): a QR code
/// holds at most ~3 KB. Scanning on the same phone opens the slide; scanning on
/// another phone imports the info. Sharing the image itself needs a backend
/// (see README) or the share button, which sends the image file.
class SlideQr {
  static const prefix = 'MSL1:';
  static const _maxChars = 2200; // stay well inside QR v40 capacity

  static String encode(Slide s) {
    String build(int descLimit) {
      final desc = s.description.length > descLimit
          ? s.description.substring(0, descLimit)
          : s.description;
      final m = {
        'i': s.imageId,
        'sy': s.systemName,
        'o': s.organName,
        'st': s.structure,
        'd': desc,
        'dx': s.diagnosis,
        'l': s.lightingLevel,
        'm': s.magnification,
        'lec': s.lecture,
      };
      return prefix + base64Url.encode(gzip.encode(utf8.encode(jsonEncode(m))));
    }

    var out = build(1 << 30);
    for (final limit in [600, 300, 100, 0]) {
      if (out.length <= _maxChars) break;
      out = build(limit);
    }
    return out;
  }

  /// Returns a new (unsaved, image-less) Slide, or null if [raw] isn't ours.
  static Slide? decode(String raw) {
    if (!raw.startsWith(prefix)) return null;
    try {
      final bytes = gzip.decode(base64Url.decode(raw.substring(prefix.length)));
      final m = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      String s(String k) => (m[k] as String?) ?? '';
      return Slide(
        id: const Uuid().v4(),
        imageId: s('i'),
        imagePath: '',
        systemName: s('sy'),
        organName: s('o'),
        structure: s('st'),
        description: s('d'),
        diagnosis: s('dx'),
        lecture: s('lec'),
        lightingLevel: (m['l'] as num?)?.toInt() ?? 50,
        magnification: s('m'),
      );
    } catch (_) {
      return null;
    }
  }
}
