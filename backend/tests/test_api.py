"""Tests for Phase A3 FastAPI endpoints, GeminiClient mock, rate limiting, and X-App-Key."""

from __future__ import annotations

import sys
from pathlib import Path

from fastapi.testclient import TestClient

REPO_ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(REPO_ROOT / "backend"))

from app import DISCLAIMER, create_app  # noqa: E402
from gemini_client import UpstreamLLMError  # noqa: E402

FIXTURE_DB = REPO_ROOT / "data" / "aushadhimitra.fixture.db"


class MockGeminiClient:
    def __init__(self, fail: bool = False) -> None:
        self.fail = fail
        self.calls: list[str] = []

    def simplify_sections(self, lang: str, sections: dict) -> dict:
        self.calls.append(lang)
        if self.fail:
            raise UpstreamLLMError("simulated timeout")
        return sections


def test_explain_with_mock_gemini() -> None:
    mock = MockGeminiClient()
    client = TestClient(create_app(db_path=FIXTURE_DB, gemini_client=mock))
    res = client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"})
    assert res.status_code == 200
    body = res.json()
    assert body["mode"] == "llm"
    assert body["disclaimer"] == DISCLAIMER
    assert mock.calls == ["en"]


def test_x_app_key_and_rate_limit() -> None:
    client = TestClient(
        create_app(
            db_path=FIXTURE_DB,
            app_api_key="secret123",
            rate_limit_per_min=2,
            auto_gemini=False,
        )
    )
    # Missing/wrong key -> 401
    assert client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"}).status_code == 401
    # Valid key: 2 allowed, 3rd -> 429
    headers = {"X-App-Key": "secret123"}
    assert client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"}, headers=headers).status_code == 200
    assert client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"}, headers=headers).status_code == 200
    assert client.post("/explain", json={"medicine_id": "med_testamol_500", "lang": "en"}, headers=headers).status_code == 429


def test_tts_validation_and_stream(monkeypatch) -> None:
    import app as app_mod

    class FakeComm:
        def __init__(self, text: str, voice: str, rate: str = "+0%") -> None:
            self.text = text
            self.voice = voice
            self.rate = rate

        async def stream(self):
            yield {"type": "audio", "data": b"ID3FAKEAUDIO"}

    monkeypatch.setattr(app_mod.edge_tts, "Communicate", FakeComm)
    client = TestClient(create_app(db_path=FIXTURE_DB, auto_gemini=False))
    bad_lang = client.post("/tts", json={"text": "hello", "lang": "fr"})
    assert bad_lang.status_code == 422
    ok = client.post("/tts", json={"text": "Hello Dolo 500", "lang": "hi", "rate": 0.5})
    assert ok.status_code == 200
    assert ok.headers["content-type"].startswith("audio/mpeg")
    assert ok.content == b"ID3FAKEAUDIO"
