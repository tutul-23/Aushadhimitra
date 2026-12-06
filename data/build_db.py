#!/usr/bin/env python3
"""Build SQLite database (schema_version = 1) for AushadhiMitra from CSV or JSON."""

from __future__ import annotations

import argparse
import datetime as dt
import json
import sqlite3
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

from validate_data import load_dataset, normalize_text, validate_dataset  # noqa: E402

SCHEMA_VERSION = "1"
REVIEW_ORDER = {
    "UNVERIFIED_SAMPLE": 0,
    "DRAFT": 1,
    "PEER_CHECKED": 2,
    "EXPERT_REVIEWED": 3,
}


def build_database(
    data_dir: Path,
    out_path: Path,
    data_version: str,
    review_floor: str,
    fmt: str = "auto",
) -> None:
    if review_floor not in REVIEW_ORDER:
        raise ValueError(f"Invalid review_floor: {review_floor}")
    floor_rank = REVIEW_ORDER[review_floor]

    data = load_dataset(data_dir, fmt=fmt)
    errors = validate_dataset(data)
    if errors:
        raise ValueError("Data validation failed:\n" + "\n".join(errors))

    schema_sql = (HERE / "schema.sql").read_text(encoding="utf-8")

    if out_path.exists():
        out_path.unlink()
    out_path.parent.mkdir(parents=True, exist_ok=True)

    conn = sqlite3.connect(str(out_path))
    try:
        conn.execute("PRAGMA foreign_keys = ON;")
        conn.executescript(schema_sql)

        built_at = dt.datetime.now(dt.timezone.utc).isoformat()
        conn.executemany(
            "INSERT INTO meta(key, value) VALUES (?, ?)",
            [
                ("schema_version", SCHEMA_VERSION),
                ("data_version", data_version),
                ("built_at", built_at),
                ("review_floor", review_floor),
            ],
        )

        for src in data["sources"]:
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
        for med in data["medicines"]:
            status = med["review_status"]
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

        for br in data["brands"]:
            if br["medicine_id"] not in included_med_ids:
                continue
            brand_norm = normalize_text(br.get("brand_norm") or br["brand_display"])
            conn.execute(
                "INSERT INTO brand(brand_norm, brand_display, medicine_id) VALUES (?, ?, ?)",
                (brand_norm, br["brand_display"], br["medicine_id"]),
            )

        for inter in data["interactions"]:
            status = inter["review_status"]
            if REVIEW_ORDER[status] < floor_rank:
                continue
            conn.execute(
                "INSERT INTO interaction(id, molecule_a, molecule_b, severity, review_status, advice_json) "
                "VALUES (?, ?, ?, ?, ?, ?)",
                (
                    inter["id"],
                    inter["molecule_a"].strip().lower(),
                    inter["molecule_b"].strip().lower(),
                    inter["severity"],
                    status,
                    json.dumps(inter["advice_json"], ensure_ascii=False),
                ),
            )

        conn.commit()
    finally:
        conn.close()


def main() -> None:
    parser = argparse.ArgumentParser(description="Build AushadhiMitra SQLite database.")
    parser.add_argument("--data-dir", type=Path, default=HERE / "fixtures")
    parser.add_argument("--out", type=Path, default=HERE / "aushadhimitra.fixture.db")
    parser.add_argument("--data-version", default="fixture-0.2.0")
    parser.add_argument(
        "--review-floor",
        default="UNVERIFIED_SAMPLE",
        choices=list(REVIEW_ORDER.keys()),
    )
    parser.add_argument("--format", choices=["auto", "csv", "json"], default="auto")
    args = parser.parse_args()

    build_database(args.data_dir, args.out, args.data_version, args.review_floor, fmt=args.format)
    print(f"Built {args.out} (review_floor={args.review_floor}, data_version={args.data_version})")


if __name__ == "__main__":
    main()
