#!/usr/bin/env python3
"""Compute top-1 and top-3 accuracy from app's eval_results.csv against /eval/labels.csv."""

from __future__ import annotations

import argparse
import csv
from pathlib import Path


def evaluate(labels_path: Path, results_path: Path) -> dict[str, float]:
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

    for image, expected_id in labels.items():
        row = results.get(image)
        if row is None:
            missing += 1
            continue
        if row.get("top1") == expected_id:
            top1_hits += 1
        if expected_id in (row.get("top1"), row.get("top2"), row.get("top3")):
            top3_hits += 1

    return {
        "total": float(total),
        "missing": float(missing),
        "top1_accuracy": top1_hits / total,
        "top3_accuracy": top3_hits / total,
    }


def main() -> None:
    here = Path(__file__).resolve().parent
    parser = argparse.ArgumentParser(description="Evaluate AushadhiMitra batch OCR+matcher results.")
    parser.add_argument("--labels", type=Path, default=here / "labels.csv")
    parser.add_argument("--results", type=Path, default=here / "eval_results.csv")
    args = parser.parse_args()

    metrics = evaluate(args.labels, args.results)
    print(f"Total images : {int(metrics['total'])}")
    print(f"Missing rows : {int(metrics['missing'])}")
    print(f"Top-1 acc    : {metrics['top1_accuracy']:.3f}")
    print(f"Top-3 acc    : {metrics['top3_accuracy']:.3f}")


if __name__ == "__main__":
    main()
