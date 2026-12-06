"""Contract compliance tests for AushadhiMitra backend, matcher, and DB."""

from __future__ import annotations

import json
import logging
import sys
from pathlib import Path

from fastapi.testclient import TestClient

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
BACKEND_DIR = REPO_ROOT / "backend"
SHARED_DIR = REPO_ROOT / "shared"
DATA_DIR = REPO_ROOT / "data"

sys.path.insert(0, str(BACKEND_DIR))

from app import DISCLAIMER, UpstreamLLMError, create_app  # noqa: E402
from interactions import find_interactions  # noqa: E402
from matcher import MatcherConfig, match_query_db  # noqa: E402
from normalize import normalize_text  # noqa: E402

FIXTURE_DB = DATA_DIR / "aushadhimitra.fixture.db"


def test_normalize_vectors() -> None:
    vectors = json.loads((SHARED_DIR / "test_vectors" / "normalize.json").read_text("utf-8"))
    for case in vectors:
        assert normalize_text(case["input"]) == case["expected"]


def test_matcher_vectors() -> None:
    config = MatcherConfig.from_file(SHARED_DIR / "matcher_config.json")
    data = json.loads((SHARED_DIR / "test_vectors" / "matcher.json").read_text("utf-8"))
    for case in data["cases"]:
        res = match_query_db(case["query"], FIXTURE_DB, config)
        assert res.action == case["expected_action"], f"Failed on {case['query']}"
        top_ids = [c.medicine_id for c in res.candidates]
        if case["expected_top1_medicine_id"] is None:
            assert res.action == "not_found"
        else:
            assert top_ids[0] == case["expected_top1_medicine_id"]
            for expected_id in case["expected_in_top3"]:
                assert expected_id in top_ids


def test_interaction_vectors() -> None:
    vectors = json.loads((SHARED_DIR / "test_vectors" / "interactions.json").read_text("utf-8"))
    for case in vectors:
        found = find_interactions(FIXTURE_DB, case["medicine_ids"])
        found_ids = [item["id"] for item in found]
        assert found_ids == sorted(case["expected_interaction_ids"])


def test_api_health_and_explain_template() -> None:
    client = TestClient(create_app(db_path=FIXTURE_DB, auto_gemini=False))

    health = client.get("/health")
    assert health.status_code == 200
    assert health.json()["status"] == "ok"

    res_en = client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"})
    assert res_en.status_code == 200
    body = res_en.json()
    assert body["mode"] == "template"
    assert body["disclaimer"] == DISCLAIMER
    assert "SRC_FIXTURE_01" in body["source_ids"]

    res_kn = client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "kn"})
    assert res_kn.status_code == 200
    assert res_kn.json()["lang"] == "kn"


def test_api_errors_and_r4_fallback(caplog) -> None:
    # 404 & 422
    client = TestClient(create_app(db_path=FIXTURE_DB, auto_gemini=False))
    assert client.post("/explain", json={"medicine_id": "unknown_id", "lang": "en"}).status_code == 404
    assert client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "fr"}).status_code == 422

    # R4: invalid LLM output falls back to verified template text
    def bad_llm(med_id: str, lang: str, sections: dict) -> dict:
        return {"purpose": [{"text": "hallucinated", "source_id": "FAKE_SRC"}]}

    client_bad_llm = TestClient(create_app(db_path=FIXTURE_DB, llm_simplifier=bad_llm))
    res = client_bad_llm.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"})
    assert res.status_code == 200
    assert res.json()["mode"] == "template"

    # 503 on upstream failure
    def failing_llm(med_id: str, lang: str, sections: dict) -> dict:
        raise UpstreamLLMError("upstream down")

    client_503 = TestClient(
        create_app(
            db_path=FIXTURE_DB,
            llm_simplifier=failing_llm,
            fallback_on_upstream_error=False,
        )
    )
    assert client_503.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"}).status_code == 503

    # Privacy: logs only medicine_id, lang, latency_ms, mode
    with caplog.at_level(logging.INFO, logger="aushadhimitra.api"):
        client.post("/explain", json={"medicine_id": "med_demovir_200", "lang": "en"})
    assert any(
        "medicine_id=med_demovir_200 lang=en" in r.message and "mode=template" in r.message
        for r in caplog.records
    )
