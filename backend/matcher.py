"""Medicine brand matcher implementing the AushadhiMitra shared contract."""

from __future__ import annotations

import json
import sqlite3
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

from normalize import normalize_text


@dataclass(frozen=True)
class MatcherConfig:
    confirm_score: float = 0.90
    confirm_margin: float = 0.05
    not_found_below: float = 0.60
    top_k: int = 3

    @classmethod
    def from_file(cls, path: Path) -> "MatcherConfig":
        with path.open("r", encoding="utf-8") as f:
            data = json.load(f)
        return cls(
            confirm_score=float(data["confirm_score"]),
            confirm_margin=float(data["confirm_margin"]),
            not_found_below=float(data["not_found_below"]),
            top_k=int(data["top_k"]),
        )


@dataclass(frozen=True)
class MatchCandidate:
    medicine_id: str
    score: float
    matched_brand: str


@dataclass(frozen=True)
class MatchResult:
    action: str  # "confirm" | "pick" | "not_found"
    candidates: list[MatchCandidate]


def jaro_winkler(s1: str, s2: str, prefix_scale: float = 0.1) -> float:
    """Standard Jaro-Winkler similarity in [0.0, 1.0]."""
    if s1 == s2:
        return 1.0
    len1, len2 = len(s1), len(s2)
    if len1 == 0 or len2 == 0:
        return 0.0

    match_distance = max(len1, len2) // 2 - 1
    if match_distance < 0:
        match_distance = 0

    s1_matches = [False] * len1
    s2_matches = [False] * len2
    matches = 0

    for i in range(len1):
        start = max(0, i - match_distance)
        end = min(i + match_distance + 1, len2)
        for j in range(start, end):
            if s2_matches[j] or s1[i] != s2[j]:
                continue
            s1_matches[i] = True
            s2_matches[j] = True
            matches += 1
            break

    if matches == 0:
        return 0.0

    transpositions = 0
    k = 0
    for i in range(len1):
        if not s1_matches[i]:
            continue
        while not s2_matches[k]:
            k += 1
        if s1[i] != s2[k]:
            transpositions += 1
        k += 1

    jaro = (
        matches / len1
        + matches / len2
        + (matches - transpositions / 2.0) / matches
    ) / 3.0

    prefix = 0
    for c1, c2 in zip(s1, s2):
        if c1 == c2 and prefix < 4:
            prefix += 1
        else:
            break

    return jaro + prefix * prefix_scale * (1.0 - jaro)


def levenshtein(s1: str, s2: str) -> int:
    """Standard Levenshtein edit distance."""
    if s1 == s2:
        return 0
    if not s1:
        return len(s2)
    if not s2:
        return len(s1)

    prev = list(range(len(s2) + 1))
    for i, c1 in enumerate(s1, start=1):
        curr = [i]
        for j, c2 in enumerate(s2, start=1):
            cost = 0 if c1 == c2 else 1
            curr.append(min(curr[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost))
        prev = curr
    return prev[-1]


def match_score(a_norm: str, b_norm: str) -> float:
    """Contract formula:
    0.5 * jaro_winkler(a, b) + 0.5 * (1 - levenshtein(a, b) / max(len(a), len(b)))
    """
    max_len = max(len(a_norm), len(b_norm))
    if max_len == 0:
        return 1.0
    jw = jaro_winkler(a_norm, b_norm)
    lev_sim = 1.0 - (levenshtein(a_norm, b_norm) / max_len)
    return 0.5 * jw + 0.5 * lev_sim


def match_query(
    query: str,
    brands: Iterable[tuple[str, str, str]],
    config: MatcherConfig,
) -> MatchResult:
    """Match a raw query against (brand_norm, brand_display, medicine_id) rows."""
    q_norm = normalize_text(query)
    if not q_norm:
        return MatchResult(action="not_found", candidates=[])

    best_by_med: dict[str, MatchCandidate] = {}
    for brand_norm, brand_display, medicine_id in brands:
        score = match_score(q_norm, brand_norm)
        prev = best_by_med.get(medicine_id)
        if prev is None or score > prev.score:
            best_by_med[medicine_id] = MatchCandidate(
                medicine_id=medicine_id,
                score=score,
                matched_brand=brand_display,
            )

    ranked = sorted(
        best_by_med.values(),
        key=lambda c: (-c.score, c.medicine_id),
    )[: config.top_k]

    if not ranked or ranked[0].score < config.not_found_below:
        return MatchResult(action="not_found", candidates=ranked)

    best = ranked[0].score
    second = ranked[1].score if len(ranked) > 1 else 0.0
    if best >= config.confirm_score and (best - second) >= config.confirm_margin:
        action = "confirm"
    else:
        action = "pick"

    return MatchResult(action=action, candidates=ranked)


def match_query_db(query: str, db_path: Path, config: MatcherConfig) -> MatchResult:
    conn = sqlite3.connect(str(db_path))
    try:
        rows = conn.execute(
            "SELECT brand_norm, brand_display, medicine_id FROM brand"
        ).fetchall()
    finally:
        conn.close()
    return match_query(query, rows, config)
