import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import 'matcher.dart';
import 'normalize.dart';

const disclaimerText =
    'Informational aid only. Not a substitute for a doctor or pharmacist.';

const Map<String, int> reviewOrder = {
  'UNVERIFIED_SAMPLE': 0,
  'DRAFT': 1,
  'PEER_CHECKED': 2,
  'EXPERT_REVIEWED': 3,
};

class DbService {
  Database? _db;
  bool hasUnverifiedData = false;

  // In-memory fixture store used on Flutter Web (where sqflite/dart:io are unavailable).
  bool _webLoaded = false;
  List<Map<String, dynamic>> _webBrands = [];
  Map<String, Map<String, dynamic>> _webMedicines = {};
  List<Map<String, dynamic>> _webInteractions = [];
  Map<String, Map<String, dynamic>> _webSources = {};

  Future<void> _ensureWebLoaded() async {
    if (_webLoaded) return;
    final brandsRaw =
        await rootBundle.loadString('assets/fixtures/brands.json');
    final medsRaw =
        await rootBundle.loadString('assets/fixtures/medicines.json');
    final interRaw =
        await rootBundle.loadString('assets/fixtures/interactions.json');
    final sourcesRaw =
        await rootBundle.loadString('assets/fixtures/sources.json');

    _webBrands = (jsonDecode(brandsRaw) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final medsList = (jsonDecode(medsRaw) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    _webMedicines = {for (final m in medsList) m['id'] as String: m};
    _webInteractions = (jsonDecode(interRaw) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final sourcesList = (jsonDecode(sourcesRaw) as List<dynamic>)
        .cast<Map<String, dynamic>>();
    _webSources = {for (final s in sourcesList) s['id'] as String: s};

    hasUnverifiedData = _webMedicines.values.any(
      (r) =>
          (reviewOrder[r['review_status']] ?? 0) < reviewOrder['PEER_CHECKED']!,
    );
    _webLoaded = true;
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final docsDir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(docsDir.path, 'aushadhimitra.db');
    if (!await File(dbPath).exists()) {
      final data = await rootBundle.load('assets/aushadhimitra.fixture.db');
      final bytes = data.buffer.asUint8List();
      await File(dbPath).writeAsBytes(bytes, flush: true);
    }
    _db = await openDatabase(dbPath, readOnly: true);
    await _checkUnverifiedBanner();
    return _db!;
  }

  Future<void> _checkUnverifiedBanner() async {
    final db = _db;
    if (db == null) return;
    final rows = await db.query(
      'medicine',
      columns: ['review_status'],
      distinct: true,
    );
    hasUnverifiedData = rows.any(
      (r) =>
          (reviewOrder[r['review_status']] ?? 0) < reviewOrder['PEER_CHECKED']!,
    );
  }

  Future<List<BrandRow>> loadBrands() async {
    final minRank = kReleaseMode ? reviewOrder['PEER_CHECKED']! : 0;
    if (kIsWeb) {
      await _ensureWebLoaded();
      final result = <BrandRow>[];
      for (final b in _webBrands) {
        final medId = b['medicine_id'] as String;
        final med = _webMedicines[medId];
        if (med == null) continue;
        if ((reviewOrder[med['review_status']] ?? 0) < minRank) continue;
        final display = b['brand_display'] as String;
        result.add(
          BrandRow(
            brandNorm: normalizeText(display),
            brandDisplay: display,
            medicineId: medId,
          ),
        );
      }
      return result;
    }

    final db = await database;
    final rows = await db.rawQuery('''
      SELECT b.brand_norm, b.brand_display, b.medicine_id, m.review_status
      FROM brand b
      JOIN medicine m ON m.id = b.medicine_id
    ''');
    return rows
        .where((r) => (reviewOrder[r['review_status']] ?? 0) >= minRank)
        .map(
          (r) => BrandRow(
            brandNorm: r['brand_norm'] as String,
            brandDisplay: r['brand_display'] as String,
            medicineId: r['medicine_id'] as String,
          ),
        )
        .toList();
  }

  Future<Map<String, dynamic>?> buildTemplateExplain(
    String medicineId,
    String lang,
  ) async {
    Map<String, dynamic> content;
    if (kIsWeb) {
      await _ensureWebLoaded();
      final med = _webMedicines[medicineId];
      if (med == null) return null;
      content = med['content_json'] as Map<String, dynamic>;
    } else {
      final db = await database;
      final rows = await db.query(
        'medicine',
        where: 'id = ?',
        whereArgs: [medicineId],
        limit: 1,
      );
      if (rows.isEmpty) return null;
      content =
          jsonDecode(rows.first['content_json'] as String) as Map<String, dynamic>;
    }

    final sections = (content[lang] ?? content['en']) as Map<String, dynamic>;
    final sourceIds = <String>{};
    for (final list in sections.values) {
      for (final item in (list as List<dynamic>)) {
        final sid = (item as Map<String, dynamic>)['source_id'] as String?;
        if (sid != null && sid.isNotEmpty) sourceIds.add(sid);
      }
    }

    return {
      'medicine_id': medicineId,
      'lang': lang,
      'mode': 'template',
      'sections': sections,
      'source_ids': sourceIds.toList(),
      'disclaimer': disclaimerText,
    };
  }

  Future<List<Map<String, dynamic>>> getSources(List<String> sourceIds) async {
    if (sourceIds.isEmpty) return [];
    if (kIsWeb) {
      await _ensureWebLoaded();
      return [
        for (final id in sourceIds)
          if (_webSources.containsKey(id)) _webSources[id]!,
      ];
    }

    final db = await database;
    final placeholders = List.filled(sourceIds.length, '?').join(',');
    return db.rawQuery(
      'SELECT * FROM source WHERE id IN ($placeholders)',
      sourceIds,
    );
  }

  /// Deterministic on-device interaction lookup (no LLM).
  Future<List<Map<String, dynamic>>> findInteractions(
    List<String> medicineIds,
  ) async {
    final uniqueIds = medicineIds.toSet().toList();
    if (uniqueIds.length < 2) return [];

    final minRank = kReleaseMode ? reviewOrder['PEER_CHECKED']! : 0;
    if (kIsWeb) {
      await _ensureWebLoaded();
      final molecules = uniqueIds
          .map((id) => _webMedicines[id]?['molecule'] as String?)
          .whereType<String>()
          .map((m) => m.trim().toLowerCase())
          .toSet()
          .toList()
        ..sort();
      if (molecules.length < 2) return [];

      final results = <Map<String, dynamic>>[];
      for (var i = 0; i < molecules.length; i++) {
        for (var j = i + 1; j < molecules.length; j++) {
          for (final row in _webInteractions) {
            if (row['molecule_a'] == molecules[i] &&
                row['molecule_b'] == molecules[j] &&
                (reviewOrder[row['review_status']] ?? 0) >= minRank) {
              results.add({
                ...row,
                'advice_json': row['advice_json'] is String
                    ? row['advice_json']
                    : jsonEncode(row['advice_json']),
              });
            }
          }
        }
      }
      return results;
    }

    final db = await database;
    final placeholders = List.filled(uniqueIds.length, '?').join(',');
    final medRows = await db.rawQuery(
      'SELECT id, molecule FROM medicine WHERE id IN ($placeholders)',
      uniqueIds,
    );
    final molecules = medRows
        .map((r) => (r['molecule'] as String).trim().toLowerCase())
        .toSet()
        .toList()
      ..sort();

    if (molecules.length < 2) return [];

    final results = <Map<String, dynamic>>[];
    for (var i = 0; i < molecules.length; i++) {
      for (var j = i + 1; j < molecules.length; j++) {
        final rows = await db.query(
          'interaction',
          where: 'molecule_a = ? AND molecule_b = ?',
          whereArgs: [molecules[i], molecules[j]],
        );
        for (final row in rows) {
          if ((reviewOrder[row['review_status']] ?? 0) >= minRank) {
            results.add(row);
          }
        }
      }
    }
    return results;
  }
}
