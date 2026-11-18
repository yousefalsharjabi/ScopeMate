import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/quiz_generator.dart';
import '../services/slide_store.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/slide_image.dart';

class QuizScreen extends StatefulWidget {
  const QuizScreen({super.key});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  static const _letters = ['أ', 'ب', 'ج', 'د'];

  List<QuizQuestion> _qs = [];
  int _i = 0, _score = 0;
  bool _running = false, _finished = false;
  String? _picked; // MCQ: chosen option
  bool _revealed = false; // flashcard: answer shown
  bool _rated = false; // flashcard: self-rated

  void _start(bool dueOnly) {
    final store = context.read<SlideStore>();
    final pool = dueOnly ? store.dueSlides : store.memorySlides;
    final qs = QuizGenerator.build(pool, store.slides);
    if (qs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            'لا توجد أسئلة بعد. أكمل بيانات التشخيص أو العضو أو الجهاز في شرائح الذاكرة.'),
      ));
      return;
    }
    setState(() {
      _qs = qs;
      _i = 0;
      _score = 0;
      _picked = null;
      _revealed = false;
      _rated = false;
      _running = true;
      _finished = false;
    });
  }

  void _answerMcq(String option) {
    if (_picked != null) return;
    final q = _qs[_i];
    final correct = option == q.answer;
    setState(() {
      _picked = option;
      if (correct) _score++;
    });
    context.read<SlideStore>().recordReview(q.slide, correct);
  }

  void _rateFlash(bool knew) {
    if (_rated) return;
    final q = _qs[_i];
    setState(() {
      _rated = true;
      if (knew) _score++;
    });
    context.read<SlideStore>().recordReview(q.slide, knew);
  }

  void _next() {
    if (_i + 1 >= _qs.length) {
      setState(() {
        _running = false;
        _finished = true;
      });
    } else {
      setState(() {
        _i++;
        _picked = null;
        _revealed = false;
        _rated = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('الذاكرة والاختبارات'),
        leading: _running
            ? IconButton(
                icon: const Icon(Icons.close),
                tooltip: 'إنهاء الاختبار',
                onPressed: () => setState(() => _running = false),
              )
            : null,
      ),
      body: _running
          ? _question()
          : _finished
              ? _summary()
              : _home(),
    );
  }

  // ------------------------------------------------------------------ home

  Widget _home() {
    final store = context.watch<SlideStore>();
    final mem = store.memorySlides.length;
    final due = store.dueSlides.length;
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;

    Widget stat(String v, String l, IconData i) => Expanded(
          child: AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(i, color: cs.primary),
                const SizedBox(height: 8),
                Text(v,
                    style: t.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                Text(l, style: t.bodySmall),
              ],
            ),
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [AppColors.hematoxylin, AppColors.eosin],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              const Icon(Icons.psychology, color: Colors.white, size: 56),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      due > 0 ? 'لديك $due شريحة للمراجعة' : 'أنت على اطلاع!',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      due > 0
                          ? 'مراجعة قصيرة اليوم تثبّت المعلومة.'
                          : 'لا توجد شرائح مستحقة للمراجعة الآن.',
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          stat('$mem', 'شريحة في الذاكرة', Icons.collections_bookmark_outlined),
          const SizedBox(width: 12),
          stat('$due', 'مستحقة للمراجعة', Icons.notifications_active_outlined),
        ]),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: due == 0 ? null : () => _start(true),
          icon: const Icon(Icons.play_arrow),
          label: Text('مراجعة الشرائح المستحقة ($due)'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: mem == 0 ? null : () => _start(false),
          icon: const Icon(Icons.shuffle),
          label: const Text('تدرّب على كل شرائح الذاكرة'),
        ),
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionTitle('كيف تعمل المراجعة؟',
                  icon: Icons.lightbulb_outline),
              const SizedBox(height: 10),
              Text(
                mem == 0
                    ? 'افتح أي شريحة وفعّل «الذاكرة والاختبارات» لتبدأ.'
                    : 'تُولَّد الأسئلة من البيانات التي حفظتها لكل شريحة. '
                        'كل إجابة صحيحة تؤجّل المراجعة التالية (١، ٢، ٤، ٧، ١٤ ثم ٣٠ يومًا)، '
                        'وأي خطأ يعيدها غدًا.',
                style: t.bodyMedium?.copyWith(height: 1.6),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // --------------------------------------------------------------- summary

  Widget _summary() {
    final ratio = _qs.isEmpty ? 0.0 : _score / _qs.length;
    final msg = ratio >= 0.8
        ? 'ممتاز! أداء رائع.'
        : ratio >= 0.5
            ? 'جيد، استمر في المراجعة.'
            : 'لا بأس، ستتحسن مع التكرار.';
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 140,
              height: 140,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 140,
                    height: 140,
                    child: CircularProgressIndicator(
                      value: ratio,
                      strokeWidth: 10,
                      backgroundColor: cs.primaryContainer,
                      strokeCap: StrokeCap.round,
                    ),
                  ),
                  Text('$_score/${_qs.length}',
                      style: Theme.of(context)
                          .textTheme
                          .headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(msg, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => setState(() => _finished = false),
              child: const Text('تم'),
            ),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------- question

  Widget _question() {
    final q = _qs[_i];
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final answered = q.options.isNotEmpty ? _picked != null : _rated;
    final wasCorrect =
        q.options.isNotEmpty ? _picked == q.answer : false;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Row(children: [
          Text('سؤال ${_i + 1} من ${_qs.length}',
              style: t.labelLarge?.copyWith(color: cs.outline)),
          const Spacer(),
          Pill('الدرجة $_score', icon: Icons.star_rounded),
        ]),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: (_i + (answered ? 1 : 0)) / _qs.length,
            minHeight: 8,
          ),
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Container(
            color: Colors.black,
            child: SlideImage(q.slide.imagePath,
                fit: BoxFit.contain, height: 230, width: double.infinity),
          ),
        ),
        const SizedBox(height: 14),
        Text(q.prompt,
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        if (q.options.isNotEmpty)
          for (var k = 0; k < q.options.length; k++) _optionTile(q, k)
        else
          _flashcard(q),
        if (q.options.isNotEmpty && answered) ...[
          const SizedBox(height: 4),
          _feedback(wasCorrect, q.answer),
        ],
        if (answered) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _next,
            child: Text(_i + 1 >= _qs.length ? 'إنهاء' : 'السؤال التالي'),
          ),
        ],
      ],
    );
  }

  Widget _feedback(bool correct, String answer) {
    final color = correct ? Colors.green : Colors.red;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Icon(correct ? Icons.check_circle : Icons.cancel, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            correct ? 'إجابة صحيحة' : 'إجابة خاطئة — الصحيح: $answer',
            style: TextStyle(color: color, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
  }

  Widget _optionTile(QuizQuestion q, int index) {
    final option = q.options[index];
    final cs = Theme.of(context).colorScheme;
    Color border = cs.outlineVariant;
    Color? fill;
    IconData? trailing;
    if (_picked != null) {
      if (option == q.answer) {
        border = Colors.green;
        fill = Colors.green.withValues(alpha: 0.12);
        trailing = Icons.check_circle;
      } else if (option == _picked) {
        border = Colors.red;
        fill = Colors.red.withValues(alpha: 0.12);
        trailing = Icons.cancel;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        color: fill,
        borderColor: border,
        onTap: () => _answerMcq(option),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Text(_letters[index % _letters.length],
                  style: TextStyle(
                      color: cs.onPrimaryContainer,
                      fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Text(option,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            if (trailing != null)
              Icon(trailing,
                  color: option == q.answer ? Colors.green : Colors.red),
          ],
        ),
      ),
    );
  }

  Widget _flashcard(QuizQuestion q) {
    if (!_revealed) {
      return FilledButton.tonal(
        onPressed: () => setState(() => _revealed = true),
        child: const Text('إظهار الإجابة'),
      );
    }
    return Column(
      children: [
        AppCard(
          color: Theme.of(context).colorScheme.primaryContainer,
          child: SizedBox(
            width: double.infinity,
            child: Text(q.answer,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
        ),
        if (!_rated) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _rateFlash(false),
                  child: const Text('لم أعرفها'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => _rateFlash(true),
                  child: const Text('عرفتها'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
