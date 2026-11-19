import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/slide.dart';
import 'image_utils.dart';
import 'server_url.dart';
import 'settings.dart';

class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sends the slide image to YOUR server (backend/worker.js), which holds the
/// model API key. Never put an API key inside the app binary.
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
    // The Settings field accepts the bare server address or one ending in /analyze.
    final base = serverBase(endpoint);
    if (base == null) {
      throw AiException('أدخل عنوان الخادم في الإعدادات أولًا.');
    }
    if (slide.imagePath.isEmpty || !File(slide.imagePath).existsSync()) {
      throw AiException('لا توجد صورة لهذه الشريحة ليتم تحليلها.');
    }

    Uint8List jpg;
    try {
      jpg = await compute(resizeJpegJob, [slide.imagePath, 1024, 80]);
    } catch (_) {
      throw AiException('تعذّرت قراءة الصورة.');
    }

    http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('$base/analyze'),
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
    } on TimeoutException {
      throw AiException('انتهت مهلة الاتصال بالخادم. حاول مرة أخرى.');
    } on IOException {
      throw AiException('تعذّر الاتصال بالخادم. تحقق من الإنترنت ومن العنوان.');
    }

    if (res.statusCode == 401) {
      throw AiException('رمز الوصول غير صحيح. تحقق منه في الإعدادات.');
    }
    if (res.statusCode == 429) {
      throw AiException(
          'تم تجاوز حد الاستخدام حاليًا (المجاني أو حد الطلبات). انتظر بضع دقائق وحاول مرة أخرى.');
    }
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
