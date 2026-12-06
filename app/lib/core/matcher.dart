import 'dart:convert';
import 'dart:math' as math;

import 'normalize.dart';

class MatcherConfig {
  final double confirmScore;
  final double confirmMargin;
  final double notFoundBelow;
  final int topK;

  const MatcherConfig({
    this.confirmScore = 0.90,
    this.confirmMargin = 0.05,
    this.notFoundBelow = 0.60,
    this.topK = 3,
  });

  factory MatcherConfig.fromJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    return MatcherConfig(
      confirmScore: (map['confirm_score'] as num).toDouble(),
      confirmMargin: (map['confirm_margin'] as num).toDouble(),
      notFoundBelow: (map['not_found_below'] as num).toDouble(),
      topK: (map['top_k'] as num).toInt(),
    );
  }
}

class BrandRow {
  final String brandNorm;
  final String brandDisplay;
  final String medicineId;

  const BrandRow({
    required this.brandNorm,
    required this.brandDisplay,
    required this.medicineId,
  });
}

class MatchCandidate {
  final String medicineId;
  final double score;
  final String matchedBrand;

  const MatchCandidate({
    required this.medicineId,
    required this.score,
    required this.matchedBrand,
  });
}

class MatchResult {
  final String action; // "confirm" | "pick" | "not_found"
  final List<MatchCandidate> candidates;

  const MatchResult({
    required this.action,
    required this.candidates,
  });
}

double jaroWinkler(String s1, String s2, {double prefixScale = 0.1}) {
  if (s1 == s2) return 1.0;
  final len1 = s1.length;
  final len2 = s2.length;
  if (len1 == 0 || len2 == 0) return 0.0;

  var matchDistance = (math.max(len1, len2) ~/ 2) - 1;
  if (matchDistance < 0) matchDistance = 0;

  final s1Matches = List<bool>.filled(len1, false);
  final s2Matches = List<bool>.filled(len2, false);
  var matches = 0;

  for (var i = 0; i < len1; i++) {
    final start = math.max(0, i - matchDistance);
    final end = math.min(i + matchDistance + 1, len2);
    for (var j = start; j < end; j++) {
      if (s2Matches[j] || s1[i] != s2[j]) continue;
      s1Matches[i] = true;
      s2Matches[j] = true;
      matches++;
      break;
    }
  }

  if (matches == 0) return 0.0;

  var transpositions = 0;
  var k = 0;
  for (var i = 0; i < len1; i++) {
    if (!s1Matches[i]) continue;
    while (!s2Matches[k]) {
      k++;
    }
    if (s1[i] != s2[k]) transpositions++;
    k++;
  }

  final jaro = (matches / len1 +
          matches / len2 +
          (matches - transpositions / 2.0) / matches) /
      3.0;

  var prefix = 0;
  final limit = math.min(4, math.min(len1, len2));
  for (var i = 0; i < limit; i++) {
    if (s1[i] == s2[i]) {
      prefix++;
    } else {
      break;
    }
  }

  return jaro + prefix * prefixScale * (1.0 - jaro);
}

int levenshtein(String s1, String s2) {
  if (s1 == s2) return 0;
  if (s1.isEmpty) return s2.length;
  if (s2.isEmpty) return s1.length;

  var prev = List<int>.generate(s2.length + 1, (i) => i);
  for (var i = 1; i <= s1.length; i++) {
    final curr = List<int>.filled(s2.length + 1, 0);
    curr[0] = i;
    for (var j = 1; j <= s2.length; j++) {
      final cost = s1[i - 1] == s2[j - 1] ? 0 : 1;
      curr[j] = math.min(
        curr[j - 1] + 1,
        math.min(prev[j] + 1, prev[j - 1] + cost),
      );
    }
    prev = curr;
  }
  return prev.last;
}

double matchScore(String aNorm, String bNorm) {
  final maxLen = math.max(aNorm.length, bNorm.length);
  if (maxLen == 0) return 1.0;
  final jw = jaroWinkler(aNorm, bNorm);
  final levSim = 1.0 - (levenshtein(aNorm, bNorm) / maxLen);
  return 0.5 * jw + 0.5 * levSim;
}

MatchResult matchQuery(
  String query,
  List<BrandRow> brands,
  MatcherConfig config,
) {
  final qNorm = normalizeText(query);
  if (qNorm.isEmpty) {
    return const MatchResult(action: 'not_found', candidates: []);
  }

  final bestByMed = <String, MatchCandidate>{};
  for (final row in brands) {
    final score = matchScore(qNorm, row.brandNorm);
    final prev = bestByMed[row.medicineId];
    if (prev == null || score > prev.score) {
      bestByMed[row.medicineId] = MatchCandidate(
        medicineId: row.medicineId,
        score: score,
        matchedBrand: row.brandDisplay,
      );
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
