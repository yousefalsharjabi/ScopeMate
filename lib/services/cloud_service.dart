import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../models/slide.dart';
import 'image_utils.dart';

class CloudException implements Exception {
  CloudException(this.message, {this.status});
  final String message;
  final int? status;

  bool get notFound => status == 404;
  bool get alreadyExists => status == 409;
  bool get wrongPassword => status == 401;

  @override
  String toString() => message;
}

/// A slide fetched from the online library: its info plus the image bytes.
class CloudSlide {
  CloudSlide(this.slide, this.imageBytes);
  final Slide slide;
  final Uint8List imageBytes;
}

/// Online library on your Cloudflare Worker (see backend/worker.js).
/// Upload / delete need the upload password; download is open to every app user.
class CloudService {
  static Uri _uri(String base, String imageId) =>
      Uri.parse('$base/slides/${Uri.encodeComponent(imageId.trim())}');

  static Future<http.Response> _run(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw CloudException('انتهت مهلة الاتصال. تأكد من الإنترنت وحاول مرة أخرى.');
    } on IOException {
      throw CloudException('تعذّر الاتصال بالخادم. تحقق من الإنترنت ومن عنوان الخادم.');
    }
  }

  static String _errorText(http.Response r) {
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes));
      if (j is Map && j['error'] is String) return j['error'] as String;
    } catch (_) {}
    return '';
  }

  static CloudException _fail(http.Response r) {
    final code = r.statusCode;
    final err = _errorText(r);
    switch (code) {
      case 400:
        if (err.contains('id format')) {
          return CloudException(
              'صيغة رقم الصورة غير مدعومة للرفع. أعد تشغيل التطبيق ليُحدَّث الرقم تلقائيًا ثم حاول مجددًا.',
              status: code);
        }
        break;
      case 401:
        return CloudException('كلمة المرور غير صحيحة.', status: code);
      case 404:
        return CloudException('لم يتم العثور على هذه الشريحة في السحابة.',
            status: code);
      case 409:
        return CloudException('رقم الصورة موجود مسبقًا في السحابة.', status: code);
      case 413:
        return CloudException('الصورة كبيرة جدًا.', status: code);
      case 500:
        if (err.contains('KV binding')) {
          return CloudException(
              'لم يتم ربط تخزين KV بالخادم بعد. راجع خطوات الإعداد.',
              status: code);
        }
        if (err.contains('UPLOAD_PASSWORD')) {
          return CloudException('لم تُضبط كلمة مرور الرفع على الخادم بعد.',
              status: code);
        }
    }
    return CloudException('أعاد الخادم الخطأ $code.', status: code);
  }

  /// Uploads the slide's image and info. Throws [CloudException].
  /// With [overwrite] false and an existing Image ID, throws alreadyExists.
  static Future<void> upload({
    required String base,
    required String password,
    required Slide slide,
    bool overwrite = false,
  }) async {
    if (slide.imagePath.isEmpty || !File(slide.imagePath).existsSync()) {
      throw CloudException('هذه الشريحة لا تملك صورة ليتم رفعها.');
    }
    Uint8List bytes;
    try {
      bytes = await compute(resizeJpegJob, [slide.imagePath, 1600, 85]);
    } catch (_) {
      throw CloudException('تعذّرت قراءة الصورة.');
    }

    final res = await _run(() => http.put(
          _uri(base, slide.imageId),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'password': password,
            'overwrite': overwrite,
            'image_base64': base64Encode(bytes),
            'meta': {
              'system_name': slide.systemName,
              'organ_name': slide.organName,
              'structure': slide.structure,
              'description': slide.description,
              'diagnosis': slide.diagnosis,
              'lecture': slide.lecture,
              'magnification': slide.magnification,
              'lighting_level': slide.lightingLevel,
            },
          }),
        ));
    if (res.statusCode != 200) throw _fail(res);
  }

  /// Downloads a slide by Image ID. Throws [CloudException].
  static Future<CloudSlide> download({
    required String base,
    required String imageId,
  }) async {
    if (imageId.trim().isEmpty) {
      throw CloudException('اكتب رقم الصورة (Image ID) أولًا.');
    }
    final res = await _run(() => http.get(_uri(base, imageId)));
    if (res.statusCode != 200) throw _fail(res);

    try {
      final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final meta = (j['meta'] as Map?)?.cast<String, dynamic>() ?? {};
      String m(String k) => (meta[k] as String?) ?? '';
      final bytes = base64Decode(j['image_base64'] as String);
      final slide = Slide(
        id: const Uuid().v4(),
        imageId: (j['image_id'] as String?) ?? imageId.trim(),
        imagePath: '',
        systemName: m('system_name'),
        organName: m('organ_name'),
        structure: m('structure'),
        description: m('description'),
        diagnosis: m('diagnosis'),
        lecture: m('lecture'),
        magnification: m('magnification'),
        lightingLevel: (meta['lighting_level'] as num?)?.toInt() ?? 50,
      );
      return CloudSlide(slide, bytes);
    } catch (_) {
      throw CloudException('رد غير متوقع من الخادم.');
    }
  }

  /// Removes the slide from the online library. Throws [CloudException].
  static Future<void> remove({
    required String base,
    required String password,
    required String imageId,
  }) async {
    final res = await _run(() => http.delete(
          _uri(base, imageId),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'password': password}),
        ));
    if (res.statusCode != 200) throw _fail(res);
  }
}
