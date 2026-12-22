import 'dart:math' as math;

import 'matcher.dart';
import 'normalize.dart';

const Set<String> _boilerplateWords = {
  'rx',
  'ip',
  'bp',
  'usp',
  'nf',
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
  'oral',
  'dt',
  'sr',
  'er',
  'cr',
  'mr',
  'xl',
  'ds',
  'mfg',
  'mfd',
  'exp',
  'expiry',
  'mrp',
  'rs',
  'batch',
  'b',
  'no',
  'lot',
  'lic',
  'ltd',
  'pvt',
  'limited',
  'private',
  'pharma',
  'pharmaceutical',
  'pharmaceuticals',
  'labs',
  'laboratories',
  'healthcare',
  'lifesciences',
  'india',
  'marketed',
  'manufactured',
  'store',
  'cool',
  'dry',
  'dark',
  'place',
  'protect',
  'moisture',
  'light',
  'keep',
  'out',
  'reach',
  'children',
  'dose',
  'dosage',
  'directed',
  'physician',
  'doctor',
  'medical',
  'practitioner',
  'registered',
  'retail',
  'prescription',
  'composition',
  'each',
  'contains',
  'uncoated',
  'coated',
  'film',
  'strip',
  'blister',
  'pack',
  'of',
  'for',
  'use',
  'only',
  'schedule',
  'warning',
  'caution',
  'not',
  'sold',
  'without',
  'excipients',
  'colour',
  'color',
  'titanium',
  'dioxide',
  'approved',
  'flavour',
  'flavored',
  'equivalent',
  'eq',
  'qs',
  'acid',
  'sodium',
  'potassium',
  'calcium',
  'hydrochloride',
  'hcl',
  'maleate',
  'citrate',
  'sulphate',
  'sulfate',
  'phosphate',
  'monohydrate',
  'trihydrate',
  'w',
  'v',
  'date',
  'taxes',
  'incl',
  'above',
  'below',
  'temperature',
  'direct',
  'sunlight',
  'swallow',
  'whole',
  'crush',
  'chew',
  'gastro',
  'resistant',
  'reddy',
  'reddys',
  'alembic',
  'alkem',
  'cipla',
  'zydus',
  'lupin',
  'intas',
  'torrent',
  'glenmark',
  'macleods',
  'ranbaxy',
  'sanofi',
  'novartis',
  'pfizer',
  'abbott',
  'bayer',
  'astrazeneca',
  'mumbai',
  'delhi',
  'bangalore',
  'ahmedabad',
  'hyderabad',
  'price',
  'all',
};

const Set<String> _formSuffixTokens = {
  'tablet',
  'tablets',
  'capsule',
  'capsules',
  'syrup',
  'suspension',
  'drops',
  'drop',
  'injection',
  'solution',
  'cream',
  'ointment',
  'gel',
  'spray',
  'inhaler',
  'powder',
  'oral',
  'dt',
  'sr',
  'er',
  'ge',
};

final RegExp _doseTokenPattern = RegExp(
  r'^\d+(?:\.\d+)?\s*(?:mg|mcg|ug|g|gm|gms|ml|l|iu|%|wv)?$',
);

String _stripFormSuffixes(String norm) {
  final tokens = norm
      .split(' ')
      .where((t) => t.isNotEmpty && !_formSuffixTokens.contains(t))
      .toList();
  return tokens.isEmpty ? norm : tokens.join(' ');
}

class _OcrCandidate {
  final String text;
  final double weight;
  const _OcrCandidate(this.text, this.weight);
}

/// Extract ranked candidate brand strings from noisy multi-line OCR text.
List<String> extractOcrCandidates(String rawOcrText) {
  return _extractWeightedCandidates(rawOcrText).map((c) => c.text).toList();
}

List<_OcrCandidate> _extractWeightedCandidates(String rawOcrText) {
  final trimmed = rawOcrText.trim();
  if (trimmed.isEmpty) return [];

  final bestWeightByText = <String, double>{};

  void addCandidate(String raw, double weight) {
    final norm = normalizeText(raw);
    if (norm.length < 4) return;
    // Reject pure numeric strings like "500" or "2026".
    if (RegExp(r'^[\d\s]+$').hasMatch(norm)) return;
    final prev = bestWeightByText[norm];
    if (prev == null || weight > prev) {
      bestWeightByText[norm] = weight;
    }
  }

  final lines = trimmed
      .split(RegExp(r'[\r\n,;]+'))
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();

  for (var lineIdx = 0; lineIdx < lines.length; lineIdx++) {
    final lineNorm = normalizeText(lines[lineIdx]);
    if (lineNorm.isEmpty) continue;
    // Earlier lines (larger/top-ranked OCR lines) get a slight priority boost.
    final lineBoost = lineIdx < 3 ? 1.0 : 0.94;

    final rawTokens = lineNorm.split(' ');
    final keptTokens = <String>[];
    final brandCoreTokens = <String>[];

    for (final tok in rawTokens) {
      if (tok.isEmpty) continue;
      if (_boilerplateWords.contains(tok)) continue;
      if (_doseTokenPattern.hasMatch(tok)) {
        // Keep short numeric strength tokens only when paired with a brand word (e.g. "dolo 650").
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
      // Full cleaned line (1-3 tokens is most likely a brand title).
      final weight = keptTokens.length <= 3 ? 1.0 * lineBoost : 0.90 * lineBoost;
      addCandidate(keptTokens.take(4).join(' '), weight);
    }

    if (brandCoreTokens.isNotEmpty) {
      addCandidate(brandCoreTokens.take(3).join(' '), 0.98 * lineBoost);
    }

    // Two-word sliding windows (e.g., "dolo 650", "pan 40", "stamlo 5").
    for (var i = 0; i + 1 < keptTokens.length; i++) {
      addCandidate('${keptTokens[i]} ${keptTokens[i + 1]}', 1.0 * lineBoost);
    }

    // Standalone brand words: require >= 4 chars so 3-char noise never hijacks.
    for (final tok in brandCoreTokens) {
      if (tok.length >= 5) {
        addCandidate(tok, 0.95 * lineBoost);
      } else if (tok.length == 4) {
        addCandidate(tok, 0.88 * lineBoost);
      }
    }
  }

  final out = [
    for (final entry in bestWeightByText.entries)
      _OcrCandidate(entry.key, entry.value),
  ]..sort((a, b) => b.weight.compareTo(a.weight));

  return out;
}

/// Multi-signal fuzzy matching over noisy OCR text:
/// strips dosage-form suffixes on brands, weights multi-word/top lines higher,
/// and aggregates top candidates across the entire strip so noise tokens cannot hijack.
MatchResult matchOcrText(
  String rawOcrText,
  List<BrandRow> brands,
  MatcherConfig config,
) {
  final candidates = _extractWeightedCandidates(rawOcrText);
  if (candidates.isEmpty) {
    return matchQuery(rawOcrText, brands, config);
  }

  final coreBrands = <(BrandRow row, String core)>[
    for (final row in brands) (row, _stripFormSuffixes(row.brandNorm)),
  ];

  final bestByMed = <String, MatchCandidate>{};

  for (final cand in candidates.take(28)) {
    final qNorm = cand.text;
    for (final entry in coreBrands) {
      final row = entry.$1;
      final core = entry.$2;
      final rawScore = matchScore(qNorm, row.brandNorm);
      final coreScore = core.isNotEmpty ? matchScore(qNorm, core) : 0.0;
      final weighted = math.max(rawScore, coreScore) * cand.weight;

      final prev = bestByMed[row.medicineId];
      if (prev == null || weighted > prev.score) {
        bestByMed[row.medicineId] = MatchCandidate(
          medicineId: row.medicineId,
          score: weighted,
          matchedBrand: row.brandDisplay,
        );
      }
    }
  }

  final ranked = bestByMed.values.toList()
    ..sort((a, b) {
      final cmp = b.score.compareTo(a.score);
      return cmp != 0 ? cmp : a.medicineId.compareTo(b.medicineId);
    });

  final top = ranked.take(config.topK).toList();
  if (top.isEmpty || top.first.score < config.notFoundBelow) {
    return MatchResult(action: 'not_found', candidates: top);
  }

  final best = top.first.score;
  final second = top.length > 1 ? top[1].score : 0.0;
  final action =
      (best >= config.confirmScore && (best - second) >= config.confirmMargin)
          ? 'confirm'
          : 'pick';

  return MatchResult(action: action, candidates: top);
}

class _CandidateHit {
  final String candidateText;
  final double weight;
  final List<MatchCandidate> topCandidates;

  const _CandidateHit({
    required this.candidateText,
    required this.weight,
    required this.topCandidates,
  });
}

/// Detects ALL distinct medicines mentioned in a single OCR text block
/// (for example: multiple medicine strips side by side or a prescription).
/// Keeps single-strip results noise-free by requiring a stricter threshold
/// for additional matches beyond the primary match.
List<MatchResult> matchAllMedicinesInOcrText(
  String rawOcrText,
  List<BrandRow> brands,
  MatcherConfig config, {
  int maxResults = 10,
  double extraMatchThreshold = 0.86,
}) {
  final trimmed = rawOcrText.trim();
  if (trimmed.isEmpty || brands.isEmpty) return [];

  final candidates = _extractWeightedCandidates(trimmed);
  if (candidates.isEmpty) {
    final single = matchQuery(trimmed, brands, config);
    return single.action == 'not_found' ? [] : [single];
  }

  final coreBrands = <(BrandRow row, String core)>[
    for (final row in brands) (row, _stripFormSuffixes(row.brandNorm)),
  ];

  final hits = <_CandidateHit>[];
  for (final cand in candidates.take(80)) {
    final qNorm = cand.text;
    final bestByMed = <String, MatchCandidate>{};

    for (final entry in coreBrands) {
      final row = entry.$1;
      final core = entry.$2;
      final rawScore = matchScore(qNorm, row.brandNorm);
      final coreScore = core.isNotEmpty ? matchScore(qNorm, core) : 0.0;
      final bestScore = math.max(rawScore, coreScore);

      final prev = bestByMed[row.medicineId];
      if (prev == null || bestScore > prev.score) {
        bestByMed[row.medicineId] = MatchCandidate(
          medicineId: row.medicineId,
          score: bestScore,
          matchedBrand: row.brandDisplay,
        );
      }
    }

    final ranked = bestByMed.values.toList()
      ..sort((a, b) {
        final cmp = b.score.compareTo(a.score);
        return cmp != 0 ? cmp : a.medicineId.compareTo(b.medicineId);
      });

    if (ranked.isNotEmpty && ranked.first.score >= config.notFoundBelow) {
      hits.add(
        _CandidateHit(
          candidateText: qNorm,
          weight: cand.weight,
          topCandidates: ranked.take(config.topK).toList(),
        ),
      );
    }
  }

  if (hits.isEmpty) {
    final fallback = matchOcrText(trimmed, brands, config);
    return fallback.action == 'not_found' ? [] : [fallback];
  }

  // Prefer strongest raw match, then OCR line/token weight, then longer phrase.
  hits.sort((a, b) {
    final scoreCmp =
        b.topCandidates.first.score.compareTo(a.topCandidates.first.score);
    if (scoreCmp != 0) return scoreCmp;
    final weightCmp = b.weight.compareTo(a.weight);
    if (weightCmp != 0) return weightCmp;
    final lenCmp = b.candidateText.length.compareTo(a.candidateText.length);
    if (lenCmp != 0) return lenCmp;
    return a.topCandidates.first.medicineId
        .compareTo(b.topCandidates.first.medicineId);
  });

  final results = <MatchResult>[];
  final seenMedIds = <String>{};
  final usedCandidateTexts = <String>[];

  for (final hit in hits) {
    if (results.length >= maxResults) break;
    final top = hit.topCandidates;
    final best = top.first;
    if (seenMedIds.contains(best.medicineId)) continue;

    final isExtra = results.isNotEmpty;
    if (isExtra) {
      if (best.score < extraMatchThreshold || hit.candidateText.length < 4) {
        continue;
      }
      // Guard against short single-word label noise fuzzy-matching a brand.
      final isSingleWord = !hit.candidateText.contains(' ');
      if (isSingleWord && hit.candidateText.length <= 5 && best.score < 0.90) {
        continue;
      }
    }

    // Avoid counting overlapping substrings of an already-accepted medicine.
    final overlaps = usedCandidateTexts.any(
      (used) =>
          hit.candidateText.contains(used) || used.contains(hit.candidateText),
    );
    if (overlaps) continue;

    final secondScore = top.length > 1 ? top[1].score : 0.0;
    final action = (best.score >= config.confirmScore &&
            (best.score - secondScore) >= config.confirmMargin)
        ? 'confirm'
        : 'pick';

    seenMedIds.add(best.medicineId);
    usedCandidateTexts.add(hit.candidateText);
    results.add(MatchResult(action: action, candidates: top));
  }

  return results;
}
