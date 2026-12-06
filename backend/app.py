"""AushadhiMitra FastAPI backend."""

from __future__ import annotations

import json
import logging
import os
import sqlite3
import time
from pathlib import Path
from typing import Any, Callable, Optional

from fastapi import FastAPI, HTTPException
from pydantic import BaseModel

DISCLAIMER = "Informational aid only. Not a substitute for a doctor or pharmacist."
SECTION_KEYS = ("purpose", "timing", "precautions", "warning_signs")

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DB_PATH = REPO_ROOT / "data" / "aushadhimitra.fixture.db"

logger = logging.getLogger("aushadhimitra.api")


class ExplainRequest(BaseModel):
    medicine_id: str
    lang: str


class SectionItem(BaseModel):
    text: str
    source_id: str


class ExplainResponse(BaseModel):
    medicine_id: str
    lang: str
    mode: str
    sections: dict[str, list[SectionItem]]
    source_ids: list[str]
    disclaimer: str


class UpstreamLLMError(Exception):
    """Raised when an optional upstream LLM service fails."""


def get_supported_langs() -> set[str]:
    raw = os.environ.get("AUSHADHIMITRA_SUPPORTED_LANGS", "en,kn")
    return {lang.strip() for lang in raw.split(",") if lang.strip()}


def get_db_path() -> Path:
    return Path(os.environ.get("AUSHADHIMITRA_DB_PATH", str(DEFAULT_DB_PATH)))


def _collect_source_ids(sections: dict[str, list[dict[str, str]]]) -> list[str]:
    seen: set[str] = set()
    ordered: list[str] = []
    for key in SECTION_KEYS:
        for item in sections.get(key, []):
            sid = item.get("source_id", "")
            if sid and sid not in seen:
                seen.add(sid)
                ordered.append(sid)
    return ordered


def validate_llm_sections(
    candidate: Any,
    reference: dict[str, list[dict[str, str]]],
) -> bool:
    """R1 & R4 validation: LLM output must preserve exact sections, counts, and source_ids."""
    if not isinstance(candidate, dict):
        return False
    if set(candidate.keys()) != set(SECTION_KEYS):
        return False
    for key in SECTION_KEYS:
        cand_items = candidate.get(key)
        ref_items = reference.get(key, [])
        if not isinstance(cand_items, list) or len(cand_items) != len(ref_items):
            return False
        for cand_item, ref_item in zip(cand_items, ref_items):
            if not isinstance(cand_item, dict):
                return False
            text = cand_item.get("text")
            sid = cand_item.get("source_id")
            if not isinstance(text, str) or not text.strip():
                return False
            if sid != ref_item.get("source_id"):
                return False
    return True


def create_app(
    db_path: Optional[Path] = None,
    llm_simplifier: Optional[
        Callable[[str, str, dict[str, list[dict[str, str]]]], dict[str, list[dict[str, str]]]]
    ] = None,
) -> FastAPI:
    app = FastAPI(title="AushadhiMitra Backend", version="0.1.0")
    app.state.db_path = db_path
    app.state.llm_simplifier = llm_simplifier

    def _resolve_db() -> Path:
        return app.state.db_path or get_db_path()

    @app.get("/health")
    def health() -> dict[str, str]:
        path = _resolve_db()
        if not path.exists():
            raise HTTPException(status_code=503, detail="Database unavailable")
        conn = sqlite3.connect(str(path))
        try:
            row = conn.execute(
                "SELECT value FROM meta WHERE key = 'data_version'"
            ).fetchone()
            data_version = row[0] if row else "unknown"
        finally:
            conn.close()
        return {"status": "ok", "data_version": data_version}

    @app.post("/explain", response_model=ExplainResponse)
    def explain(req: ExplainRequest) -> ExplainResponse:
        start = time.perf_counter()
        supported_langs = get_supported_langs()
        if req.lang not in supported_langs:
            raise HTTPException(status_code=422, detail=f"Unsupported language: {req.lang}")

        path = _resolve_db()
        if not path.exists():
            raise HTTPException(status_code=503, detail="Database unavailable")

        conn = sqlite3.connect(str(path))
        try:
            row = conn.execute(
                "SELECT content_json FROM medicine WHERE id = ?",
                (req.medicine_id,),
            ).fetchone()
        finally:
            conn.close()

        if row is None:
            raise HTTPException(status_code=404, detail="Unknown medicine_id")

        content = json.loads(row[0])
        if req.lang not in content:
            raise HTTPException(
                status_code=422,
                detail=f"Language {req.lang} not available for medicine",
            )

        template_sections: dict[str, list[dict[str, str]]] = content[req.lang]
        sections = template_sections
        mode = "template"

        simplifier = app.state.llm_simplifier
        if simplifier is not None:
            try:
                candidate = simplifier(req.medicine_id, req.lang, template_sections)
                if validate_llm_sections(candidate, template_sections):
                    sections = candidate
                    mode = "llm"
                else:
                    # R4: Fall back to verified template text if LLM output fails validation.
                    mode = "template"
            except UpstreamLLMError as exc:
                raise HTTPException(status_code=503, detail="Upstream LLM failure") from exc

        latency_ms = round((time.perf_counter() - start) * 1000.0, 2)
        # Privacy rule: log ONLY medicine_id, lang, latency, mode.
        logger.info(
            "explain medicine_id=%s lang=%s latency_ms=%.2f mode=%s",
            req.medicine_id,
            req.lang,
            latency_ms,
            mode,
        )

        return ExplainResponse(
            medicine_id=req.medicine_id,
            lang=req.lang,
            mode=mode,
            sections=sections,
            source_ids=_collect_source_ids(sections),
            disclaimer=DISCLAIMER,
        )

    return app


app = create_app()
