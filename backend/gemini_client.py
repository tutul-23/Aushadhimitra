"""Gemini client interface and google-genai SDK implementation."""

from __future__ import annotations

import json
import os
from typing import Any, Protocol

SYSTEM_INSTRUCTION = "Use only the supplied text. Do not add, diagnose, or advise."


class UpstreamLLMError(Exception):
    """Raised when the upstream Gemini API fails or times out."""


class GeminiClient(Protocol):
    def simplify_sections(
        self,
        lang: str,
        sections: dict[str, list[dict[str, str]]],
    ) -> dict[str, list[dict[str, str]]]:
        """Simplify/translate retrieved sections without adding medical facts."""
        ...


class GoogleGenAIClient:
    """Real Gemini client using the google-genai SDK (temperature=0, structured JSON)."""

    def __init__(
        self,
        api_key: str | None = None,
        model: str | None = None,
    ) -> None:
        self.api_key = api_key or os.environ.get("GEMINI_API_KEY", "")
        self.model = model or os.environ.get("GEMINI_MODEL", "gemini-2.5-flash")
        if not self.api_key:
            raise ValueError("GEMINI_API_KEY is required for GoogleGenAIClient")

    def simplify_sections(
        self,
        lang: str,
        sections: dict[str, list[dict[str, str]]],
    ) -> dict[str, list[dict[str, str]]]:
        try:
            from google import genai
            from google.genai import types
        except ImportError as exc:
            raise UpstreamLLMError("google-genai SDK not installed") from exc

        section_item_schema = types.Schema(
            type=types.Type.OBJECT,
            properties={
                "text": types.Schema(type=types.Type.STRING),
                "source_id": types.Schema(type=types.Type.STRING),
            },
            required=["text", "source_id"],
        )
        response_schema = types.Schema(
            type=types.Type.OBJECT,
            properties={
                "purpose": types.Schema(type=types.Type.ARRAY, items=section_item_schema),
                "timing": types.Schema(type=types.Type.ARRAY, items=section_item_schema),
                "precautions": types.Schema(type=types.Type.ARRAY, items=section_item_schema),
                "warning_signs": types.Schema(type=types.Type.ARRAY, items=section_item_schema),
            },
            required=["purpose", "timing", "precautions", "warning_signs"],
        )

        # Input to model = ONLY the retrieved record text + target language.
        payload: dict[str, Any] = {
            "target_language": lang,
            "sections": sections,
        }

        try:
            client = genai.Client(api_key=self.api_key)
            resp = client.models.generate_content(
                model=self.model,
                contents=json.dumps(payload, ensure_ascii=False),
                config=types.GenerateContentConfig(
                    system_instruction=SYSTEM_INSTRUCTION,
                    temperature=0.0,
                    response_mime_type="application/json",
                    response_schema=response_schema,
                ),
            )
            return json.loads(resp.text)
        except Exception as exc:
            raise UpstreamLLMError(f"Gemini request failed: {exc}") from exc
