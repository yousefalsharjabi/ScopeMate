import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/slide.dart';
import '../models/taxonomy.dart';
import '../services/ai_service.dart';
import '../services/settings.dart';
import '../services/slide_store.dart';
import '../widgets/cloud_actions.dart';
import '../widgets/common.dart';
import '../widgets/slide_image.dart';
import 'qr_screen.dart';
import 'slide_form_screen.dart';

class SlideDetailScreen extends StatefulWidget {
  const SlideDetailScreen({super.key, required this.slideId});
  final String slideId;

  @override
  State<SlideDetailScreen> createState() => _SlideDetailScreenState();
}

class _SlideDetailScreenState extends State<SlideDetailScreen> {
  bool _busy = false;

  String _s(dynamic v) => v is String ? v.trim() : '';
  List<String> _l(dynamic v) => v is List
      ? v.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
      : <String>[];

  Future<void> _analyze(Slide slide) async {
    final settings = context.read<AppSettings>();
    final store = context.read<SlideStore>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final result = await AiService.analyze(
        endpoint: settings.aiEndpoint,
        token: settings.aiToken,
        slide: slide,
        mode: settings.userMode,
      );
      slide.aiResult = jsonEncode(result);
      await store.save(slide);
    } on AiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('تعذّر الاتصال بخادم الذكاء الاصطناعي: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete(Slide slide) async {
    final store = context.read<SlideStore>();
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الشريحة؟'),
        content: Text('سيتم حذف ${slide.imageId} وصورتها نهائيًا.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) {
      await store.delete(slide);
      nav.pop();
    }
  }

  void _openViewer(Slide slide) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(slide.imageId, textDirection: TextDirection.ltr),
          ),
          body: InteractiveViewer(
            maxScale: 8,
            child: Center(child: Image.file(File(slide.imagePath))),
          ),
        ),
      ),
    );
  }

  String _fmt(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = day.difference(today).inDays;
    if (diff <= 0) return 'اليوم';
    if (diff == 1) return 'غدًا';
    return 'بعد $diff أيام';
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SlideStore>();
    final settings = context.watch<AppSettings>();
    final slide = store.byId(widget.slideId);
    if (slide == null) {
      return const Scaffold(body: Center(child: Text('الشريحة غير موجودة')));
    }
    final t = Theme.of(context).textTheme;
    final hasImage = slide.imagePath.isNotEmpty;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: 300,
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: Text(slide.imageId, textDirection: TextDirection.ltr),
            actions: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.cloud_outlined),
                tooltip: 'السحابة',
                onSelected: (v) {
                  if (v == 'up') {
                    CloudActions.upload(context, slide);
                  } else {
                    CloudActions.remove(context, slide);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'up',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.cloud_upload_outlined),
                      title: Text('رفع إلى السحابة'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'del',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.cloud_off_outlined),
                      title: Text('حذف من السحابة'),
                    ),
                  ),
                ],
              ),
              IconButton(
                icon: const Icon(Icons.qr_code_2),
                tooltip: 'رمز QR',
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => QrScreen(slide: slide))),
              ),
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'تعديل',
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SlideFormScreen(slide: slide))),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'حذف',
                onPressed: () => _confirmDelete(slide),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: GestureDetector(
                onTap: hasImage ? () => _openViewer(slide) : null,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(
                      color: Colors.black,
                      child: SlideImage(slide.imagePath, fit: BoxFit.cover),
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x99000000),
                            Color(0x00000000),
                            Color(0x00000000),
                            Color(0x66000000),
                          ],
                          stops: [0, 0.3, 0.7, 1],
                        ),
                      ),
                    ),
                    if (hasImage)
                      const PositionedDirectional(
                        bottom: 12,
                        end: 12,
                        child: Pill('اضغط للتكبير',
                            icon: Icons.zoom_in,
                            color: Color(0xCC000000),
                            onColor: Colors.white),
                      ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slide.diagnosis.isEmpty ? 'بدون تشخيص مُدخل' : slide.diagnosis,
                    style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (slide.magnification.isNotEmpty)
                        Pill('التكبير ${slide.magnification}',
                            icon: Icons.zoom_in_map),
                      Pill('الإضاءة ${slide.lightingLevel}%',
                          icon: Icons.light_mode_outlined),
                      if (slide.inMemory)
                        Pill('في الذاكرة',
                            icon: Icons.psychology,
                            color: Colors.amber.shade100,
                            onColor: Colors.brown.shade800),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _infoCard(slide),
                  const SizedBox(height: 12),
                  _memoryCard(slide, store),
                  const SizedBox(height: 12),
                  _studyCard(slide, settings.userMode),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoCard(Slide s) {
    final rows = <(String, String, bool)>[
      ('رقم الصورة', s.imageId, true),
      ('الجهاز', displaySystem(s.systemName), false),
      ('العضو', s.organName, false),
      ('التركيب', s.structure, false),
      ('المحاضرة', s.lecture, false),
      ('الوصف', s.description, false),
    ].where((r) => r.$2.isNotEmpty).toList();
    final cs = Theme.of(context).colorScheme;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('معلومات الشريحة', icon: Icons.info_outline),
          const SizedBox(height: 8),
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.5)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 92,
                    child: Text(rows[i].$1,
                        style: TextStyle(color: cs.outline, fontSize: 13)),
                  ),
                  Expanded(
                    child: Text(rows[i].$2,
                        textDirection:
                            rows[i].$3 ? TextDirection.ltr : null,
                        textAlign: rows[i].$3 ? TextAlign.end : null,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _memoryCard(Slide slide, SlideStore store) {
    final cs = Theme.of(context).colorScheme;
    return AppCard(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.amber.shade100,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.psychology, color: Colors.brown.shade700),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الذاكرة والاختبارات',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  slide.inMemory && slide.nextReview != null
                      ? 'المراجعة القادمة: ${_fmt(slide.nextReview!)}'
                      : 'أضِف الشريحة لتحصل على أسئلة وتذكيرات',
                  style: TextStyle(color: cs.outline, fontSize: 12),
                ),
              ],
            ),
          ),
          Switch(
            value: slide.inMemory,
            onChanged: (v) => store.setInMemory(slide, v),
          ),
        ],
      ),
    );
  }

  Widget _studyCard(Slide slide, UserMode mode) {
    final ai = slide.ai;
    final cs = Theme.of(context).colorScheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle(
            'التعرّف بالذكاء الاصطناعي',
            icon: Icons.auto_awesome,
            trailing: Pill(
              mode == UserMode.student ? 'عرض الطالب' : 'عرض الطبيب المقيم',
              icon: mode == UserMode.student
                  ? Icons.school_outlined
                  : Icons.local_hospital_outlined,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.tertiaryContainer.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: cs.tertiary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'أداة مساعدة للدراسة وليست تشخيصًا سريريًا. تحقّق دائمًا من الأطلس أو من مدرّسك.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (ai == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('لم يتم تحليل هذه الشريحة بعد.'),
            )
          else
            ..._aiBody(ai, mode),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _analyze(slide),
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.biotech),
              label: Text(_busy
                  ? 'جارٍ التحليل…'
                  : (ai == null ? 'تحليل الشريحة' : 'إعادة التحليل')),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _aiBody(Map<String, dynamic> ai, UserMode mode) {
    final out = <Widget>[];
    final cs = Theme.of(context).colorScheme;

    void section(String title, List<String> items,
        {IconData icon = Icons.check_circle_outline, Color? color}) {
      if (items.isEmpty) return;
      out.add(Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(title,
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: cs.primary,
                fontSize: 14)),
      ));
      for (final i in items) {
        out.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Icon(icon, size: 16, color: color ?? cs.primary),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(i)),
            ],
          ),
        ));
      }
    }

    void highlight(String title, String text, {Widget? trailing}) {
      out.add(Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 13)),
              ),
              if (trailing != null) trailing,
            ]),
            const SizedBox(height: 4),
            Text(text),
          ],
        ),
      ));
    }

    const confidenceAr = {
      'low': 'ثقة منخفضة',
      'moderate': 'ثقة متوسطة',
      'high': 'ثقة عالية',
    };

    final tissue = _s(ai['tissue']);
    final suggested = _s(ai['suggested_diagnosis']);
    final conf = confidenceAr[_s(ai['confidence']).toLowerCase()];
    if (tissue.isNotEmpty) highlight('النسيج / العضو', tissue);
    section('التراكيب الظاهرة', _l(ai['structures']),
        icon: Icons.circle, color: cs.tertiary);
    if (suggested.isNotEmpty) {
      highlight('التشخيص المقترح', suggested,
          trailing: conf == null ? null : Pill(conf));
    }

    if (mode == UserMode.student) {
      final st = ai['student'] is Map ? ai['student'] as Map : const {};
      final summary = _s(st['summary']);
      if (summary.isNotEmpty) highlight('الخلاصة', summary);
      section('أهم النقاط', _l(st['key_points']));
      section('نقاط الامتحان', _l(st['exam_points']),
          icon: Icons.star_rounded, color: Colors.amber.shade700);
    } else {
      final r = ai['resident'] is Map ? ai['resident'] as Map : const {};
      section('الخصائص المجهرية', _l(r['microscopic_features']));
      final diffs = r['differentials'] is List
          ? (r['differentials'] as List).map((d) {
              if (d is Map) {
                final n = _s(d['name']);
                final x = _s(d['distinguishing']);
                return x.isEmpty ? n : '$n — $x';
              }
              return d.toString();
            }).where((e) => e.isNotEmpty).toList()
          : <String>[];
      section('التشخيص التفريقي', diffs, icon: Icons.compare_arrows);
      section('المضاعفات', _l(r['complications']),
          icon: Icons.warning_amber_rounded, color: cs.error);
      final sev = _s(r['severity']);
      if (sev.isNotEmpty) highlight('الخطورة والإنذار', sev);
    }
    return out;
  }
}
