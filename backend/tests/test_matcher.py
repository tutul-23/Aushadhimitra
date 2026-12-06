"""Unit tests for Phase A2 Python reference matcher and normalisation."""

from __future__ import annotations

import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(REPO_ROOT / "backend"))

from matcher import MatcherConfig, match_query, match_query_db, match_score  # noqa: E402
from normalize import normalize_text  # noqa: E402

FIXTURE_DB = REPO_ROOT / "data" / "aushadhimitra.fixture.db"
SHARED_DIR = REPO_ROOT / "shared"


def test_normalize_vectors_exact() -> None:
    vectors = json.loads((SHARED_DIR / "test_vectors" / "normalize.json").read_text("utf-8"))
    for case in vectors:
        assert normalize_text(case["input"]) == case["expected"]


def test_match_score_tolerance() -> None:
    # Exact match -> 1.0 within 1e-3
    assert abs(match_score("testamol 500", "testamol 500") - 1.0) <= 1e-3
    # Empty vs empty -> 1.0
    assert abs(match_score("", "") - 1.0) <= 1e-3
    # Single char typo in 12-char string should be high but < 1.0
    s = match_score("testamol 500", "testamol 501")
    assert 0.85 <= s < 1.0


def test_matcher_vectors_and_boundaries() -> None:
    config = MatcherConfig.from_file(SHARED_DIR / "matcher_config.json")
    data = json.loads((SHARED_DIR / "test_vectors" / "matcher.json").read_text("utf-8"))
    for case in data["cases"]:
        res = match_query_db(case["query"], FIXTURE_DB, config)
        assert res.action == case["expected_action"]
        top_ids = [c.medicine_id for c in res.candidates]
        if case["expected_top1_medicine_id"] is None:
            assert res.action == "not_found"
        else:
            assert top_ids[0] == case["expected_top1_medicine_id"]
            for expected_id in case["expected_in_top3"]:
                assert expected_id in top_ids

    # Boundary: best >= 0.90 but margin < 0.05 -> "pick"
    brands = [
        ("alpha 100", "Alpha 100", "med_1"),
        ("alpha 101", "Alpha 101", "med_2"),
    ]
    res = match_query("Alpha 100", brands, config)
    assert res.action == "confirm"  # 1.0 vs ~0.928 -> margin > 0.05

    # Two identical normalised brands for different meds -> margin 0 -> pick
    tied = [
        ("beta 10", "Beta 10", "med_a"),
        ("beta 10", "Beta-10", "med_b"),
    ]
    res_tie = match_query("Beta 10", tied, config)
    assert res_tie.action == "pick"
