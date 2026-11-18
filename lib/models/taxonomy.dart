/// Body systems: (stored English value, Arabic label).
/// The English value is what gets saved, so grouping stays stable.
const kSystems = <(String, String)>[
  ('Cardiovascular', 'القلب والأوعية'),
  ('Respiratory', 'التنفسي'),
  ('Gastrointestinal', 'الهضمي'),
  ('Hepatobiliary', 'الكبد والصفراء'),
  ('Renal / Urinary', 'الكلوي والبولي'),
  ('Reproductive', 'التناسلي'),
  ('Endocrine', 'الغدد الصماء'),
  ('Nervous', 'العصبي'),
  ('Musculoskeletal', 'العضلي الهيكلي'),
  ('Integumentary', 'الجلد'),
  ('Hematopoietic / Lymphoid', 'الدم واللمفاوي'),
  ('Special senses', 'الحواس الخاصة'),
];

const kMagnifications = <(String, String)>[
  ('4x', '4x'),
  ('10x', '10x'),
  ('40x', '40x'),
  ('100x', '100x'),
];

/// "القلب والأوعية (Cardiovascular)" for known systems, otherwise the raw text.
String displaySystem(String value) {
  final v = value.trim();
  for (final s in kSystems) {
    if (s.$1.toLowerCase() == v.toLowerCase()) return '${s.$2} (${s.$1})';
  }
  return v;
}
