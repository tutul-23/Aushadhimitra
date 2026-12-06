#!/usr/bin/env python3
"""Aggregate backend /explain logs (medicine_id, lang, latency_ms, mode)."""

from __future__ import annotations

import argparse
import re
from collections import Counter
from pathlib import Path

LOG_RE = re.compile(
    r"explain medicine_id=(?P<medicine_id>\S+) lang=(?P<lang>\S+) "
    r"latency_ms=(?P<latency_ms>[0-9.]+) mode=(?P<mode>\S+)"
)


def summarize_logs(log_text: str) -> dict:
    latencies: list[float] = []
    modes: Counter[str] = Counter()
    langs: Counter[str] = Counter()

    for line in log_text.splitlines():
        m = LOG_RE.search(line)
        if not m:
            continue
        latencies.append(float(m.group("latency_ms")))
        modes[m.group("mode")] += 1
        langs[m.group("lang")] += 1

    latencies.sort()
    n = len(latencies)
    if n == 0:
        return {"count": 0, "p50_ms": 0.0, "p95_ms": 0.0, "max_ms": 0.0, "modes": {}, "langs": {}}

    p50 = latencies[int(0.50 * (n - 1))]
    p95 = latencies[int(0.95 * (n - 1))]
    return {
        "count": n,
        "p50_ms": p50,
        "p95_ms": p95,
        "max_ms": latencies[-1],
        "modes": dict(modes),
        "langs": dict(langs),
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="Aggregate AushadhiMitra backend latency logs.")
    parser.add_argument("--log-file", type=Path, required=True)
    args = parser.parse_args()
    summary = summarize_logs(args.log_file.read_text(encoding="utf-8"))
    print(summary)


if __name__ == "__main__":
    main()
