import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/slide.dart';

/// What a scanned QR code contains.
class QrPayload {
  QrPayload(this.slide, this.cloudBase);

  /// Unsaved, image-less slide built from the info inside the code.
  final Slide slide;

  /// Address of the online library the slide was shared from (if any).
  final String? cloudBase;
}

/// QR payload = "MSL1:" + base64url(gzip(json)).
/// The code carries the slide's INFORMATION plus (optionally) the address of
/// your online library. A QR cannot hold an image, so on another phone the app
/// first tries to download image + info from the library by Image ID, and only
/// falls back to importing the info if the slide was never uploaded.
class SlideQr {
  static const prefix = 'MSL1:';
  static const _maxChars = 2200; // stay well inside QR v40 capacity

  static String encode(Slide s, {String? cloudBase}) {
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
        if (cloudBase != null && cloudBase.isNotEmpty) 'u': cloudBase,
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

  /// Returns null if [raw] isn't one of our codes.
  static QrPayload? parse(String raw) {
    if (!raw.startsWith(prefix)) return null;
    try {
      final bytes = gzip.decode(base64Url.decode(raw.substring(prefix.length)));
      final m = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      String s(String k) => (m[k] as String?) ?? '';
      final slide = Slide(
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
      final u = s('u');
      return QrPayload(slide, u.isEmpty ? null : u);
    } catch (_) {
      return null;
    }
  }

  /// Slide only (kept for older call sites).
  static Slide? decode(String raw) => parse(raw)?.slide;
}
