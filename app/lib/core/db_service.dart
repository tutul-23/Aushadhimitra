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
  int medicineCount = 0;
  int interactionCount = 0;

  // In-memory store used on Flutter Web (where sqflite/dart:io are unavailable).
  bool _webLoaded = false;
  String _webReviewFloor = 'DRAFT';
  List<Map<String, dynamic>> _webBrands = [];
  Map<String, Map<String, dynamic>> _webMedicines = {};
  List<Map<String, dynamic>> _webInteractions = [];
  Map<String, Map<String, dynamic>> _webSources = {};

  Future<void> _ensureWebLoaded() async {
    if (_webLoaded) return;
    String base = 'assets/catalog';
    try {
      await rootBundle.loadString('$base/brands.json');
    } catch (_) {
      base = 'assets/fixtures';
    }
    try {
      final metaRaw = await rootBundle.loadString('$base/meta.json');
      final meta = jsonDecode(metaRaw) as Map<String, dynamic>;
      _webReviewFloor = (meta['review_floor'] as String?) ?? 'DRAFT';
    } catch (_) {
      _webReviewFloor = base == 'assets/fixtures' ? 'UNVERIFIED_SAMPLE' : 'DRAFT';
    }
    final brandsRaw = await rootBundle.loadString('$base/brands.json');
    final medsRaw = await rootBundle.loadString('$base/medicines.json');
    final interRaw = await rootBundle.loadString('$base/interactions.json');
    final sourcesRaw = await rootBundle.loadString('$base/sources.json');

    _webBrands =
        (jsonDecode(brandsRaw) as List<dynamic>).cast<Map<String, dynamic>>();
    final medsList =
        (jsonDecode(medsRaw) as List<dynamic>).cast<Map<String, dynamic>>();
    _webMedicines = {for (final m in medsList) m['id'] as String: m};
    _webInteractions =
        (jsonDecode(interRaw) as List<dynamic>).cast<Map<String, dynamic>>();
    final sourcesList =
        (jsonDecode(sourcesRaw) as List<dynamic>).cast<Map<String, dynamic>>();
    _webSources = {for (final s in sourcesList) s['id'] as String: s};

    medicineCount = _webMedicines.length;
    interactionCount = _webInteractions.length;
    hasUnverifiedData = _webMedicines.values.any(
      (r) =>
          (reviewOrder[r['review_status']] ?? 0) < reviewOrder['PEER_CHECKED']!,
    );
    _webLoaded = true;
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final docsDir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(docsDir.path, 'aushadhimitra_catalog.db');

    ByteData data;
    try {
      data = await rootBundle.load('assets/aushadhimitra.db');
    } catch (_) {
      data = await rootBundle.load('assets/aushadhimitra.fixture.db');
    }
    final bytes = data.buffer.asUint8List();
    final file = File(dbPath);
    if (!await file.exists() || await file.length() != bytes.length) {
      await file.writeAsBytes(bytes, flush: true);
    }
    _db = await openDatabase(dbPath, readOnly: true);
    await _checkMetadata();
    return _db!;
  }

  Future<void> _checkMetadata() async {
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
    final medCnt = await db.rawQuery('SELECT COUNT(*) AS c FROM medicine');
    final intCnt = await db.rawQuery('SELECT COUNT(*) AS c FROM interaction');
    medicineCount = (medCnt.first['c'] as int?) ?? 0;
    interactionCount = (intCnt.first['c'] as int?) ?? 0;
  }

  Future<int> _minRank() async {
    if (!kReleaseMode) return 0;
    if (kIsWeb) {
      await _ensureWebLoaded();
      return reviewOrder[_webReviewFloor] ?? reviewOrder['PEER_CHECKED']!;
    }
    final db = await database;
    final metaRows = await db.query(
      'meta',
      where: 'key = ?',
      whereArgs: ['review_floor'],
      limit: 1,
    );
    if (metaRows.isNotEmpty) {
      final floor = metaRows.first['value'] as String?;
      if (floor != null && reviewOrder.containsKey(floor)) {
        return reviewOrder[floor]!;
      }
    }
    return reviewOrder['PEER_CHECKED']!;
  }

  Future<List<BrandRow>> loadBrands() async {
    final minRank = await _minRank();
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

  Future<Map<String, dynamic>?> getMedicineInfo(String medicineId) async {
    if (kIsWeb) {
      await _ensureWebLoaded();
      final med = _webMedicines[medicineId];
      if (med == null) return null;
      return {
        'id': med['id'],
        'molecule': med['molecule'],
        'strength': med['strength'] ?? '',
        'form': med['form'] ?? '',
        'review_status': med['review_status'],
      };
    }
    final db = await database;
    final rows = await db.query(
      'medicine',
      columns: ['id', 'molecule', 'strength', 'form', 'review_status'],
      where: 'id = ?',
      whereArgs: [medicineId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, Map<String, dynamic>>> getMedicinesByIds(
    List<String> medicineIds,
  ) async {
    final unique = medicineIds.toSet().toList();
    if (unique.isEmpty) return {};
    if (kIsWeb) {
      await _ensureWebLoaded();
      return {
        for (final id in unique)
          if (_webMedicines.containsKey(id))
            id: {
              'id': _webMedicines[id]!['id'],
              'molecule': _webMedicines[id]!['molecule'],
              'strength': _webMedicines[id]!['strength'] ?? '',
              'form': _webMedicines[id]!['form'] ?? '',
              'review_status': _webMedicines[id]!['review_status'],
            },
      };
    }
    final db = await database;
    final placeholders = List.filled(unique.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT id, molecule, strength, form, review_status '
      'FROM medicine WHERE id IN ($placeholders)',
      unique,
    );
    return {for (final r in rows) r['id'] as String: r};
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

    final minRank = await _minRank();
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

  /// Returns all curated medicines (with mapped brands & purpose previews) for dataset browsing.
  Future<List<Map<String, dynamic>>> getAllMedicinesCatalog() async {
    final minRank = await _minRank();
    if (kIsWeb) {
      await _ensureWebLoaded();
      final brandsByMed = <String, List<String>>{};
      for (final b in _webBrands) {
        final mid = b['medicine_id'] as String;
        brandsByMed.putIfAbsent(mid, () => <String>[]).add(
              b['brand_display'] as String,
            );
      }
      final list = <Map<String, dynamic>>[];
      for (final m in _webMedicines.values) {
        if ((reviewOrder[m['review_status']] ?? 0) < minRank) continue;
        final content = m['content_json'] as Map<String, dynamic>;
        final purpose = <String, String>{};
        for (final lang in ['en', 'hi', 'kn']) {
          final items = (content[lang] as Map<String, dynamic>?)?['purpose']
              as List<dynamic>?;
          if (items != null && items.isNotEmpty) {
            purpose[lang] =
                (items.first as Map<String, dynamic>)['text'].toString();
          }
        }
        list.add({
          'id': m['id'],
          'molecule': m['molecule'],
          'strength': m['strength'] ?? '',
          'form': m['form'] ?? '',
          'review_status': m['review_status'],
          'brands': brandsByMed[m['id']] ?? const <String>[],
          'purpose': purpose,
        });
      }
      return list;
    }

    final db = await database;
    final medRows = await db.query('medicine');
    final brandRows = await db.query('brand');
    final brandsByMed = <String, List<String>>{};
    for (final b in brandRows) {
      final mid = b['medicine_id'] as String;
      brandsByMed.putIfAbsent(mid, () => <String>[]).add(
            b['brand_display'] as String,
          );
    }

    final list = <Map<String, dynamic>>[];
    for (final m in medRows) {
      if ((reviewOrder[m['review_status']] ?? 0) < minRank) continue;
      final content =
          jsonDecode(m['content_json'] as String) as Map<String, dynamic>;
      final purpose = <String, String>{};
      for (final lang in ['en', 'hi', 'kn']) {
        final items = (content[lang] as Map<String, dynamic>?)?['purpose']
            as List<dynamic>?;
        if (items != null && items.isNotEmpty) {
          purpose[lang] =
              (items.first as Map<String, dynamic>)['text'].toString();
        }
      }
      list.add({
        'id': m['id'],
        'molecule': m['molecule'],
        'strength': m['strength'] ?? '',
        'form': m['form'] ?? '',
        'review_status': m['review_status'],
        'brands': brandsByMed[m['id']] ?? const <String>[],
        'purpose': purpose,
      });
    }
    return list;
  }

  /// Returns all curated interaction pairs for dataset browsing.
  Future<List<Map<String, dynamic>>> getAllInteractionsCatalog() async {
    final minRank = await _minRank();
    if (kIsWeb) {
      await _ensureWebLoaded();
      return [
        for (final row in _webInteractions)
          if ((reviewOrder[row['review_status']] ?? 0) >= minRank)
            {
              ...row,
              'advice_json': row['advice_json'] is String
                  ? row['advice_json']
                  : jsonEncode(row['advice_json']),
            },
      ];
    }

    final db = await database;
    final rows = await db.query('interaction', orderBy: 'severity ASC, id ASC');
    return [
      for (final row in rows)
        if ((reviewOrder[row['review_status']] ?? 0) >= minRank) row,
    ];
  }
}
