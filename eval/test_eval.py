"""Unit tests for Phase A5 /eval scripts."""

from __future__ import annotations

import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "eval"))

from faithfulness_export import export_faithfulness_checklist  # noqa: E402
from identification_eval import evaluate_identification  # noqa: E402
from interaction_recall import evaluate_interactions  # noqa: E402
from latency_report import summarize_logs  # noqa: E402

FIXTURE_DB = REPO_ROOT / "data" / "aushadhimitra.fixture.db"
INTERACTION_VECTORS = REPO_ROOT / "shared" / "test_vectors" / "interactions.json"


def test_interaction_recall_perfect() -> None:
    metrics = evaluate_interactions(FIXTURE_DB, INTERACTION_VECTORS)
    assert metrics["recall"] == 1.0
    assert metrics["false_alerts"] == 0.0


def test_identification_eval(tmp_path: Path) -> None:
    labels = tmp_path / "labels.csv"
    labels.write_text(
        "image,medicine_id\na.jpg,med_testamol_500\nb.jpg,med_demovir_200\n",
        encoding="utf-8",
    )
    results = tmp_path / "eval_results.csv"
    results.write_text(
        "image,top1,top2,top3,score1,score2,score3,action\n"
        "a.jpg,med_testamol_500,,,0.95,,,confirm\n"
        "b.jpg,med_testamol_500,med_demovir_200,,0.70,0.68,,pick\n",
        encoding="utf-8",
    )
    report = evaluate_identification(labels, results)
    assert report["top1_accuracy"] == 0.5
    assert report["top3_accuracy"] == 1.0
    assert "med_demovir_200" in report["per_class_errors"]


def test_faithfulness_export(tmp_path: Path) -> None:
    out = tmp_path / "checklist.csv"
    count = export_faithfulness_checklist(FIXTURE_DB, out)
    # 10 medicines * 2 langs * 4 sections = 80 rows
    assert count == 80
    assert out.exists()


def test_latency_report() -> None:
    sample_log = (
        "INFO explain medicine_id=med_testamol_500 lang=en latency_ms=12.5 mode=template\n"
        "INFO explain medicine_id=med_demovir_200 lang=kn latency_ms=45.0 mode=llm\n"
    )
    summary = summarize_logs(sample_log)
    assert summary["count"] == 2
    assert summary["max_ms"] == 45.0
    assert summary["modes"] == {"template": 1, "llm": 1}
