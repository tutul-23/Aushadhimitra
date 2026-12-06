#!/usr/bin/env python3
"""Validate AushadhiMitra CSV or JSON data directories before DB build."""

from __future__ import annotations

import argparse
import csv
import json
import re
import unicodedata
from pathlib import Path
from typing import Any

REVIEW_STATUSES = {"UNVERIFIED_SAMPLE", "DRAFT", "PEER_CHECKED", "EXPERT_REVIEWED"}
SEVERITIES = {"major", "moderate"}
SECTIONS = ("purpose", "timing", "precautions", "warning_signs")
LANGS = ("en", "kn")


def normalize_text(text: str) -> str:
    s = text.lower()
    s = unicodedata.normalize("NFKD", s)
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    s = re.sub(r"[^a-z0-9]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s


def _read_csv(path: Path) -> list[dict[str, str]]:
    with path.open("r", encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def _read_json(path: Path) -> list[dict[str, Any]]:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def load_dataset(data_dir: Path, fmt: str = "auto") -> dict[str, Any]:
    if fmt == "auto":
        if (data_dir / "medicines.csv").exists():
            fmt = "csv"
        elif (data_dir / "medicines.json").exists():
            fmt = "json"
        else:
            raise FileNotFoundError(f"No medicines.csv or medicines.json in {data_dir}")

    if fmt == "json":
        return {
            "sources": _read_json(data_dir / "sources.json"),
            "medicines": _read_json(data_dir / "medicines.json"),
            "brands": _read_json(data_dir / "brands.json"),
            "interactions": _read_json(data_dir / "interactions.json"),
        }

    sources = _read_csv(data_dir / "sources.csv")
    med_rows = _read_csv(data_dir / "medicines.csv")
    brands = _read_csv(data_dir / "brands.csv")
    inter_rows = _read_csv(data_dir / "interactions.csv")

    medicines: list[dict[str, Any]] = []
    for r in med_rows:
        has_hi = any(r.get(f"{sec}_hi", "").strip() for sec in SECTIONS)
        row_langs = ("en", "hi", "kn") if has_hi else LANGS
        content: dict[str, dict[str, list[dict[str, str]]]] = {
            lang: {} for lang in row_langs
        }
        for sec in SECTIONS:
            sids = [s.strip() for s in r.get(f"{sec}_source_id", "").split("|") if s.strip()]
            for lang in row_langs:
                texts = [t.strip() for t in r.get(f"{sec}_{lang}", "").split("|") if t.strip()]
                if not texts:
                    content[lang][sec] = []
                else:
                    # Pair each statement with corresponding source_id (or first if single)
                    items = []
                    for idx, txt in enumerate(texts):
                        sid = sids[idx] if idx < len(sids) else (sids[0] if sids else "")
                        items.append({"text": txt, "source_id": sid})
                    content[lang][sec] = items
        medicines.append(
            {
                "id": r.get("id", "").strip(),
                "molecule": r.get("molecule", "").strip(),
                "strength": r.get("strength", "").strip(),
                "form": r.get("form", "").strip(),
                "review_status": r.get("review_status", "").strip(),
                "content_json": content,
            }
        )

    interactions: list[dict[str, Any]] = []
    for r in inter_rows:
        sids = [s.strip() for s in r.get("source_ids", "").split("|") if s.strip()]
        advice_obj: dict[str, dict[str, Any]] = {
            "en": {"text": r.get("advice_en", "").strip(), "source_ids": sids},
            "kn": {"text": r.get("advice_kn", "").strip(), "source_ids": sids},
        }
        if r.get("advice_hi", "").strip():
            advice_obj["hi"] = {
                "text": r.get("advice_hi", "").strip(),
                "source_ids": sids,
            }
        interactions.append(
            {
                "id": r.get("id", "").strip(),
                "molecule_a": r.get("molecule_a", "").strip(),
                "molecule_b": r.get("molecule_b", "").strip(),
                "severity": r.get("severity", "").strip(),
                "review_status": r.get("review_status", "").strip(),
                "advice_json": advice_obj,
            }
        )

    return {
        "sources": sources,
        "medicines": medicines,
        "brands": brands,
        "interactions": interactions,
    }


def validate_dataset(data: dict[str, Any]) -> list[str]:
    errors: list[str] = []

    sources = data["sources"]
    medicines = data["medicines"]
    brands = data["brands"]
    interactions = data["interactions"]

    source_ids: set[str] = set()
    for i, src in enumerate(sources):
        sid = str(src.get("id", "")).strip()
        if not sid:
            errors.append(f"source[{i}]: empty id")
            continue
        if sid in source_ids:
            errors.append(f"source[{i}]: duplicate id {sid!r}")
        source_ids.add(sid)
        for req in ("title", "publisher"):
            if not str(src.get(req, "")).strip():
                errors.append(f"source {sid}: empty required field {req!r}")

    med_by_id: dict[str, dict[str, Any]] = {}
    molecules: set[str] = set()
    for i, med in enumerate(medicines):
        mid = str(med.get("id", "")).strip()
        mol = str(med.get("molecule", "")).strip().lower()
        status = str(med.get("review_status", "")).strip()
        if not mid:
            errors.append(f"medicine[{i}]: empty id")
            continue
        if mid in med_by_id:
            errors.append(f"medicine[{i}]: duplicate id {mid!r}")
        if not mol:
            errors.append(f"medicine {mid}: empty molecule")
        else:
            molecules.add(mol)
        if status not in REVIEW_STATUSES:
            errors.append(f"medicine {mid}: invalid review_status {status!r}")
        med_by_id[mid] = med

        content = med.get("content_json")
        if not isinstance(content, dict):
            errors.append(f"medicine {mid}: content_json must be an object")
            continue
        for lang in LANGS:
            lang_block = content.get(lang)
            if not isinstance(lang_block, dict):
                errors.append(f"medicine {mid}: missing lang {lang!r}")
                continue
            for sec in SECTIONS:
                items = lang_block.get(sec)
                if not isinstance(items, list) or not items:
                    errors.append(f"medicine {mid} ({lang}): empty or missing section {sec!r}")
                    continue
                for j, item in enumerate(items):
                    txt = str(item.get("text", "")).strip()
                    sid = str(item.get("source_id", "")).strip()
                    if not txt:
                        errors.append(f"medicine {mid} ({lang}.{sec}[{j}]): empty text")
                    if not sid or sid not in source_ids:
                        errors.append(
                            f"medicine {mid} ({lang}.{sec}[{j}]): missing/unknown source_id {sid!r}"
                        )

    brand_to_molecules: dict[str, set[str]] = {}
    for i, br in enumerate(brands):
        b_disp = str(br.get("brand_display", "")).strip()
        mid = str(br.get("medicine_id", "")).strip()
        if not b_disp:
            errors.append(f"brand[{i}]: empty brand_display")
            continue
        if not mid or mid not in med_by_id:
            errors.append(f"brand {b_disp!r}: unknown medicine_id {mid!r}")
            continue
        b_norm = normalize_text(str(br.get("brand_norm") or b_disp))
        if not b_norm:
            errors.append(f"brand {b_disp!r}: normalises to empty string")
            continue
        mol = str(med_by_id[mid]["molecule"]).strip().lower()
        brand_to_molecules.setdefault(b_norm, set()).add(mol)

    for b_norm, mols in brand_to_molecules.items():
        if len(mols) > 1:
            errors.append(
                f"brand {b_norm!r} maps to multiple molecules: {sorted(mols)}"
            )

    for i, inter in enumerate(interactions):
        iid = str(inter.get("id", "")).strip()
        mol_a = str(inter.get("molecule_a", "")).strip().lower()
        mol_b = str(inter.get("molecule_b", "")).strip().lower()
        sev = str(inter.get("severity", "")).strip()
        status = str(inter.get("review_status", "")).strip()

        if not iid:
            errors.append(f"interaction[{i}]: empty id")
            continue
        if not mol_a or not mol_b:
            errors.append(f"interaction {iid}: empty molecule_a or molecule_b")
        else:
            if not (mol_a < mol_b):
                errors.append(
                    f"interaction {iid}: molecule_a ({mol_a!r}) must be < molecule_b ({mol_b!r})"
                )
            if mol_a not in molecules:
                errors.append(f"interaction {iid}: unknown molecule_a {mol_a!r}")
            if mol_b not in molecules:
                errors.append(f"interaction {iid}: unknown molecule_b {mol_b!r}")
        if sev not in SEVERITIES:
            errors.append(f"interaction {iid}: invalid severity {sev!r}")
        if status not in REVIEW_STATUSES:
            errors.append(f"interaction {iid}: invalid review_status {status!r}")

        advice = inter.get("advice_json")
        if not isinstance(advice, dict):
            errors.append(f"interaction {iid}: advice_json must be an object")
            continue
        for lang in LANGS:
            block = advice.get(lang)
            if not isinstance(block, dict):
                errors.append(f"interaction {iid}: missing lang {lang!r}")
                continue
            if not str(block.get("text", "")).strip():
                errors.append(f"interaction {iid} ({lang}): empty advice text")
            sids = block.get("source_ids")
            if not isinstance(sids, list) or not sids:
                errors.append(f"interaction {iid} ({lang}): missing source_ids")
            else:
                for sid in sids:
                    if sid not in source_ids:
                        errors.append(
                            f"interaction {iid} ({lang}): unknown source_id {sid!r}"
                        )

    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate AushadhiMitra data directory.")
    parser.add_argument("--data-dir", type=Path, required=True)
    parser.add_argument("--format", choices=["auto", "csv", "json"], default="auto")
    args = parser.parse_args()

    data = load_dataset(args.data_dir, fmt=args.format)
    errors = validate_dataset(data)
    if errors:
        for err in errors:
            print(f"ERROR: {err}")
        return 1
    print(
        f"Validation passed: {len(data['sources'])} sources, "
        f"{len(data['medicines'])} medicines, {len(data['brands'])} brands, "
        f"{len(data['interactions'])} interactions."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
