import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'package:provider/provider.dart';

import '../models/slide.dart';
import '../services/settings.dart';
import '../services/slide_qr.dart';
import '../widgets/cloud_actions.dart';
import '../widgets/common.dart';

class QrScreen extends StatefulWidget {
  const QrScreen({super.key, required this.slide});
  final Slide slide;

  @override
  State<QrScreen> createState() => _QrScreenState();
}

class _QrScreenState extends State<QrScreen> {
  final _boundaryKey = GlobalKey();

  Future<void> _share() async {
    final s = widget.slide;
    try {
      final boundary = _boundaryKey.currentContext!.findRenderObject()
          as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final tmp = await getTemporaryDirectory();
      final qrFile = File(p.join(tmp.path, '${s.imageId}_qr.png'))
        ..writeAsBytesSync(data!.buffer.asUint8List());

      final files = <XFile>[XFile(qrFile.path)];
      if (s.imagePath.isNotEmpty && File(s.imagePath).existsSync()) {
        files.add(XFile(s.imagePath));
      }
      await Share.shareXFiles(files,
          text: 'شريحة ${s.imageId}'
              '${s.diagnosis.isEmpty ? '' : ' — ${s.diagnosis}'}');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّرت المشاركة: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.slide;
    final cs = Theme.of(context).colorScheme;
    final base = context.watch<AppSettings>().serverBase;
    return Scaffold(
      appBar: AppBar(title: const Text('رمز QR للشريحة')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: RepaintBoundary(
              key: _boundaryKey,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: cs.primary.withValues(alpha: 0.15),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    QrImageView(
                      data: SlideQr.encode(s, cloudBase: base),
                      size: 250,
                      backgroundColor: Colors.white,
                      errorCorrectionLevel: QrErrorCorrectLevel.L,
                    ),
                    const SizedBox(height: 10),
                    Text(s.imageId,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            color: Colors.black,
                            fontSize: 16,
                            fontWeight: FontWeight.w800)),
                    if (s.diagnosis.isNotEmpty)
                      Text(s.diagnosis,
                          style: const TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    base == null
                        ? 'عند المسح على هاتفك تُفتح الشريحة مباشرة، وعلى هاتف آخر تُستورد '
                            'معلوماتها فقط، لأن الصورة لا تتّسع في الرمز. لتنزيل الصورة أيضًا '
                            'أدخل عنوان الخادم في الإعدادات ثم ارفع الشريحة إلى السحابة.'
                        : 'ارفع الشريحة إلى السحابة ليتمكّن أي شخص لديه التطبيق من مسح '
                            'الرمز وتنزيل الصورة مع كل معلوماتها. إن لم تُرفع فسيحصل على '
                            'المعلومات فقط.',
                    style: const TextStyle(height: 1.6),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (base != null) ...[
            FilledButton.icon(
              onPressed: () => CloudActions.upload(context, s),
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('رفع إلى السحابة'),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            onPressed: _share,
            icon: const Icon(Icons.share),
            label: const Text('مشاركة الرمز والصورة'),
          ),
        ],
      ),
    );
  }
}
