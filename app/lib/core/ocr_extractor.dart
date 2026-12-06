import 'matcher.dart';
import 'normalize.dart';

const Set<String> _boilerplateWords = {
  'rx',
  'ip',
  'bp',
  'usp',
  'tab',
  'tabs',
  'tablet',
  'tablets',
  'cap',
  'caps',
  'capsule',
  'capsules',
  'syrup',
  'suspension',
  'drops',
  'drop',
  'inj',
  'injection',
  'solution',
  'cream',
  'ointment',
  'gel',
  'spray',
  'inhaler',
  'powder',
  'mfg',
  'mfd',
  'exp',
  'expiry',
  'mrp',
  'batch',
  'b',
  'no',
  'lot',
  'ltd',
  'pvt',
  'limited',
  'private',
  'pharma',
  'pharmaceuticals',
  'labs',
  'laboratories',
  'healthcare',
  'india',
  'store',
  'cool',
  'dry',
  'place',
  'keep',
  'out',
  'reach',
  'children',
  'dose',
  'dosage',
  'directed',
  'physician',
  'composition',
  'each',
  'contains',
  'film',
  'coated',
  'uncoated',
  'strip',
  'of',
  'for',
  'use',
  'only',
  'schedule',
  'warning',
  'caution',
  'w',
  'v',
};

final RegExp _doseTokenPattern = RegExp(
  r'^\d+(?:\.\d+)?\s*(?:mg|mcg|ug|g|gm|gms|ml|l|iu|%|wv)?$',
);

/// Extract ranked candidate brand strings from noisy multi-line OCR text.
List<String> extractOcrCandidates(String rawOcrText) {
  final trimmed = rawOcrText.trim();
  if (trimmed.isEmpty) return [];

  final seen = <String>{};
  final candidates = <String>[];

  void addCandidate(String c) {
    final norm = normalizeText(c);
    if (norm.length < 3 || seen.contains(norm)) return;
    seen.add(norm);
    candidates.add(norm);
  }

  final lines = trimmed.split(RegExp(r'[\r\n]+'));
  final allFilteredTokens = <String>[];

  for (final line in lines) {
    final lineNorm = normalizeText(line);
    if (lineNorm.isEmpty) continue;

    final rawTokens = lineNorm.split(' ');
    final keptTokens = <String>[];
    final brandCoreTokens = <String>[];

    for (final tok in rawTokens) {
      if (tok.isEmpty) continue;
      if (_boilerplateWords.contains(tok)) continue;
      if (_doseTokenPattern.hasMatch(tok)) {
        // Keep short numeric strength tokens only if paired with a word (e.g. "dolo 650").
        if (RegExp(r'^\d{1,4}$').hasMatch(tok) && keptTokens.isNotEmpty) {
          keptTokens.add(tok);
        }
        continue;
      }
      if (tok.length < 2) continue;
      keptTokens.add(tok);
      if (!RegExp(r'^\d+$').hasMatch(tok)) {
        brandCoreTokens.add(tok);
      }
    }

    if (keptTokens.isNotEmpty) {
      addCandidate(keptTokens.join(' '));
    }
    if (brandCoreTokens.isNotEmpty) {
      addCandidate(brandCoreTokens.join(' '));
      for (final tok in brandCoreTokens) {
        if (tok.length >= 3) {
          addCandidate(tok);
          allFilteredTokens.add(tok);
        }
      }
    }
    // Two-word sliding windows from cleaned tokens (e.g., "dolo 650", "pan 40").
    for (var i = 0; i + 1 < keptTokens.length; i++) {
      addCandidate('${keptTokens[i]} ${keptTokens[i + 1]}');
    }
  }

  if (allFilteredTokens.length >= 2) {
    addCandidate(allFilteredTokens.take(3).join(' '));
  }
  addCandidate(trimmed);

  return candidates;
}

/// Match raw OCR text against the brand table by evaluating extracted candidates.
MatchResult matchOcrText(
  String rawOcrText,
  List<BrandRow> brands,
  MatcherConfig config,
) {
  final candidates = extractOcrCandidates(rawOcrText);
  if (candidates.isEmpty) {
    return matchQuery(rawOcrText, brands, config);
  }

  MatchResult? bestResult;
  var bestTopScore = -1.0;

  for (final cand in candidates) {
    final res = matchQuery(cand, brands, config);
    final topScore = res.candidates.isNotEmpty ? res.candidates.first.score : 0.0;
    if (bestResult == null || topScore > bestTopScore) {
      bestTopScore = topScore;
      bestResult = res;
    }
    if (res.action == 'confirm' && topScore >= 0.98) {
      break;
    }
  }

  return bestResult ?? const MatchResult(action: 'not_found', candidates: []);
}
