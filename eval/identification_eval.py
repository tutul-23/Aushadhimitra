#!/usr/bin/env python3
"""Evaluate identification accuracy (top-1, top-3, per-class errors) from eval_results.csv."""

from __future__ import annotations

import argparse
import csv
from collections import defaultdict
from pathlib import Path


def evaluate_identification(labels_path: Path, results_path: Path) -> dict:
    with labels_path.open("r", encoding="utf-8", newline="") as f:
        labels = {row["image"]: row["medicine_id"] for row in csv.DictReader(f)}
    if not labels:
        raise ValueError("labels.csv is empty")

    with results_path.open("r", encoding="utf-8", newline="") as f:
        results = {row["image"]: row for row in csv.DictReader(f)}

    total = len(labels)
    top1_hits = 0
    top3_hits = 0
    missing = 0
    per_class_errors: dict[str, list[dict[str, str]]] = defaultdict(list)

    for image, expected_id in labels.items():
        row = results.get(image)
        if row is None:
            missing += 1
            per_class_errors[expected_id].append({"image": image, "predicted_top1": "MISSING"})
            continue
        top1 = row.get("top1", "")
        top2 = row.get("top2", "")
        top3 = row.get("top3", "")
        if top1 == expected_id:
            top1_hits += 1
        else:
            per_class_errors[expected_id].append({"image": image, "predicted_top1": top1})
        if expected_id in (top1, top2, top3):
            top3_hits += 1

    return {
        "total": total,
        "missing": missing,
        "top1_accuracy": top1_hits / total,
        "top3_accuracy": top3_hits / total,
        "per_class_errors": dict(per_class_errors),
    }


def main() -> None:
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description="Identification accuracy report.")
    parser.add_argument("--labels", type=Path, default=here / "labels.csv")
    parser.add_argument("--results", type=Path, default=here / "eval_results.csv")
    args = parser.parse_args()

    report = evaluate_identification(args.labels, args.results)
    print(f"Total images : {report['total']}")
    print(f"Missing rows : {report['missing']}")
    print(f"Top-1 acc    : {report['top1_accuracy']:.3f}")
    print(f"Top-3 acc    : {report['top3_accuracy']:.3f}")
    if report["per_class_errors"]:
        print("Per-class top-1 errors:")
        for med_id, errs in sorted(report["per_class_errors"].items()):
            print(f"  {med_id}: {errs}")


if __name__ == "__main__":
    main()
