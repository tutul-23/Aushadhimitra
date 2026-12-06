#!/usr/bin/env python3
"""Run /explain over every medicine in both languages and export a reviewer checklist CSV."""

from __future__ import annotations

import argparse
import csv
import json
import sqlite3
import sys
from pathlib import Path

from fastapi.testclient import TestClient

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "backend"))

from app import create_app  # noqa: E402


def export_faithfulness_checklist(db_path: Path, out_csv: Path) -> int:
    conn = sqlite3.connect(str(db_path))
    try:
        meds = conn.execute("SELECT id, content_json FROM medicine ORDER BY id").fetchall()
    finally:
        conn.close()

    client = TestClient(create_app(db_path=db_path, auto_gemini=False))
    rows: list[dict[str, str]] = []

    for med_id, content_raw in meds:
        content = json.loads(content_raw)
        for lang in ("en", "kn"):
            res = client.post("/explain", json={"medicine_id": med_id, "lang": lang})
            if res.status_code != 200:
                continue
            body = res.json()
            ref_sections = content.get(lang, {})
            for sec, items in body["sections"].items():
                ref_items = ref_sections.get(sec, [])
                for idx, item in enumerate(items):
                    ref_text = ref_items[idx]["text"] if idx < len(ref_items) else ""
                    rows.append(
                        {
                            "medicine_id": med_id,
                            "lang": lang,
                            "section": sec,
                            "statement": item["text"],
                            "source_id": item["source_id"],
                            "source_text": ref_text,
                            "mode": body["mode"],
                            "pass_fail": "",
                        }
                    )

    out_csv.parent.mkdir(parents=True, exist_ok=True)
    with out_csv.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(
            f,
            fieldnames=[
                "medicine_id",
                "lang",
                "section",
                "statement",
                "source_id",
                "source_text",
                "mode",
                "pass_fail",
            ],
        )
        writer.writeheader()
        writer.writerows(rows)
    return len(rows)


def main() -> None:
    parser = argparse.ArgumentParser(description="Export faithfulness reviewer checklist CSV.")
    parser.add_argument(
        "--db", type=Path, default=REPO_ROOT / "data" / "aushadhimitra.fixture.db"
    )
    parser.add_argument(
        "--out", type=Path, default=REPO_ROOT / "eval" / "faithfulness_checklist.csv"
    )
    args = parser.parse_args()
    count = export_faithfulness_checklist(args.db, args.out)
    print(f"Exported {count} statements to {args.out}")


if __name__ == "__main__":
    main()
