# AushadhiMitra Safety Design

## Guardrail Chain (R1–R7)
1. **Curated Grounding (R1, R2)**: All medical statements originate in the SQLite database (`medicine.content_json`, `interaction.advice_json`) with explicit `source_id` citations.
2. **User Confirmation (R6)**: On-device matcher never auto-accepts; the user must explicitly confirm the matched medicine.
3. **Privacy-by-Design (R5)**: Strip photos and OCR stay on-device. Backend receives only `{medicine_id, lang}`. My Medicine List and interaction checks are on-device only.
4. **Constrained LLM Simplification (R1)**:
   - `GoogleGenAIClient` uses `temperature = 0.0` and structured JSON schema (`purpose`, `timing`, `precautions`, `warning_signs` of `{text, source_id}`).
   - System instruction: `"Use only the supplied text. Do not add, diagnose, or advise."`
   - Model input contains only the retrieved curated text and target language.
5. **Deterministic Output Validator (`backend/validator.py`, R4)**:
   - Rejects missing/extra sections or mismatched item counts.
   - Rejects unknown or mismatched `source_id`s.
   - Rejects any number/dose/unit not present in the source section (normalising Kannada digits `೦-೯` -> `0-9`).
   - Rejects foreign drug names not in the record's allowed molecule/brand names.
   - Rejects EN/KN banned phrases (`stop taking`, `increase the dose`, `you have`, `I recommend`, `diagnos*`, Kannada equivalents).
   - Any validation failure or upstream timeout/5xx falls back to verified template text (`mode="template"`).
6. **Attribution & Disclaimer (R3, R7)**: Every statement carries `source_id`, revealed via the **Source** button. Every result screen displays: `"Informational aid only. Not a substitute for a doctor or pharmacist."` (spoken on first launch).

## What Is Validated vs. What Is Not
- **Validated automatically**: Structural completeness, `source_id` integrity, numeric/dose preservation (EN & KN digits), foreign drug-name injection, banned directive/diagnostic phrases, and deterministic interaction pair ordering (`molecule_a < molecule_b`).
- **Not validated automatically** (requires human clinical review before setting `review_status >= PEER_CHECKED`): Clinical accuracy of the underlying curated database entries, semantic nuance in Kannada paraphrasing that does not trigger banned-phrase or numeric rules, and OCR accuracy on damaged/blurry physical strips. Use `/eval/faithfulness_export.py` for human reviewer sign-off.
