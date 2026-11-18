import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../models/slide.dart';
import 'settings.dart';

class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sends the slide image to YOUR backend (see backend/server.js), which holds
/// the model API key. Never put an API key inside the app binary.
///
/// Expected response JSON:
/// {
///   "tissue": "", "structures": [], "suggested_diagnosis": "", "confidence": "low|moderate|high",
///   "student":  {"summary": "", "key_points": [], "exam_points": []},
///   "resident": {"microscopic_features": [], "differentials": [{"name":"","distinguishing":""}],
///                "complications": [], "severity": ""}
/// }
class AiService {
  static Future<Map<String, dynamic>> analyze({
    required String endpoint,
    required String token,
    required Slide slide,
    required UserMode mode,
  }) async {
    if (endpoint.trim().isEmpty) {
      throw AiException('أدخل عنوان خادم الذكاء الاصطناعي في الإعدادات أولًا.');
    }
    if (slide.imagePath.isEmpty || !File(slide.imagePath).existsSync()) {
      throw AiException('لا توجد صورة لهذه الشريحة ليتم تحليلها.');
    }

    final jpg = await compute(_prepare, slide.imagePath);
    final res = await http
        .post(
          Uri.parse(endpoint.trim()),
          headers: {
            'Content-Type': 'application/json',
            if (token.isNotEmpty) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'image_base64': base64Encode(jpg),
            'media_type': 'image/jpeg',
            'mode': mode.name,
            'context': {
              'system': slide.systemName,
              'organ': slide.organName,
              'structure': slide.structure,
              'magnification': slide.magnification,
              'user_diagnosis': slide.diagnosis,
            },
          }),
        )
        .timeout(const Duration(seconds: 90));

    if (res.statusCode != 200) {
      throw AiException('أعاد الخادم الخطأ ${res.statusCode}.');
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map<String, dynamic>) {
      throw AiException('رد غير متوقع من خادم الذكاء الاصطناعي.');
    }
    return body;
  }
}

/// Runs in an isolate: downscale to max 1280px and re-encode as JPEG.
Uint8List _prepare(String path) {
  final decoded = img.decodeImage(File(path).readAsBytesSync());
  if (decoded == null) throw AiException('تعذّرت قراءة الصورة.');
  final resized =
      decoded.width > 1280 ? img.copyResize(decoded, width: 1280) : decoded;
  return Uint8List.fromList(img.encodeJpg(resized, quality: 85));
}
