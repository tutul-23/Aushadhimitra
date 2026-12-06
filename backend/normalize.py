"""Contract-identical text normalisation for AushadhiMitra."""

from __future__ import annotations

import re
import unicodedata


def normalize_text(text: str) -> str:
    """Normalise string identically to Dart implementation:
    lowercase -> Unicode NFKD -> drop combining marks ->
    replace every char not in [a-z0-9] with a space -> collapse spaces -> trim.
    """
    s = text.lower()
    s = unicodedata.normalize("NFKD", s)
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    s = re.sub(r"[^a-z0-9]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s
