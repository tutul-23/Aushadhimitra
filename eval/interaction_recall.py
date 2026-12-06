#!/usr/bin/env python3
"""Evaluate interaction recall and false-alert count against /shared/test_vectors/interactions.json."""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "backend"))

from interactions import find_interactions  # noqa: E402


def evaluate_interactions(db_path: Path, vectors_path: Path) -> dict[str, float]:
    cases = json.loads(vectors_path.read_text(encoding="utf-8"))
    total_expected = 0
    true_positives = 0
    false_alerts = 0

    for case in cases:
        expected = set(case["expected_interaction_ids"])
        found = {item["id"] for item in find_interactions(db_path, case["medicine_ids"])}
        total_expected += len(expected)
        true_positives += len(expected & found)
        false_alerts += len(found - expected)

    recall = true_positives / total_expected if total_expected else 1.0
    return {
        "cases": float(len(cases)),
        "expected_total": float(total_expected),
        "true_positives": float(true_positives),
        "false_alerts": float(false_alerts),
        "recall": recall,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Interaction recall & false-alert report.")
    parser.add_argument(
        "--db", type=Path, default=REPO_ROOT / "data" / "aushadhimitra.fixture.db"
    )
    parser.add_argument(
        "--vectors",
        type=Path,
        default=REPO_ROOT / "shared" / "test_vectors" / "interactions.json",
    )
    args = parser.parse_args()

    metrics = evaluate_interactions(args.db, args.vectors)
    print(f"Cases         : {int(metrics['cases'])}")
    print(f"Recall        : {metrics['recall']:.3f}")
    print(f"False alerts  : {int(metrics['false_alerts'])}")


if __name__ == "__main__":
    main()
