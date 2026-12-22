import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:aushadhimitra/core/api_service.dart';
import 'package:aushadhimitra/core/app_strings.dart';
import 'package:aushadhimitra/core/interaction_checker.dart';
import 'package:aushadhimitra/core/matcher.dart';
import 'package:aushadhimitra/core/normalize.dart';
import 'package:aushadhimitra/core/ocr_extractor.dart';
import 'package:aushadhimitra/core/speech_formatter.dart';

void main() {
  test('OCR candidate extraction strips boilerplate and matches 300-med catalog', () {
    final cfgRaw = File('../shared/matcher_config.json').readAsStringSync();
    final config = MatcherConfig.fromJson(cfgRaw);

    final brandsRaw = File('assets/catalog/brands.json').readAsStringSync();
    final brands = (jsonDecode(brandsRaw) as List<dynamic>).map((b) {
      final m = b as Map<String, dynamic>;
      final display = m['brand_display'] as String;
      return BrandRow(
        brandNorm: normalizeText(display),
        brandDisplay: display,
        medicineId: m['medicine_id'] as String,
      );
    }).toList();

    final ocrSamples = {
      'Rx\nDOLO 500 TABLET IP\nMICRO LABS LTD\nMRP Rs 30.00': 'med_paracetamol',
      'Dolo 500 tablets': 'med_paracetamol',
      'DOLO-650\nEach uncoated tablet contains Paracetamol IP 650mg\nStore in a cool dark dry place\nGel\nMicro Labs Ltd': 'med_paracetamol',
      'Azithral Tablet 500mg\nStrip of 5 tablets\nKeep out of reach of children': 'med_azithromycin',
      'PAN 40 TABLET\nAlkem Laboratories Ltd\nBatch No 1234': 'med_pantoprazole',
      'Ecosprin-75\nAspirin Gastro-resistant Tablets IP\nProtect from moisture': 'med_aspirin',
    };

    for (final entry in ocrSamples.entries) {
      final res = matchOcrText(entry.key, brands, config);
      expect(res.candidates, isNotEmpty, reason: 'Failed on ${entry.key}');
      expect(res.candidates.first.medicineId, entry.value);
    }
  });

  test('catalog has 300 medicines and 60 interaction pairs', () {
    final meds =
        jsonDecode(File('assets/catalog/medicines.json').readAsStringSync())
            as List<dynamic>;
    final inters =
        jsonDecode(File('assets/catalog/interactions.json').readAsStringSync())
            as List<dynamic>;
    expect(meds.length, 300);
    expect(inters.length, 60);
    final firstContent = meds.first['content_json'] as Map<String, dynamic>;
    expect(firstContent.keys, containsAll(['en', 'hi', 'kn']));
    final firstAdvice = inters.first['advice_json'] as Map<String, dynamic>;
    expect(firstAdvice.keys, containsAll(['en', 'hi', 'kn']));
  });

  test('MockExplainClient serves shared explain_examples.json', () async {
    final raw =
        File('../shared/test_vectors/explain_examples.json').readAsStringSync();
    final decoded = (jsonDecode(raw) as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, v as Map<String, dynamic>),
    );
    final client = MockExplainClient(decoded);
    final res = await client.explain('med_testamol_500', 'en');
    expect(res['mode'], 'llm');
    expect(res['sections'], isA<Map<String, dynamic>>());
  });

  test('multi-medicine comma input matches multiple distinct medicines', () {
    final cfgRaw = File('../shared/matcher_config.json').readAsStringSync();
    final config = MatcherConfig.fromJson(cfgRaw);
    final brandsRaw = File('assets/catalog/brands.json').readAsStringSync();
    final brands = (jsonDecode(brandsRaw) as List<dynamic>).map((b) {
      final m = b as Map<String, dynamic>;
      final display = m['brand_display'] as String;
      return BrandRow(
        brandNorm: normalizeText(display),
        brandDisplay: display,
        medicineId: m['medicine_id'] as String,
      );
    }).toList();

    final matches = matchMultipleMedicineInputs(
      'Ecosprin 75 Tablet, Warfarin, Atorva Tablet',
      brands,
      config,
    );
    expect(
      matches.map((m) => m.medicineId).toList(),
      ['med_aspirin', 'med_warfarin', 'med_atorvastatin'],
    );
  });

  test('humanizeForSpeech expands units and builds EN/HI/KN scripts', () {
    expect(
      humanizeForSpeech('Take 500mg once daily; e.g. after food'),
      'Take 500 milligrams once daily, for example after food',
    );
    final sections = {
      'purpose': [
        {'text': 'Relieves mild fever.', 'source_id': 'SRC_01'}
      ],
    };
    for (final lang in ['en', 'hi', 'kn']) {
      final script = buildHumanizedMedicineScript(
        lang: lang,
        brandDisplay: 'Dolo 500',
        medInfo: {'molecule': 'paracetamol', 'strength': '500mg', 'form': 'tablet'},
        interactionAlerts: [],
        sections: sections,
      );
      expect(script, contains('Dolo 500'));
      expect(script, contains('paracetamol'));
    }
  });

  test('AppStrings provides EN, HI, and KN translations for UI keys', () {
    for (final key in [
      'app_title',
      'subtitle',
      'hero_desc',
      'scan_camera_title',
      'scan_gallery_title',
      'or_search',
      'find_medicine',
      'browse_dataset',
      'check_multiple',
      'disclaimer',
      'purpose',
      'timing',
      'precautions',
      'warning_signs',
      'multi_results_title',
      'add_more_photos',
      'speak_all_meds',
      'confirm_all_shown',
      'photos_breakdown_title',
      'multi_interaction_heading',
    ]) {
      final en = AppStrings.t('en', key);
      final hi = AppStrings.t('hi', key);
      final kn = AppStrings.t('kn', key);
      expect(en, isNotEmpty);
      expect(hi, isNotEmpty);
      expect(kn, isNotEmpty);
      if (key != 'app_title') {
        expect(hi, isNot(equals(en)), reason: 'Missing HI translation for $key');
        expect(kn, isNot(equals(en)), reason: 'Missing KN translation for $key');
      }
    }
  });

  test('matchAllMedicinesInOcrText detects multiple distinct medicines cleanly', () {
    final cfgRaw = File('../shared/matcher_config.json').readAsStringSync();
    final config = MatcherConfig.fromJson(cfgRaw);

    final brandsRaw = File('assets/catalog/brands.json').readAsStringSync();
    final brands = (jsonDecode(brandsRaw) as List<dynamic>).map((b) {
      final m = b as Map<String, dynamic>;
      final display = m['brand_display'] as String;
      return BrandRow(
        brandNorm: normalizeText(display),
        brandDisplay: display,
        medicineId: m['medicine_id'] as String,
      );
    }).toList();

    // Noisy single strip must stay 1 medicine (no false positives from boilerplate).
    final single = matchAllMedicinesInOcrText(
      'DOLO-650\nEach uncoated tablet contains Paracetamol IP 650mg\n'
      'Store in a cool dark dry place\nGel\nDr. Reddy\'s Laboratories\nMicro Labs Ltd',
      brands,
      config,
    );
    expect(single.map((r) => r.candidates.first.medicineId).toList(),
        ['med_paracetamol']);

    // Multiple strips / medicines in one photo return all distinct medicines.
    final multi = matchAllMedicinesInOcrText(
      'Rx\nDolo 650 Tablet\nAzithral 500mg\nPAN 40\nAlkem Laboratories Ltd',
      brands,
      config,
    );
    expect(
      multi.map((r) => r.candidates.first.medicineId).toSet(),
      {'med_paracetamol', 'med_azithromycin', 'med_pantoprazole'},
    );

    // Slight OCR typo on one of multiple medicines still detects all 3.
    final multiTypo = matchAllMedicinesInOcrText(
      'Dolo 500\nAzlthral 500\nPAN 40',
      brands,
      config,
    );
    expect(
      multiTypo.map((r) => r.candidates.first.medicineId).toSet(),
      {'med_paracetamol', 'med_azithromycin', 'med_pantoprazole'},
    );

    // Comma-separated list in one OCR block detects all distinct medicines.
    final multiRx = matchAllMedicinesInOcrText(
      'Ecosprin 75, Warfarin, Atorva 10, Stamlo 5',
      brands,
      config,
    );
    expect(
      multiRx.map((r) => r.candidates.first.medicineId).toSet(),
      {'med_aspirin', 'med_warfarin', 'med_atorvastatin', 'med_amlodipine'},
    );
  });
}
