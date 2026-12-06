"""AushadhiMitra FastAPI backend."""

from __future__ import annotations

import json
import logging
import os
import sqlite3
import time
from collections import defaultdict, deque
from pathlib import Path
from typing import Any, Optional

from fastapi import FastAPI, Header, HTTPException, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

try:
    import edge_tts
except ImportError:  # pragma: no cover
    edge_tts = None  # type: ignore[assignment]

from gemini_client import GeminiClient, GoogleGenAIClient, UpstreamLLMError
from validator import validate_llm_output

DISCLAIMER = "Informational aid only. Not a substitute for a doctor or pharmacist."
SECTION_KEYS = ("purpose", "timing", "precautions", "warning_signs")

REPO_ROOT = Path(__file__).resolve().parent.parent
REAL_DB_PATH = REPO_ROOT / "data" / "aushadhimitra.db"
FIXTURE_DB_PATH = REPO_ROOT / "data" / "aushadhimitra.fixture.db"
DEFAULT_DB_PATH = REAL_DB_PATH if REAL_DB_PATH.exists() else FIXTURE_DB_PATH

logger = logging.getLogger("aushadhimitra.api")


class ExplainRequest(BaseModel):
    medicine_id: str
    lang: str


class TtsRequest(BaseModel):
    text: str
    lang: str = "en"
    rate: float = 0.5


NEURAL_VOICES = {
    "en": "en-IN-NeerjaExpressiveNeural",
    "hi": "hi-IN-SwaraNeural",
    "kn": "kn-IN-SapnaNeural",
}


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


class SimpleRateLimiter:
    """Fixed-window sliding-deque rate limiter per client IP."""

    def __init__(self, max_requests: int = 60, window_seconds: int = 60) -> None:
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self._hits: dict[str, deque[float]] = defaultdict(deque)

    def allow(self, key: str) -> bool:
        now = time.monotonic()
        q = self._hits[key]
        cutoff = now - self.window_seconds
        while q and q[0] < cutoff:
            q.popleft()
        if len(q) >= self.max_requests:
            return False
        q.append(now)
        return True


def get_supported_langs() -> set[str]:
    raw = os.environ.get("AUSHADHIMITRA_SUPPORTED_LANGS", "en,hi,kn")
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


def _basic_structure_valid(
    candidate: Any,
    reference: dict[str, list[dict[str, str]]],
) -> bool:
    if not isinstance(candidate, dict) or set(candidate.keys()) != set(SECTION_KEYS):
        return False
    for key in SECTION_KEYS:
        cand_items = candidate.get(key)
        ref_items = reference.get(key, [])
        if not isinstance(cand_items, list) or len(cand_items) != len(ref_items):
            return False
        for c_item, r_item in zip(cand_items, ref_items):
            if not isinstance(c_item, dict):
                return False
            if not isinstance(c_item.get("text"), str) or not c_item["text"].strip():
                return False
            if c_item.get("source_id") != r_item.get("source_id"):
                return False
    return True


def create_app(
    db_path: Optional[Path] = None,
    gemini_client: Optional[GeminiClient] = None,
    app_api_key: Optional[str] = None,
    rate_limit_per_min: int = 60,
    llm_simplifier: Optional[Any] = None,
    auto_gemini: bool = True,
    fallback_on_upstream_error: bool = True,
) -> FastAPI:
    app = FastAPI(title="AushadhiMitra Backend", version="0.3.0")
    app.add_middleware(
        CORSMiddleware,
        allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$|^https://.*\.vercel\.app$",
        allow_methods=["GET", "POST", "OPTIONS"],
        allow_headers=["Content-Type", "X-App-Key"],
        expose_headers=["X-Voice-Name"],
    )
    app.state.db_path = db_path
    app.state.gemini_client = gemini_client
    app.state.llm_simplifier = llm_simplifier
    app.state.fallback_on_upstream_error = fallback_on_upstream_error
    app.state.app_api_key = (
        app_api_key if app_api_key is not None else os.environ.get("APP_API_KEY", "")
    )
    app.state.rate_limiter = SimpleRateLimiter(
        max_requests=rate_limit_per_min, window_seconds=60
    )

    if (
        auto_gemini
        and app.state.gemini_client is None
        and app.state.llm_simplifier is None
        and os.environ.get("GEMINI_API_KEY")
    ):
        app.state.gemini_client = GoogleGenAIClient()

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
    def explain(
        req: ExplainRequest,
        request: Request,
        x_app_key: Optional[str] = Header(default=None),
    ) -> ExplainResponse:
        expected_key = app.state.app_api_key
        if expected_key and x_app_key != expected_key:
            raise HTTPException(status_code=401, detail="Invalid or missing X-App-Key")

        client_ip = request.client.host if request.client else "unknown"
        if not app.state.rate_limiter.allow(client_ip):
            raise HTTPException(status_code=429, detail="Rate limit exceeded")

        start = time.perf_counter()
        if req.lang not in get_supported_langs():
            raise HTTPException(status_code=422, detail=f"Unsupported language: {req.lang}")

        path = _resolve_db()
        if not path.exists():
            raise HTTPException(status_code=503, detail="Database unavailable")

        conn = sqlite3.connect(str(path))
        try:
            row = conn.execute(
                "SELECT molecule, content_json FROM medicine WHERE id = ?",
                (req.medicine_id,),
            ).fetchone()
            brand_rows = conn.execute(
                "SELECT brand_display, medicine_id FROM brand"
            ).fetchall()
            mol_rows = conn.execute("SELECT DISTINCT molecule FROM medicine").fetchall()
        finally:
            conn.close()

        if row is None:
            raise HTTPException(status_code=404, detail="Unknown medicine_id")

        molecule, content_raw = row
        allowed_names = {molecule} | {
            b[0] for b in brand_rows if b[1] == req.medicine_id
        }
        known_names = {b[0] for b in brand_rows} | {m[0] for m in mol_rows}

        content = json.loads(content_raw)
        if req.lang not in content:
            raise HTTPException(
                status_code=422,
                detail=f"Language {req.lang} not available for medicine",
            )

        template_sections: dict[str, list[dict[str, str]]] = content[req.lang]
        allowed_source_ids = set(_collect_source_ids(template_sections))
        sections = template_sections
        mode = "template"

        client = app.state.gemini_client
        simplifier = app.state.llm_simplifier
        if client is not None or simplifier is not None:
            try:
                if client is not None:
                    candidate = client.simplify_sections(req.lang, template_sections)
                else:
                    candidate = simplifier(req.medicine_id, req.lang, template_sections)

                verdict = validate_llm_output(
                    candidate=candidate,
                    reference_sections=template_sections,
                    allowed_source_ids=allowed_source_ids,
                    allowed_drug_names=allowed_names,
                    known_drug_names=known_names,
                )
                if verdict.valid:
                    sections = candidate
                    mode = "llm"
                else:
                    mode = "template"
            except UpstreamLLMError as exc:
                if app.state.fallback_on_upstream_error:
                    mode = "template"
                else:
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

    @app.post("/tts")
    async def synthesize_tts(
        req: TtsRequest,
        request: Request,
        x_app_key: Optional[str] = Header(default=None),
    ) -> Response:
        expected_key = app.state.app_api_key
        if expected_key and x_app_key != expected_key:
            raise HTTPException(status_code=401, detail="Invalid or missing X-App-Key")

        client_ip = request.client.host if request.client else "unknown"
        if not app.state.rate_limiter.allow(client_ip):
            raise HTTPException(status_code=429, detail="Rate limit exceeded")

        if req.lang not in get_supported_langs():
            raise HTTPException(status_code=422, detail=f"Unsupported language: {req.lang}")

        cleaned = req.text.strip()[:4000]
        if not cleaned:
            raise HTTPException(status_code=422, detail="Text must not be empty")

        if edge_tts is None:
            raise HTTPException(status_code=503, detail="Neural TTS unavailable")

        voice = NEURAL_VOICES.get(req.lang, NEURAL_VOICES["en"])
        edge_rate = "-14%" if req.rate <= 0.4 else ("+15%" if req.rate >= 0.65 else "+0%")
        try:
            comm = edge_tts.Communicate(cleaned, voice, rate=edge_rate)
            chunks = bytearray()
            async for chunk in comm.stream():
                if chunk.get("type") == "audio":
                    chunks.extend(chunk["data"])
            if not chunks:
                raise RuntimeError("Empty audio stream")
        except Exception as exc:
            raise HTTPException(status_code=503, detail="TTS synthesis failed") from exc

        return Response(
            content=bytes(chunks),
            media_type="audio/mpeg",
            headers={"X-Voice-Name": voice},
        )

    return app


app = create_app()
