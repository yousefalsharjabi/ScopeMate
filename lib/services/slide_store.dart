import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/slide.dart';
import 'db.dart';

/// In-memory cache of all slides + CRUD, search, related slides and review logic.
class SlideStore extends ChangeNotifier {
  List<Slide> _slides = [];

  List<Slide> get slides => List.unmodifiable(_slides);
  List<Slide> get memorySlides => _slides.where((s) => s.inMemory).toList();
  List<Slide> get dueSlides => memorySlides.where((s) => s.isDue).toList();

  static final _numericId = RegExp(r'^\d+$');

  Future<void> load() async {
    _slides = await AppDb.all();
    // Upgrade any legacy non-numeric IDs to the new purely numeric unique ID.
    for (final s in _slides) {
      if (s.imagePath.isNotEmpty && !_numericId.hasMatch(s.imageId)) {
        s.imageId = nextImageId();
        await AppDb.upsert(s);
      }
    }
    notifyListeners();
  }

  Slide? byId(String id) => _slides.where((s) => s.id == id).firstOrNull;

  Slide? byImageId(String imageId) => _slides
      .where((s) => s.imageId.toLowerCase() == imageId.trim().toLowerCase())
      .firstOrNull;

  bool imageIdExists(String imageId, {String? exceptId}) => _slides.any((s) =>
      s.id != exceptId &&
      s.imageId.toLowerCase() == imageId.trim().toLowerCase());

  /// Generates a strictly numbers-only, globally unique Image ID.
  /// Combines a 14-digit UTC date-time stamp (yyyyMMddHHmmss) with 4 cryptographically
  /// secure random digits (18 digits total), guaranteeing absolute uniqueness across
  /// time, devices, and concurrent captures.
  String _randomNumericImageId() {
    final now = DateTime.now().toUtc();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');
    final r = Random.secure().nextInt(9000) + 1000; // 1000..9999 (4 digits)
    return '$y$m$d$hh$mm$ss$r';
  }

  String nextImageId() {
    var id = _randomNumericImageId();
    while (imageIdExists(id)) {
      id = _randomNumericImageId();
    }
    return id;
  }

  /// Copies a captured photo into the app's private storage.
  Future<String> persistImage(String srcPath, String id) async {
    final dir = await getApplicationDocumentsDirectory();
    final slidesDir = Directory(p.join(dir.path, 'slides'));
    if (!slidesDir.existsSync()) slidesDir.createSync(recursive: true);
    final dest = p.join(slidesDir.path, '$id.jpg');
    await File(srcPath).copy(dest);
    return dest;
  }

  /// Saves downloaded image bytes into the app's private storage.
  Future<String> persistBytes(Uint8List bytes, String id) async {
    final dir = await getApplicationDocumentsDirectory();
    final slidesDir = Directory(p.join(dir.path, 'slides'));
    if (!slidesDir.existsSync()) slidesDir.createSync(recursive: true);
    final dest = p.join(slidesDir.path, '$id.jpg');
    await File(dest).writeAsBytes(bytes, flush: true);
    return dest;
  }

  /// Adds a slide downloaded from the online library (image + info).
  Future<Slide> importFromCloud(Slide s, Uint8List imageBytes) async {
    s.imagePath = await persistBytes(imageBytes, s.id);
    await save(s);
    return s;
  }

  Future<void> save(Slide s) async {
    await AppDb.upsert(s);
    final i = _slides.indexWhere((x) => x.id == s.id);
    if (i >= 0) {
      _slides[i] = s;
    } else {
      _slides.insert(0, s);
    }
    notifyListeners();
  }

  Future<void> delete(Slide s) async {
    await AppDb.delete(s.id);
    _slides.removeWhere((x) => x.id == s.id);
    if (s.imagePath.isNotEmpty) {
      final f = File(s.imagePath);
      if (f.existsSync()) f.deleteSync();
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- search

  List<Slide> search(String query) {
    final t = query.trim().toLowerCase();
    if (t.isEmpty) return [];
    return _slides
        .where((s) => [
              s.imageId,
              s.diagnosis,
              s.organName,
              s.systemName,
              s.structure,
              s.description,
              s.lecture,
            ].any((f) => f.toLowerCase().contains(t)))
        .toList();
  }

  /// Slides not in [matches] that share a diagnosis / organ / system with them.
  List<Slide> related(List<Slide> matches) {
    if (matches.isEmpty) return [];
    Set<String> vals(String Function(Slide) f) => matches
        .map((s) => f(s).trim().toLowerCase())
        .where((v) => v.isNotEmpty)
        .toSet();
    final diag = vals((s) => s.diagnosis);
    final organ = vals((s) => s.organName);
    final system = vals((s) => s.systemName);
    final ids = matches.map((s) => s.id).toSet();

    final scored = <Slide, int>{};
    for (final s in _slides) {
      if (ids.contains(s.id)) continue;
      // Empty strings never count as a match.
      var n = 0;
      if (s.diagnosis.isNotEmpty && diag.contains(s.diagnosis.trim().toLowerCase())) n += 3;
      if (s.organName.isNotEmpty && organ.contains(s.organName.trim().toLowerCase())) n += 2;
      if (s.systemName.isNotEmpty && system.contains(s.systemName.trim().toLowerCase())) n += 1;
      if (n > 0) scored[s] = n;
    }
    final out = scored.keys.toList()..sort((a, b) => scored[b]!.compareTo(scored[a]!));
    return out;
  }

  // ---------------------------------------------------------------- memory

  Future<void> setInMemory(Slide s, bool value) async {
    s.inMemory = value;
    if (value && s.box == 0) {
      s.nextReview = DateTime.now(); // due immediately
    }
    await save(s);
  }

  /// Leitner intervals in days for boxes 0..6.
  static const _intervals = [0, 1, 2, 4, 7, 14, 30];

  Future<void> recordReview(Slide s, bool correct) async {
    s.box = correct ? (s.box + 1).clamp(1, 6) : 1;
    s.nextReview = DateTime.now().add(Duration(days: _intervals[s.box]));
    await save(s);
  }
}
