import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/slide.dart';

/// SQLite persistence. Image paths are stored relative to the app documents
/// directory (iOS changes the container path between app updates).
class AppDb {
  static Database? _db;
  static String _docs = '';

  static Future<Database> get _database async => _db ??= await _open();

  static Future<Database> _open() async {
    _docs = (await getApplicationDocumentsDirectory()).path;
    final dir = await getDatabasesPath();
    return openDatabase(
      p.join(dir, 'micro_slide.db'),
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE slides(
          id TEXT PRIMARY KEY,
          image_id TEXT NOT NULL UNIQUE,
          image_path TEXT NOT NULL,
          system_name TEXT,
          organ_name TEXT,
          structure TEXT,
          description TEXT,
          diagnosis TEXT,
          lecture TEXT,
          lighting_level INTEGER,
          magnification TEXT,
          created_at INTEGER,
          in_memory INTEGER DEFAULT 0,
          box INTEGER DEFAULT 0,
          next_review INTEGER,
          ai_result TEXT
        )
      '''),
    );
  }

  static String _toRel(String path) {
    if (path.isEmpty) return path;
    return p.isWithin(_docs, path) ? p.relative(path, from: _docs) : path;
  }

  static String _toAbs(String path) {
    if (path.isEmpty || p.isAbsolute(path)) return path;
    return p.join(_docs, path);
  }

  static Future<List<Slide>> all() async {
    final db = await _database;
    final rows = await db.query('slides', orderBy: 'created_at DESC');
    return rows.map((r) {
      final s = Slide.fromMap(r);
      s.imagePath = _toAbs(s.imagePath);
      return s;
    }).toList();
  }

  static Future<void> upsert(Slide s) async {
    final db = await _database;
    final map = s.toMap();
    map['image_path'] = _toRel(s.imagePath);
    await db.insert('slides', map, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> delete(String id) async {
    final db = await _database;
    await db.delete('slides', where: 'id = ?', whereArgs: [id]);
  }
}
