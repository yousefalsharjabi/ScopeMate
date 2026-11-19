import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/slide.dart';
import '../models/taxonomy.dart';
import '../services/settings.dart';
import '../services/slide_qr.dart';
import '../services/slide_store.dart';
import '../widgets/cloud_actions.dart';
import '../widgets/common.dart';
import '../widgets/slide_image.dart';
import 'scanner_screen.dart';
import 'slide_detail_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _open(Slide s) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SlideDetailScreen(slideId: s.id)),
      );

  Future<void> _scan() async {
    final raw = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (raw == null || !mounted) return;

    final payload = SlideQr.parse(raw);
    if (payload == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هذا ليس رمز QR تابعًا للتطبيق')));
      return;
    }
    final incoming = payload.slide;
    final store = context.read<SlideStore>();
    final local = store.byImageId(incoming.imageId);
    if (local != null) {
      setState(() => _ctrl.text = local.imageId);
      _open(local);
      return;
    }

    // Not in the library yet: try the online library first (image + info).
    // An address that comes from a scanned code must be HTTPS.
    var qrBase = payload.cloudBase == null ? null : serverBaseOf(payload.cloudBase!);
    if (qrBase != null && !qrBase.startsWith('https://')) qrBase = null;
    final base = qrBase ?? context.read<AppSettings>().serverBase;

    String? cloudError;
    if (base != null) {
      final (slide, err) = await CloudActions.download(context,
          base: base, imageId: incoming.imageId);
      if (!mounted) return;
      if (slide != null) {
        setState(() => _ctrl.text = slide.imageId);
        _open(slide);
        return;
      }
      cloudError = err?.message;
    }

    // Fallback: import the information carried inside the code.
    final import = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('استيراد ${incoming.imageId}؟'),
        content: Text(
          '${cloudError == null ? '' : 'تعذّر تنزيل الصورة من السحابة: $cloudError\n\n'}'
          'هذه الشريحة غير موجودة في مكتبتك.\n\n'
          '${incoming.diagnosis.isEmpty ? '' : 'التشخيص: ${incoming.diagnosis}\n'}'
          '${incoming.organName.isEmpty ? '' : 'العضو: ${incoming.organName}\n'}'
          '\nسيتم استيراد المعلومات فقط بدون الصورة.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('استيراد المعلومات')),
        ],
      ),
    );
    if (import == true) {
      await store.save(incoming);
      if (!mounted) return;
      setState(() => _ctrl.text = incoming.imageId);
      _open(incoming);
    }
  }

  /// Looks the Image ID up in the online library and adds the slide locally.
  Future<void> _downloadById(String base, String imageId) async {
    final (slide, err) =
        await CloudActions.download(context, base: base, imageId: imageId);
    if (!mounted) return;
    if (slide != null) {
      _open(slide);
    } else if (err != null) {
      CloudActions.snack(context, err.message);
    }
  }

  Widget _cloudCard(String base, String query) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: AppCard(
        color: cs.primaryContainer.withValues(alpha: 0.5),
        onTap: () => _downloadById(base, query),
        child: Row(
          children: [
            Icon(Icons.cloud_download_outlined, color: cs.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('تنزيل من المكتبة السحابية',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  Text(
                    'يبحث في السحابة برقم الصورة (Image ID): $query',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left),
          ],
        ),
      ),
    );
  }

  /// Most frequent diagnoses/organs in the library, as one-tap suggestions.
  List<String> _suggestions(List<Slide> all) {
    final counts = <String, int>{};
    for (final s in all) {
      for (final v in [s.diagnosis, s.organName]) {
        final t = v.trim();
        if (t.isNotEmpty) counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    final keys = counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return keys.take(10).toList();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SlideStore>();
    final base = context.watch<AppSettings>().serverBase;
    final query = _ctrl.text.trim();
    final matches = store.search(query);
    final related = store.related(matches);
    final t = Theme.of(context).textTheme;

    Widget body;
    if (query.isEmpty) {
      final sug = _suggestions(store.slides);
      body = sug.isEmpty
          ? const EmptyState(
              icon: Icons.manage_search,
              title: 'ابحث في مكتبتك',
              message:
                  'بعد إضافة شرائح ستجد هنا بحثًا سريعًا بالمرض أو التشخيص أو رقم الصورة أو رمز QR.',
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('اقتراحات من مكتبتك',
                    style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in sug)
                      ActionChip(
                        label: Text(s),
                        onPressed: () => setState(() => _ctrl.text = s),
                      ),
                  ],
                ),
              ],
            );
    } else if (matches.isEmpty) {
      body = EmptyState(
        icon: Icons.search_off,
        title: 'لا توجد نتائج في مكتبتك',
        message: base == null
            ? 'جرّب كلمة أخرى، أو ابحث برقم الصورة (Image ID).'
            : 'جرّب كلمة أخرى. وإن كانت الشريحة مرفوعة في السحابة فاكتب رقمها '
                '(Image ID) كاملًا ثم اضغط تنزيل.',
        action: base == null
            ? null
            : FilledButton.icon(
                onPressed: () => _downloadById(base, query),
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('تنزيل من السحابة'),
              ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (base != null) _cloudCard(base, query),
          _header('النتائج (${matches.length})'),
          for (final s in matches) _tile(s),
          if (related.isNotEmpty) ...[
            _header('شرائح ذات صلة (${related.length})'),
            for (final s in related) _tile(s),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('البحث المتقدم')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: fieldDecoration(
                      context,
                      'ابحث بالمرض أو التشخيص أو Image ID',
                      icon: Icons.search,
                      suffix: _ctrl.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(_ctrl.clear),
                            ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  onPressed: _scan,
                  tooltip: 'مسح رمز QR',
                  iconSize: 26,
                  padding: const EdgeInsets.all(14),
                  icon: const Icon(Icons.qr_code_scanner),
                ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _tile(Slide s) {
    final sub = <String>[
      if (s.organName.isNotEmpty) s.organName,
      if (s.systemName.isNotEmpty) displaySystem(s.systemName),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(10),
        onTap: () => _open(s),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 68,
                height: 68,
                child: SlideImage(s.imagePath, cacheWidth: 240),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.diagnosis.isEmpty ? 'بدون تشخيص' : s.diagnosis,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(s.imageId,
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline)),
                  if (sub.isNotEmpty)
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            if (s.inMemory)
              const Icon(Icons.psychology, color: Colors.amber, size: 20),
            const Icon(Icons.chevron_left),
          ],
        ),
      ),
    );
  }
}
