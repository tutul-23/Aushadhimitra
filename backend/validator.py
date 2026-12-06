"""Pure output validator for AushadhiMitra (R1, R3, R4)."""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Iterable

SECTION_KEYS = ("purpose", "timing", "precautions", "warning_signs")
KANNADA_DIGITS = str.maketrans("೦೧೨೩೪೫೬೭೮೯", "0123456789")
NUMBER_UNIT_RE = re.compile(
    r"\b\d+(?:\.\d+)?(?:\s*(?:mg|mcg|g|ml|l|hr|hrs|hour|hours|day|days|tablet|tablets|capsule|capsules))?\b",
    re.IGNORECASE,
)

DEFAULT_BANNED_PATH = Path(__file__).resolve().parent / "banned_phrases.json"


@dataclass(frozen=True)
class ValidationResult:
    valid: bool
    reason: str = ""


def normalize_kannada_digits(text: str) -> str:
    return text.translate(KANNADA_DIGITS)


def extract_numbers(text: str) -> set[str]:
    norm = normalize_kannada_digits(text)
    return {m.group(0).strip().lower() for m in NUMBER_UNIT_RE.finditer(norm)}


def load_banned_patterns(path: Path = DEFAULT_BANNED_PATH) -> list[re.Pattern[str]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    patterns: list[re.Pattern[str]] = []
    for pat in data.get("en_patterns", []):
        patterns.append(re.compile(pat, re.IGNORECASE))
    for pat in data.get("kn_patterns", []):
        patterns.append(re.compile(pat, re.IGNORECASE))
    return patterns


def validate_llm_output(
    candidate: Any,
    reference_sections: dict[str, list[dict[str, str]]],
    allowed_source_ids: set[str],
    allowed_drug_names: Iterable[str] = (),
    known_drug_names: Iterable[str] = (),
    banned_patterns: list[re.Pattern[str]] | None = None,
) -> ValidationResult:
    """Validate structured LLM output against curated reference sections."""
    if not isinstance(candidate, dict):
        return ValidationResult(False, "output is not a JSON object")

    missing = set(SECTION_KEYS) - set(candidate.keys())
    if missing:
        return ValidationResult(False, f"missing required section(s): {sorted(missing)}")
    if set(candidate.keys()) != set(SECTION_KEYS):
        return ValidationResult(False, "unexpected extra section keys")

    if banned_patterns is None:
        banned_patterns = load_banned_patterns()

    allowed_lower = {n.strip().lower() for n in allowed_drug_names if n.strip()}
    foreign_drugs = [
        n.strip().lower()
        for n in known_drug_names
        if n.strip() and n.strip().lower() not in allowed_lower
    ]

    for sec in SECTION_KEYS:
        cand_items = candidate.get(sec)
        ref_items = reference_sections.get(sec, [])
        if not isinstance(cand_items, list) or len(cand_items) != len(ref_items):
            return ValidationResult(False, f"section {sec} item count mismatch")

        ref_sec_text = " ".join(item.get("text", "") for item in ref_items)
        ref_numbers = extract_numbers(ref_sec_text)
        # Also collect raw digits from reference so "500" matches "500 mg"
        ref_digits = set(re.findall(r"\d+(?:\.\d+)?", normalize_kannada_digits(ref_sec_text)))

        for idx, (c_item, r_item) in enumerate(zip(cand_items, ref_items)):
            if not isinstance(c_item, dict):
                return ValidationResult(False, f"{sec}[{idx}] is not an object")
            text = c_item.get("text")
            sid = c_item.get("source_id")
            if not isinstance(text, str) or not text.strip():
                return ValidationResult(False, f"{sec}[{idx}] empty text")
            if sid not in allowed_source_ids or sid != r_item.get("source_id"):
                return ValidationResult(False, f"{sec}[{idx}] invalid source_id {sid!r}")

            # Check numbers/doses/units (with Kannada digit normalisation)
            norm_text = normalize_kannada_digits(text)
            cand_digits = set(re.findall(r"\d+(?:\.\d+)?", norm_text))
            if not cand_digits.issubset(ref_digits):
                return ValidationResult(
                    False,
                    f"{sec}[{idx}] introduces unverified number(s): {sorted(cand_digits - ref_digits)}",
                )
            for num_unit in extract_numbers(text):
                # Allow bare number if in ref_digits, or exact num+unit if in ref_numbers
                if " " in num_unit and num_unit not in ref_numbers and num_unit.split()[0] not in ref_digits:
                    return ValidationResult(False, f"{sec}[{idx}] unverified dose/unit: {num_unit!r}")

            # Check foreign drug names
            lower_text = norm_text.lower()
            for drug in foreign_drugs:
                if re.search(rf"\b{re.escape(drug)}\b", lower_text):
                    return ValidationResult(False, f"{sec}[{idx}] mentions foreign drug {drug!r}")

            # Check banned phrases (EN + KN)
            for pat in banned_patterns:
                if pat.search(text):
                    return ValidationResult(False, f"{sec}[{idx}] matched banned phrase {pat.pattern!r}")

    return ValidationResult(True, "")
