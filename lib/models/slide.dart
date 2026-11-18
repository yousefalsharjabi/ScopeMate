import 'dart:convert';

/// One microscope slide image plus its metadata and study state.
class Slide {
  Slide({
    required this.id,
    required this.imageId,
    required this.imagePath,
    this.systemName = '',
    this.organName = '',
    this.structure = '',
    this.description = '',
    this.diagnosis = '',
    this.lecture = '',
    this.lightingLevel = 50,
    this.magnification = '',
    DateTime? createdAt,
    this.inMemory = false,
    this.box = 0,
    this.nextReview,
    this.aiResult,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Internal unique id (uuid).
  final String id;

  /// Human-facing Image ID, e.g. MS-261117-001. Editable, unique.
  String imageId;
  String imagePath;
  String systemName;
  String organName;
  String structure;
  String description;
  String diagnosis;
  String lecture;

  /// 0-100, measured from the camera at capture time (editable).
  int lightingLevel;
  String magnification;
  final DateTime createdAt;

  // Study / spaced repetition state (Leitner boxes 1..6, 0 = never reviewed).
  bool inMemory;
  int box;
  DateTime? nextReview;

  /// Raw JSON string of the last AI analysis.
  String? aiResult;

  Map<String, dynamic>? get ai {
    final r = aiResult;
    if (r == null || r.isEmpty) return null;
    try {
      return jsonDecode(r) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  bool get isDue =>
      inMemory && (nextReview == null || !nextReview!.isAfter(DateTime.now()));

  Map<String, Object?> toMap() => {
        'id': id,
        'image_id': imageId,
        'image_path': imagePath,
        'system_name': systemName,
        'organ_name': organName,
        'structure': structure,
        'description': description,
        'diagnosis': diagnosis,
        'lecture': lecture,
        'lighting_level': lightingLevel,
        'magnification': magnification,
        'created_at': createdAt.millisecondsSinceEpoch,
        'in_memory': inMemory ? 1 : 0,
        'box': box,
        'next_review': nextReview?.millisecondsSinceEpoch,
        'ai_result': aiResult,
      };

  factory Slide.fromMap(Map<String, Object?> m) => Slide(
        id: m['id'] as String,
        imageId: m['image_id'] as String,
        imagePath: (m['image_path'] as String?) ?? '',
        systemName: (m['system_name'] as String?) ?? '',
        organName: (m['organ_name'] as String?) ?? '',
        structure: (m['structure'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        diagnosis: (m['diagnosis'] as String?) ?? '',
        lecture: (m['lecture'] as String?) ?? '',
        lightingLevel: (m['lighting_level'] as int?) ?? 50,
        magnification: (m['magnification'] as String?) ?? '',
        createdAt: DateTime.fromMillisecondsSinceEpoch(
            (m['created_at'] as int?) ?? DateTime.now().millisecondsSinceEpoch),
        inMemory: ((m['in_memory'] as int?) ?? 0) == 1,
        box: (m['box'] as int?) ?? 0,
        nextReview: m['next_review'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['next_review'] as int),
        aiResult: m['ai_result'] as String?,
      );
}
