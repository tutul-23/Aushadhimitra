#!/usr/bin/env python3
"""Build SQLite database (schema_version = 1) for AushadhiMitra."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import re
import sqlite3
import unicodedata
from pathlib import Path

SCHEMA_VERSION = "1"
REVIEW_ORDER = {
    "UNVERIFIED_SAMPLE": 0,
    "DRAFT": 1,
    "PEER_CHECKED": 2,
    "EXPERT_REVIEWED": 3,
}

SCHEMA_SQL = """
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);
CREATE TABLE source(
    id TEXT PRIMARY KEY,
    title TEXT,
    publisher TEXT,
    url TEXT,
    accessed_on TEXT,
    section TEXT
);
CREATE TABLE medicine(
    id TEXT PRIMARY KEY,
    molecule TEXT NOT NULL,
    strength TEXT,
    form TEXT,
    review_status TEXT NOT NULL,
    content_json TEXT NOT NULL
);
CREATE TABLE brand(
    brand_norm TEXT NOT NULL,
    brand_display TEXT NOT NULL,
    medicine_id TEXT NOT NULL REFERENCES medicine(id)
);
CREATE INDEX idx_brand_norm ON brand(brand_norm);
CREATE TABLE interaction(
    id TEXT PRIMARY KEY,
    molecule_a TEXT NOT NULL,
    molecule_b TEXT NOT NULL,
    severity TEXT CHECK(severity IN ('major','moderate')),
    review_status TEXT NOT NULL,
    advice_json TEXT NOT NULL
);
"""


def normalize_text(text: str) -> str:
    """Contract-identical normalisation:
    lowercase -> Unicode NFKD -> drop combining marks ->
    replace every char not in [a-z0-9] with a space -> collapse spaces -> trim.
    """
    s = text.lower()
    s = unicodedata.normalize("NFKD", s)
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    s = re.sub(r"[^a-z0-9]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s


def _load_json(path: Path) -> list[dict]:
    with path.open("r", encoding="utf-8") as f:
        return json.load(f)


def build_database(
    data_dir: Path,
    out_path: Path,
    data_version: str,
    review_floor: str,
) -> None:
    if review_floor not in REVIEW_ORDER:
        raise ValueError(f"Invalid review_floor: {review_floor}")
    floor_rank = REVIEW_ORDER[review_floor]

    sources = _load_json(data_dir / "sources.json")
    medicines = _load_json(data_dir / "medicines.json")
    brands = _load_json(data_dir / "brands.json")
    interactions = _load_json(data_dir / "interactions.json")

    if out_path.exists():
        out_path.unlink()
    out_path.parent.mkdir(parents=True, exist_ok=True)

    conn = sqlite3.connect(str(out_path))
    try:
        conn.execute("PRAGMA foreign_keys = ON;")
        conn.executescript(SCHEMA_SQL)

        built_at = dt.datetime.now(dt.timezone.utc).isoformat()
        meta_rows = [
            ("schema_version", SCHEMA_VERSION),
            ("data_version", data_version),
            ("built_at", built_at),
            ("review_floor", review_floor),
        ]
        conn.executemany("INSERT INTO meta(key, value) VALUES (?, ?)", meta_rows)

        for src in sources:
            conn.execute(
                "INSERT INTO source(id, title, publisher, url, accessed_on, section) "
                "VALUES (?, ?, ?, ?, ?, ?)",
                (
                    src["id"],
                    src.get("title", ""),
                    src.get("publisher", ""),
                    src.get("url", ""),
                    src.get("accessed_on", ""),
                    src.get("section", ""),
                ),
            )

        included_med_ids: set[str] = set()
        for med in medicines:
            status = med["review_status"]
            if status not in REVIEW_ORDER:
                raise ValueError(f"Unknown review_status {status} on {med['id']}")
            if REVIEW_ORDER[status] < floor_rank:
                continue
            included_med_ids.add(med["id"])
            conn.execute(
                "INSERT INTO medicine(id, molecule, strength, form, review_status, content_json) "
                "VALUES (?, ?, ?, ?, ?, ?)",
                (
                    med["id"],
                    med["molecule"].lower(),
                    med.get("strength"),
                    med.get("form"),
                    status,
                    json.dumps(med["content_json"], ensure_ascii=False),
                ),
            )

        for br in brands:
            if br["medicine_id"] not in included_med_ids:
                continue
            brand_norm = normalize_text(br.get("brand_norm") or br["brand_display"])
            conn.execute(
                "INSERT INTO brand(brand_norm, brand_display, medicine_id) VALUES (?, ?, ?)",
                (brand_norm, br["brand_display"], br["medicine_id"]),
            )

        for inter in interactions:
            status = inter["review_status"]
            if status not in REVIEW_ORDER:
                raise ValueError(f"Unknown review_status {status} on {inter['id']}")
            if REVIEW_ORDER[status] < floor_rank:
                continue
            mol_a = inter["molecule_a"].strip().lower()
            mol_b = inter["molecule_b"].strip().lower()
            if not (mol_a < mol_b):
                raise ValueError(
                    f"Interaction {inter['id']} violates molecule_a < molecule_b: "
                    f"{mol_a!r} vs {mol_b!r}"
                )
            conn.execute(
                "INSERT INTO interaction(id, molecule_a, molecule_b, severity, review_status, advice_json) "
                "VALUES (?, ?, ?, ?, ?, ?)",
                (
                    inter["id"],
                    mol_a,
                    mol_b,
                    inter["severity"],
                    status,
                    json.dumps(inter["advice_json"], ensure_ascii=False),
                ),
            )

        conn.commit()
    finally:
        conn.close()


def main() -> None:
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description="Build AushadhiMitra SQLite database.")
    parser.add_argument(
        "--data-dir",
        type=Path,
        default=here / "fixtures",
        help="Directory containing sources.json, medicines.json, brands.json, interactions.json",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=here / "aushadhimitra.fixture.db",
        help="Output SQLite database path",
    )
    parser.add_argument(
        "--data-version",
        default="fixture-0.1.0",
        help="Value for meta.data_version",
    )
    parser.add_argument(
        "--review-floor",
        default="UNVERIFIED_SAMPLE",
        choices=list(REVIEW_ORDER.keys()),
        help="Minimum review_status to include (use PEER_CHECKED for release builds)",
    )
    args = parser.parse_args()
    build_database(args.data_dir, args.out, args.data_version, args.review_floor)
    print(f"Built {args.out} (review_floor={args.review_floor})")


if __name__ == "__main__":
    main()
