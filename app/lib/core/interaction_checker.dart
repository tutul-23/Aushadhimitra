import 'db_service.dart';
import 'matcher.dart';
import 'ocr_extractor.dart';

class DuplicateIngredientAlert {
  final String molecule;
  final List<String> medicineIds;

  const DuplicateIngredientAlert({
    required this.molecule,
    required this.medicineIds,
  });
}

class RegimenCheckReport {
  final List<String> medicineIds;
  final Map<String, Map<String, dynamic>> medicineDetails;
  final int pairsChecked;
  final List<DuplicateIngredientAlert> duplicates;
  final List<Map<String, dynamic>> interactions;

  const RegimenCheckReport({
    required this.medicineIds,
    required this.medicineDetails,
    required this.pairsChecked,
    required this.duplicates,
    required this.interactions,
  });

  String get overallSeverity {
    if (medicineIds.length < 2) return 'insufficient';
    if (interactions.any((i) => i['severity'] == 'major')) return 'major';
    if (interactions.isNotEmpty || duplicates.isNotEmpty) return 'moderate';
    return 'clear';
  }
}

/// Deterministic multi-medicine screening:
/// 1. Detects duplicate active ingredients across different medicines.
/// 2. Checks all unique molecule pairs (n*(n-1)/2) against curated interactions.
Future<RegimenCheckReport> analyzeMedicineRegimen(
  DbService db,
  List<String> medicineIds,
) async {
  final uniqueIds = medicineIds.toSet().toList();
  final details = await db.getMedicinesByIds(uniqueIds);

  final byMolecule = <String, List<String>>{};
  for (final id in uniqueIds) {
    final mol = (details[id]?['molecule'] as String?)?.trim().toLowerCase();
    if (mol != null && mol.isNotEmpty) {
      byMolecule.putIfAbsent(mol, () => <String>[]).add(id);
    }
  }

  final duplicates = <DuplicateIngredientAlert>[
    for (final entry in byMolecule.entries)
      if (entry.value.length > 1)
        DuplicateIngredientAlert(
          molecule: entry.key,
          medicineIds: entry.value,
        ),
  ];

  final interactions = await db.findInteractions(uniqueIds);
  interactions.sort((a, b) {
    final sa = a['severity'] == 'major' ? 0 : 1;
    final sb = b['severity'] == 'major' ? 0 : 1;
    if (sa != sb) return sa.compareTo(sb);
    return (a['id'] ?? '').toString().compareTo((b['id'] ?? '').toString());
  });

  final n = uniqueIds.length;
  final pairs = n >= 2 ? (n * (n - 1)) ~/ 2 : 0;

  return RegimenCheckReport(
    medicineIds: uniqueIds,
    medicineDetails: details,
    pairsChecked: pairs,
    duplicates: duplicates,
    interactions: interactions,
  );
}

/// Parses comma/newline/plus-separated medicine names and returns best matches.
List<MatchCandidate> matchMultipleMedicineInputs(
  String rawInput,
  List<BrandRow> brands,
  MatcherConfig config,
) {
  final parts = rawInput
      .split(RegExp(r'[,;\n+]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();

  final matched = <MatchCandidate>[];
  final seenIds = <String>{};

  for (final part in parts) {
    var res = matchQuery(part, brands, config);
    if (res.action == 'not_found') {
      res = matchOcrText(part, brands, config);
    }
    if (res.action != 'not_found' && res.candidates.isNotEmpty) {
      final top = res.candidates.first;
      if (seenIds.add(top.medicineId)) {
        matched.add(top);
      }
    }
  }
  return matched;
}
