import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/slide.dart';
import '../models/taxonomy.dart';
import '../services/slide_store.dart';
import '../widgets/common.dart';
import '../widgets/slide_image.dart';

/// Create (from a fresh capture) or edit the metadata of a slide.
class SlideFormScreen extends StatefulWidget {
  const SlideFormScreen({
    super.key,
    this.imagePath,
    this.lightingLevel = 50,
    this.slide,
  }) : assert(imagePath != null || slide != null);

  final String? imagePath;
  final int lightingLevel;
  final Slide? slide;

  @override
  State<SlideFormScreen> createState() => _SlideFormScreenState();
}

class _SlideFormScreenState extends State<SlideFormScreen> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _imageId,
      _system,
      _organ,
      _structure,
      _diagnosis,
      _lecture,
      _mag,
      _desc;
  late double _lighting;
  late bool _inMemory;
  bool _saving = false;

  Slide? get _existing => widget.slide;

  @override
  void initState() {
    super.initState();
    final s = _existing;
    final store = context.read<SlideStore>();
    _imageId = TextEditingController(text: s?.imageId ?? store.nextImageId());
    _system = TextEditingController(text: s?.systemName ?? '');
    _organ = TextEditingController(text: s?.organName ?? '');
    _structure = TextEditingController(text: s?.structure ?? '');
    _diagnosis = TextEditingController(text: s?.diagnosis ?? '');
    _lecture = TextEditingController(text: s?.lecture ?? '');
    _mag = TextEditingController(text: s?.magnification ?? '');
    _desc = TextEditingController(text: s?.description ?? '');
    _lighting = (s?.lightingLevel ?? widget.lightingLevel).toDouble();
    _inMemory = s?.inMemory ?? false;
  }

  @override
  void dispose() {
    for (final c in [
      _imageId,
      _system,
      _organ,
      _structure,
      _diagnosis,
      _lecture,
      _mag,
      _desc
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_key.currentState!.validate()) return;
    setState(() => _saving = true);
    final store = context.read<SlideStore>();
    try {
      final existing = _existing;
      final id = existing?.id ?? const Uuid().v4();
      final path = existing != null
          ? existing.imagePath
          : await store.persistImage(widget.imagePath!, id);

      final slide = existing ??
          Slide(id: id, imageId: _imageId.text.trim(), imagePath: path);
      slide
        ..imageId = _imageId.text.trim()
        ..systemName = _system.text.trim()
        ..organName = _organ.text.trim()
        ..structure = _structure.text.trim()
        ..diagnosis = _diagnosis.text.trim()
        ..lecture = _lecture.text.trim()
        ..magnification = _mag.text.trim()
        ..description = _desc.text.trim()
        ..lightingLevel = _lighting.round();

      final wasInMemory = existing?.inMemory ?? false;
      slide.inMemory = _inMemory;
      if (_inMemory && !wasInMemory && slide.box == 0) {
        slide.nextReview = DateTime.now();
      }

      await store.save(slide);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّر الحفظ: $e')));
      }
    }
  }

  Widget _chips(List<(String, String)> options, TextEditingController target) {
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final o in options)
          ChoiceChip(
            label: Text(o.$2),
            selected: target.text.trim().toLowerCase() == o.$1.toLowerCase(),
            onSelected: (_) => setState(() => target.text = o.$1),
          ),
      ],
    );
  }

  Widget _section(String title, IconData icon, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionTitle(title, icon: icon),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imagePath = _existing?.imagePath ?? widget.imagePath!;
    const gap = SizedBox(height: 14);

    return Scaffold(
      appBar: AppBar(
        title: Text(_existing == null ? 'معلومات الشريحة' : 'تعديل الشريحة'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context, false),
        ),
      ),
      body: Form(
        key: _key,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  color: Colors.black,
                  child: SlideImage(imagePath,
                      fit: BoxFit.contain, height: 210, width: double.infinity),
                ),
              ),
            ),
            _section('التعريف', Icons.badge_outlined, [
              // The Image ID is generated automatically and is unique on every
              // phone, so it cannot be edited (it can be copied).
              TextFormField(
                controller: _imageId,
                readOnly: true,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.number,
                decoration: fieldDecoration(
                  context,
                  'رقم الصورة (Image ID)',
                  icon: Icons.tag,
                  suffix: IconButton(
                    icon: const Icon(Icons.copy),
                    tooltip: 'نسخ الرقم',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _imageId.text));
                      ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('تم نسخ رقم الصورة')));
                    },
                  ),
                ).copyWith(
                  helperText: 'رقم فريد مكوّن من أرقام فقط يُنشأ تلقائيًا ولا يتكرر',
                ),
              ),
            ]),
            _section('التصنيف', Icons.account_tree_outlined, [
              TextFormField(
                controller: _system,
                onChanged: (_) => setState(() {}),
                decoration: fieldDecoration(context, 'الجهاز (System)'),
              ),
              const SizedBox(height: 8),
              _chips(kSystems, _system),
              gap,
              TextFormField(
                controller: _organ,
                decoration: fieldDecoration(context, 'العضو (Organ)'),
              ),
              gap,
              TextFormField(
                controller: _structure,
                decoration: fieldDecoration(context, 'التركيب (Structure)'),
              ),
              gap,
              TextFormField(
                controller: _lecture,
                decoration: fieldDecoration(
                    context, 'المحاضرة / المقرر',
                    hint: 'لتجميع الشرائح في المكتبة'),
              ),
            ]),
            _section('التشخيص والوصف', Icons.medical_information_outlined, [
              TextFormField(
                controller: _diagnosis,
                decoration: fieldDecoration(context, 'التشخيص (Diagnosis)'),
              ),
              gap,
              TextFormField(
                controller: _desc,
                minLines: 3,
                maxLines: 8,
                decoration:
                    fieldDecoration(context, 'الوصف (Description)').copyWith(
                  alignLabelWithHint: true,
                ),
              ),
            ]),
            _section('ظروف التصوير', Icons.tune, [
              TextFormField(
                controller: _mag,
                onChanged: (_) => setState(() {}),
                textDirection: TextDirection.ltr,
                decoration: fieldDecoration(
                    context, 'مستوى التكبير (Magnification)'),
              ),
              const SizedBox(height: 8),
              _chips(kMagnifications, _mag),
              gap,
              Row(
                children: [
                  const Expanded(child: Text('مستوى الإضاءة (Lighting)')),
                  Pill('${_lighting.round()}%'),
                ],
              ),
              Slider(
                value: _lighting,
                min: 0,
                max: 100,
                divisions: 100,
                onChanged: (v) => setState(() => _lighting = v),
              ),
            ]),
            AppCard(
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.amber.shade100,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child:
                        Icon(Icons.psychology, color: Colors.brown.shade700),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('إضافة إلى الذاكرة والاختبارات',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        Text('أسئلة تلقائية وتذكيرات مراجعة',
                            style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                  Switch(
                    value: _inMemory,
                    onChanged: (v) => setState(() => _inMemory = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: const Text('حفظ الشريحة'),
            ),
          ],
        ),
      ),
    );
  }
}
