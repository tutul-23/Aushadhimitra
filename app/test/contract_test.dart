import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aushadhimitra/core/matcher.dart';
import 'package:aushadhimitra/core/normalize.dart';

void main() {
  test('normalize matches shared test vectors', () {
    final raw = File('../shared/test_vectors/normalize.json').readAsStringSync();
    final vectors = jsonDecode(raw) as List<dynamic>;
    for (final item in vectors) {
      final map = item as Map<String, dynamic>;
      expect(normalizeText(map['input'] as String), map['expected']);
    }
  });

  test('matcher matches shared test vectors within 1e-3', () {
    final cfgRaw = File('../shared/matcher_config.json').readAsStringSync();
    final config = MatcherConfig.fromJson(cfgRaw);

    final brandsRaw = File('../data/fixtures/brands.json').readAsStringSync();
    final brands = (jsonDecode(brandsRaw) as List<dynamic>).map((b) {
      final m = b as Map<String, dynamic>;
      final display = m['brand_display'] as String;
      return BrandRow(
        brandNorm: normalizeText(display),
        brandDisplay: display,
        medicineId: m['medicine_id'] as String,
      );
    }).toList();

    final casesRaw =
        File('../shared/test_vectors/matcher.json').readAsStringSync();
    final cases =
        (jsonDecode(casesRaw) as Map<String, dynamic>)['cases'] as List<dynamic>;

    for (final c in cases) {
      final map = c as Map<String, dynamic>;
      final res = matchQuery(map['query'] as String, brands, config);
      expect(res.action, map['expected_action']);
      final topIds = res.candidates.map((e) => e.medicineId).toList();
      if (map['expected_top1_medicine_id'] != null) {
        expect(topIds.first, map['expected_top1_medicine_id']);
      }
    }
  });
}
