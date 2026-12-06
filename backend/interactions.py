"""Deterministic medicine interaction lookup (no LLM)."""

from __future__ import annotations

import itertools
import json
import sqlite3
from pathlib import Path
from typing import Iterable


def find_interactions(db_path: Path, medicine_ids: Iterable[str]) -> list[dict]:
    """Return all curated interactions among the given medicine_ids."""
    med_ids = list(dict.fromkeys(medicine_ids))
    if len(med_ids) < 2:
        return []

    conn = sqlite3.connect(str(db_path))
    conn.row_factory = sqlite3.Row
    try:
        placeholders = ",".join("?" for _ in med_ids)
        med_rows = conn.execute(
            f"SELECT id, molecule FROM medicine WHERE id IN ({placeholders})",
            med_ids,
        ).fetchall()
        molecules = sorted({row["molecule"].strip().lower() for row in med_rows})
        if len(molecules) < 2:
            return []

        results: list[dict] = []
        seen_ids: set[str] = set()
        for mol_a, mol_b in itertools.combinations(molecules, 2):
            # molecules is sorted, so mol_a < mol_b is guaranteed
            rows = conn.execute(
                "SELECT id, molecule_a, molecule_b, severity, review_status, advice_json "
                "FROM interaction WHERE molecule_a = ? AND molecule_b = ?",
                (mol_a, mol_b),
            ).fetchall()
            for row in rows:
                if row["id"] in seen_ids:
                    continue
                seen_ids.add(row["id"])
                results.append(
                    {
                        "id": row["id"],
                        "molecule_a": row["molecule_a"],
                        "molecule_b": row["molecule_b"],
                        "severity": row["severity"],
                        "review_status": row["review_status"],
                        "advice": json.loads(row["advice_json"]),
                    }
                )
        return sorted(results, key=lambda r: r["id"])
    finally:
        conn.close()
