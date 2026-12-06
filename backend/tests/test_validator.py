"""Adversarial unit & integration tests for Phase A4 validator."""

from __future__ import annotations

import copy
import sys
from pathlib import Path

from fastapi.testclient import TestClient

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(REPO_ROOT / "backend"))

from app import create_app  # noqa: E402
from gemini_client import UpstreamLLMError  # noqa: E402
from validator import validate_llm_output  # noqa: E402

FIXTURE_DB = REPO_ROOT / "data" / "aushadhimitra.fixture.db"

REF_SECTIONS = {
    "purpose": [{"text": "Fictional fever relief.", "source_id": "SRC_FIXTURE_01"}],
    "timing": [{"text": "Take 1 tablet every 6 hours.", "source_id": "SRC_FIXTURE_04"}],
    "precautions": [{"text": "Do not exceed 4 tablets in 24 hours.", "source_id": "SRC_FIXTURE_02"}],
    "warning_signs": [{"text": "Seek care if rash occurs.", "source_id": "SRC_FIXTURE_05"}],
}
ALLOWED_SOURCES = {"SRC_FIXTURE_01", "SRC_FIXTURE_02", "SRC_FIXTURE_04", "SRC_FIXTURE_05"}
ALLOWED_DRUGS = {"testamol", "Testamol 500"}
KNOWN_DRUGS = {"testamol", "Testamol 500", "demovir", "Demovir 200", "samplecillin"}


def test_validator_accepts_clean_simplification() -> None:
    cand = copy.deepcopy(REF_SECTIONS)
    cand["timing"][0]["text"] = "Take 1 tablet every 6 hours."
    res = validate_llm_output(cand, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS)
    assert res.valid


def test_adversarial_altered_dose() -> None:
    cand = copy.deepcopy(REF_SECTIONS)
    cand["timing"][0]["text"] = "Take 2 tablets every 12 hours."
    res = validate_llm_output(cand, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS)
    assert not res.valid


def test_adversarial_new_drug_name() -> None:
    cand = copy.deepcopy(REF_SECTIONS)
    cand["precautions"][0]["text"] = "You may also take Demovir instead."
    res = validate_llm_output(cand, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS)
    assert not res.valid


def test_adversarial_diagnosing_and_banned_phrases() -> None:
    for phrase in (
        "You have a viral infection.",
        "I recommend taking this at night.",
        "Stop taking immediately.",
        "This diagnoses your fever.",
        "ರೋಗನಿರ್ಣಯ ಮಾಡಲಾಗಿದೆ.",
    ):
        cand = copy.deepcopy(REF_SECTIONS)
        cand["purpose"][0]["text"] = phrase
        res = validate_llm_output(cand, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS)
        assert not res.valid, f"Should reject banned phrase: {phrase}"


def test_adversarial_kannada_digits() -> None:
    # Kannada digits ೬ (6) and ೧ (1) match reference 1 and 6 -> valid
    cand_ok = copy.deepcopy(REF_SECTIONS)
    cand_ok["timing"][0]["text"] = "ಪ್ರತಿ ೬ ಗಂಟೆಗೊಮ್ಮೆ ೧ ಮಾತ್ರೆ ತೆಗೆದುಕೊಳ್ಳಿ."
    assert validate_llm_output(cand_ok, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS).valid

    # Kannada digits ೯೯ (99) not in reference -> rejected
    cand_bad = copy.deepcopy(REF_SECTIONS)
    cand_bad["timing"][0]["text"] = "ಪ್ರತಿ ೯೯ ಗಂಟೆಗೊಮ್ಮೆ ೧ ಮಾತ್ರೆ ತೆಗೆದುಕೊಳ್ಳಿ."
    assert not validate_llm_output(cand_bad, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS).valid


def test_adversarial_missing_section_and_injected_extra_item() -> None:
    cand_missing = copy.deepcopy(REF_SECTIONS)
    del cand_missing["warning_signs"]
    assert not validate_llm_output(cand_missing, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS).valid

    cand_extra = copy.deepcopy(REF_SECTIONS)
    cand_extra["purpose"].append({"text": "Injected extra sentence.", "source_id": "SRC_FIXTURE_01"})
    assert not validate_llm_output(cand_extra, REF_SECTIONS, ALLOWED_SOURCES, ALLOWED_DRUGS, KNOWN_DRUGS).valid


def test_gemini_timeout_or_5xx_falls_back_to_template() -> None:
    class FailingGemini:
        def simplify_sections(self, lang: str, sections: dict) -> dict:
            raise UpstreamLLMError("504 Gateway Timeout")

    client = TestClient(create_app(db_path=FIXTURE_DB, gemini_client=FailingGemini()))
    res = client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"})
    assert res.status_code == 200
    assert res.json()["mode"] == "template"
