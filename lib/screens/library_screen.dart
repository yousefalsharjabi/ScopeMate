import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/slide.dart';
import '../models/taxonomy.dart';
import '../services/slide_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/slide_image.dart';
import 'capture_screen.dart';
import 'slide_detail_screen.dart';

enum GroupBy { system, organ, diagnosis, lecture }

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  GroupBy _group = GroupBy.system;

  static const _unspecified = 'غير محدد';
  static const _labels = <GroupBy, (String, IconData)>{
    GroupBy.system: ('الجهاز', Icons.account_tree_outlined),
    GroupBy.organ: ('العضو', Icons.favorite_border),
    GroupBy.diagnosis: ('المرض', Icons.coronavirus_outlined),
    GroupBy.lecture: ('المحاضرة', Icons.menu_book_outlined),
  };

  String _key(Slide s) {
    final v = switch (_group) {
      GroupBy.system => s.systemName,
      GroupBy.organ => s.organName,
      GroupBy.diagnosis => s.diagnosis,
      GroupBy.lecture => s.lecture,
    };
    return v.trim().isEmpty ? _unspecified : v.trim();
  }

  @override
  Widget build(BuildContext context) {
    final store = context.watch<SlideStore>();
    final slides = store.slides;

    final groups = <String, List<Slide>>{};
    for (final s in slides) {
      groups.putIfAbsent(_key(s), () => []).add(s);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) {
        if (a == _unspecified) return 1;
        if (b == _unspecified) return -1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _Header(
              total: slides.length,
              memory: store.memorySlides.length,
              due: store.dueSlides.length,
            ),
          ),
          if (slides.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.photo_camera_outlined,
                title: 'مكتبتك فارغة',
                message:
                    'ثبّت هاتفك على المجهر والتقط أول شريحة لك، وسيُحفظ كل شيء هنا منظّمًا.',
                action: FilledButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const CaptureScreen()),
                  ),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('التقاط شريحة'),
                ),
              ),
            )
          else ...[
            SliverToBoxAdapter(child: _groupChips()),
            for (final k in keys) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _group == GroupBy.system ? displaySystem(k) : k,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      Pill('${groups[k]!.length}'),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.95,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (c, i) => _card(groups[k]![i]),
                    childCount: groups[k]!.length,
                  ),
                ),
              ),
            ],
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ],
      ),
    );
  }

  Widget _groupChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Row(
        children: [
          for (final e in _labels.entries)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                avatar: Icon(e.value.$2, size: 18),
                label: Text(e.value.$1),
                selected: _group == e.key,
                onSelected: (_) => setState(() => _group = e.key),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(Slide s) {
    final title = s.diagnosis.isNotEmpty
        ? s.diagnosis
        : (s.organName.isNotEmpty ? s.organName : 'بدون تشخيص');
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        fit: StackFit.expand,
        children: [
          SlideImage(s.imagePath, cacheWidth: 500),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0x00000000), Color(0xCC000000)],
                stops: [0, 0.45, 1],
              ),
            ),
          ),
          PositionedDirectional(
            start: 10,
            end: 10,
            bottom: 8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13)),
                Text(s.imageId,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 11)),
              ],
            ),
          ),
          if (s.inMemory)
            PositionedDirectional(
              top: 8,
              start: 8,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: const BoxDecoration(
                    color: Color(0xCC000000), shape: BoxShape.circle),
                child: const Icon(Icons.psychology,
                    size: 16, color: Colors.amberAccent),
              ),
            ),
          if (s.magnification.isNotEmpty)
            PositionedDirectional(
              top: 8,
              end: 8,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: const Color(0xCC000000),
                    borderRadius: BorderRadius.circular(12)),
                child: Text(s.magnification,
                    style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => SlideDetailScreen(slideId: s.id)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.total, required this.memory, required this.due});
  final int total, memory, due;

  Widget _stat(String value, String label, IconData icon) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: Colors.white70),
              const SizedBox(height: 6),
              Text(value,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800)),
              Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
      padding: EdgeInsets.fromLTRB(
          20, MediaQuery.of(context).padding.top + 12, 20, 22),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.hematoxylin, AppColors.hematoxylinDark],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Material(
            color: Colors.white.withValues(alpha: 0.12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                Clipboard.setData(const ClipboardData(text: '773095002'));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم نسخ الرقم 773095002'),
                    duration: Duration(seconds: 2),
                  ),
                );
              },
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  children: [
                    const Icon(
                      Icons.code_rounded,
                      size: 16,
                      color: Color(0xFFFF9DB9),
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'تطوير يوسف الشرجبي',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.phone_outlined,
                      size: 14,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      '773095002',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.25),
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: Image.asset(
                  'assets/images/app_icon.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.biotech, color: Colors.white),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('مكتبتي',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800)),
                    Text('شرائحك المجهرية منظّمة في مكان واحد',
                        style: TextStyle(color: Colors.white70, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _stat('$total', 'شريحة', Icons.collections),
              const SizedBox(width: 10),
              _stat('$memory', 'في الذاكرة', Icons.psychology),
              const SizedBox(width: 10),
              _stat('$due', 'للمراجعة', Icons.notifications_active_outlined),
            ],
          ),
        ],
      ),
    ),
    );
  }
}
