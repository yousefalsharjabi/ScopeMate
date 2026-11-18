import 'dart:math';

import '../models/slide.dart';

class QuizQuestion {
  QuizQuestion({
    required this.slide,
    required this.prompt,
    required this.answer,
    required this.options,
  });

  final Slide slide;
  final String prompt;
  final String answer;

  /// Empty list => flashcard (reveal answer, self-rate).
  final List<String> options;
}

class _Field {
  const _Field(this.prompt, this.get);
  final String prompt;
  final String Function(Slide) get;
}

/// Builds one question per slide from the slide's own metadata.
/// Multiple choice when at least 2 distractors exist among the student's other
/// slides, otherwise a flashcard.
class QuizGenerator {
  static final _fields = <_Field>[
    _Field('ما التشخيص أو الحالة الظاهرة في هذه الشريحة؟', (s) => s.diagnosis),
    _Field('من أي عضو أُخذت هذه الشريحة؟', (s) => s.organName),
    _Field('إلى أي جهاز تنتمي هذه الشريحة؟', (s) => s.systemName),
    _Field('ما التركيب الظاهر في هذه الشريحة؟', (s) => s.structure),
  ];

  static List<QuizQuestion> build(List<Slide> pool, List<Slide> all,
      {int maxQuestions = 20}) {
    final rnd = Random();
    final shuffled = [...pool.where((s) => s.imagePath.isNotEmpty)]..shuffle(rnd);
    final out = <QuizQuestion>[];

    for (final s in shuffled.take(maxQuestions)) {
      final usable = _fields.where((f) => f.get(s).trim().isNotEmpty).toList();
      if (usable.isEmpty) continue;
      final f = usable[rnd.nextInt(usable.length)];
      final answer = f.get(s).trim();

      final seen = <String>{answer.toLowerCase()};
      final distractors = <String>[];
      for (final o in all) {
        final v = f.get(o).trim();
        if (v.isNotEmpty && seen.add(v.toLowerCase())) distractors.add(v);
      }
      distractors.shuffle(rnd);

      List<String> options = [];
      if (distractors.length >= 2) {
        options = [answer, ...distractors.take(3)]..shuffle(rnd);
      }
      out.add(QuizQuestion(
        slide: s,
        prompt: f.prompt,
        answer: answer,
        options: options,
      ));
    }
    return out;
  }
}
