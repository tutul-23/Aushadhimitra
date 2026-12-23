# AushadhiMitra

**Offline-first, privacy-by-design, multilingual voice-based medicine & interaction guide**

> [!IMPORTANT]
> **Disclaimer:** *Informational aid only. Not a substitute for a doctor or pharmacist.*  
> Curated data in `data/aushadhimitra.db` (`draft-300-1.0.0`) is tagged `DRAFT` pending clinical and native-speaker review. Release builds must use `--review-floor PEER_CHECKED`.

| Aspect | Details |
| :--- | :--- |
| **Client** | Flutter (Material 3, Dart `>=3.2.0 <4.0.0`) — Android, iOS & Web |
| **Backend** | FastAPI (`0.3.0`), Pydantic v2, Uvicorn |
| **Languages** | English (`en`), Hindi (`hi`), Kannada (`kn`) |
| **Database** | SQLite (`schema_version = 1`): 300 medicines, 2,699 brands, 60 interaction pairs, 301 sources (`DRAFT`) |
| **OCR** | On-device ML Kit (Mobile) · Self-hosted Tesseract.js WASM (Web) |
| **Optional LLM** | Google Gemini (`gemini-2.5-flash`, `temperature=0.0`, deterministic validator + template fallback) |
| **Voice / TTS** | `flutter_tts` (Mobile) · `edge-tts` neural voices via `/tts` with Web Speech API fallback (Web) |

---

## Key Features

- **On-device medicine scanning:** Scan strips with live camera or gallery upload; photos never leave the device.
- **Noise-resistant fuzzy matching:** Strips packaging boilerplate (`Rx`, `IP`, `MRP`, `Batch`, etc.) and scores candidates using Jaro-Winkler + Levenshtein similarity.
- **Mandatory confirmation (R6):** Never auto-accepts a match; users confirm the exact medicine or pick from the top 3.
- **Curated guidance with sources (R1, R3):** Shows *Purpose*, *Dosage & Timing*, *Precautions*, and *Warning Signs* with a **Source** button revealing provenance metadata.
- **Safe LLM fallback (R4):** Optional Gemini simplification passes strict schema, `source_id`, digit/dose (EN & KN), foreign-drug, and banned-phrase checks; any failure or timeout (> 8 s) falls back to verified template text.
- **Deterministic regimen screening:** Private on-device **My Medicines** list checks duplicate active ingredients and all pairwise (`n*(n-1)/2`) interactions with no LLM.
- **Multilingual humanized speech:** Natural spoken scripts expanding abbreviations (`mg`, `mcg`, `ml`, `e.g.`) with Slow/Normal/Fast speed controls in `en`, `hi`, and `kn`.
- **Dataset explorer & batch eval:** Browse/filter all 300 medicines and 60 interactions; mobile debug screen runs batch OCR evaluation to `eval_results.csv`.

---

## Architecture

```mermaid
flowchart LR
    U[User] --> S["Camera / Upload / Search"]
    S --> O["On-Device OCR<br/>ML Kit / Tesseract.js"]
    O --> M["Normalize & Fuzzy Match"]
    M --> C["Confirm Match (R6)"]
    C --> D["Local Store<br/>SQLite / JSON Catalog"]
    C --> I["On-Device Interaction<br/>& Duplicate Checker"]
    C -->|"POST /explain<br/>{medicine_id, lang}"| B["FastAPI Backend"]
    B --> G["Gemini (optional)<br/>+ Validator (R4)"]
    G --> R["Detail Screen + Source IDs<br/>+ Disclaimer (R7)"]
    D -. "Offline / 8s timeout" .-> R
    I --> R
    R --> T["TTS: edge-tts / flutter_tts"]
```

---

## Tech Stack

| Layer | Technologies |
| :--- | :--- |
| **App** | Flutter, Material 3, `sqflite`, `shared_preferences`, `http`, `unorm_dart`, `image_picker`, `path`, `path_provider`, `google_mlkit_text_recognition`, `flutter_tts` |
| **Web Assets** | Self-hosted `Tesseract.js` WASM (`app/web/ocr/`), `ocr_bridge.js`, `tts_bridge.js`, `vercel.json` |
| **Backend** | Python 3, FastAPI, Uvicorn, Pydantic v2, `google-genai`, `edge-tts` |
| **Data** | SQLite, CSV/JSON templates, `data/validate_data.py`, `data/build_db.py`, `data/ingest_real_data.py` |
| **Testing** | `pytest`, `httpx`, `flutter_test`, `flutter_lints` |

---

## Project Structure

```text
Aushadhimitra/
├── app/                         # Flutter application (Android/iOS/Web)
│   ├── assets/                  # Bundled SQLite DBs, matcher_config.json, catalog/ & fixtures/ JSON
│   ├── lib/
│   │   ├── main.dart            # App bootstrap, theme, BACKEND_URL config
│   │   ├── core/                # api_service, db_service, matcher, normalize, ocr_extractor,
│   │   │                        # interaction_checker, my_medicine_list, speech_formatter, tts_service,
│   │   │                        # web_ocr/web_tts bridges, app_strings
│   │   ├── screens/             # home, confirm_medicine, medicine_detail, my_medicines,
│   │   │                        # dataset_catalog, batch_eval
│   │   └── widgets/app_shell.dart
│   ├── test/                    # contract_test.dart, app_features_test.dart
│   ├── web/                     # index.html, ocr/ (Tesseract WASM), ocr_bridge.js, tts_bridge.js, vercel.json
│   └── pubspec.yaml
├── backend/                     # FastAPI backend
│   ├── app.py                   # /health, /explain, /tts, CORS, X-App-Key auth, rate limiter
│   ├── gemini_client.py         # GoogleGenAIClient (temperature=0.0, JSON schema)
│   ├── validator.py             # Deterministic R4 output validator (EN & KN digits/phrases)
│   ├── banned_phrases.json      # EN & KN prohibited directive/diagnostic regexes
│   ├── matcher.py / normalize.py / interactions.py
│   ├── requirements.txt
│   └── tests/                   # test_api, test_contract, test_matcher, test_validator
├── data/                        # SQLite schema, scripts, templates, fixtures & built DBs
│   ├── schema.sql
│   ├── validate_data.py
│   ├── build_db.py
│   ├── ingest_real_data.py      # Draft ingestion (Indian-Medicine-Dataset + openFDA)
│   ├── fixtures/                # Fictional test data (UNVERIFIED_SAMPLE)
│   └── templates/               # 300-med / 60-interaction DRAFT CSVs + README
├── eval/                        # Accuracy, recall, latency & faithfulness scripts
│   ├── evaluate.py / identification_eval.py
│   ├── interaction_recall.py / latency_report.py / faithfulness_export.py
│   ├── labels.csv / images/ / test_eval.py
├── shared/                      # Binding contract, matcher_config.json & test_vectors/
├── docs/                        # README.md, safety-design.md, usability-kit/
├── .env.example
└── SHARED_CONTRACT.md
```

---

## Getting Started

### Prerequisites

- **Python 3** with `pip`
- **Flutter SDK** (Dart `>=3.2.0 <4.0.0`)
- **Optional:** Google Gemini API key (if omitted, `/explain` runs cleanly in `template` mode)

### 1. Backend Setup

```bash
python3 -m pip install -r backend/requirements.txt
cp .env.example .env
```

On Windows PowerShell:

```powershell
python -m pip install -r backend\requirements.txt
Copy-Item .env.example .env
```

Configure `.env` (never commit secrets):

| Variable | Default | Description |
| :--- | :--- | :--- |
| `GEMINI_API_KEY` | *(unset)* | Optional Gemini API key. If unset, `/explain` serves curated `template` responses. |
| `GEMINI_MODEL` | `gemini-2.5-flash` | Model passed to `google-genai`. |
| `APP_API_KEY` | *(empty)* | Optional shared secret required in `X-App-Key` header on `/explain` and `/tts`. |
| `AUSHADHIMITRA_DB_PATH` | `data/aushadhimitra.db` (if present, else fixture DB) | SQLite database path. (Note: `.env.example` sets `data/aushadhimitra.fixture.db`.) |
| `AUSHADHIMITRA_SUPPORTED_LANGS` | `en,hi,kn` | Comma-separated languages accepted by `/explain` and `/tts`. |

### 2. Validate & Build SQLite Databases

Fixture database (fictional drugs, `UNVERIFIED_SAMPLE`):

```bash
python3 data/validate_data.py --data-dir data/fixtures
python3 data/build_db.py --data-dir data/fixtures --out data/aushadhimitra.fixture.db
```

Release database (filters rows to `review_status >= PEER_CHECKED`):

```bash
python3 data/validate_data.py --data-dir data/templates
python3 data/build_db.py --data-dir data/templates --out data/aushadhimitra.db --review-floor PEER_CHECKED
```

> **Note:** `data/ingest_real_data.py` requires the `requests` package (not listed in `backend/requirements.txt`) to regenerate `data/templates/*.csv` from Indian-Medicine-Dataset and openFDA.

### 3. Run the Backend

```bash
uvicorn backend.app:app --host 0.0.0.0 --port 8000
```

> **Note:** `backend/app.py` uses sibling module imports (`from gemini_client import ...`, `from validator import ...`). If running from the repo root throws `ModuleNotFoundError`, run with `uvicorn app:app --app-dir backend --host 0.0.0.0 --port 8000`.

### 4. Run the Flutter App

```bash
cd app
flutter pub get
flutter run
```

Override the backend URL at build/run time using `--dart-define`:

```bash
# Flutter Web
flutter run -d chrome --dart-define=BACKEND_URL=http://127.0.0.1:8000

# Production Web Build (Vercel headers configured in app/web/vercel.json)
flutter build web --dart-define=BACKEND_URL=https://your-backend-url.example.com
```

Default backend URLs when `BACKEND_URL` is not set:
- Android emulator: `http://10.0.2.2:8000`
- Other platforms / Web: `http://127.0.0.1:8000`

---

## API Reference

FastAPI app (`backend/app.py`, `version = "0.3.0"`).  
- **CORS:** Allows `localhost` / `127.0.0.1` (any port) and `https://*.vercel.app`.  
- **Rate limit:** 60 requests / 60 seconds per client IP on `/explain` and `/tts`.  
- **Auth:** Optional `X-App-Key` header when `APP_API_KEY` is configured.

| Method | Path | Purpose | Status Codes |
| :--- | :--- | :--- | :--- |
| `GET` | `/health` | Health check + DB `data_version` | `200`, `503` |
| `POST` | `/explain` | Curated/validated simplified guidance | `200`, `401`, `404`, `422`, `429`, `503` |
| `POST` | `/tts` | Neural MP3 audio synthesis via `edge-tts` | `200`, `401`, `422`, `429`, `503` |

### `GET /health`

```json
{
  "status": "ok",
  "data_version": "draft-300-1.0.0"
}
```

### `POST /explain`

Request:

```json
{
  "medicine_id": "med_testamol_500",
  "lang": "en"
}
```

Response (`200 OK`):

```json
{
  "medicine_id": "med_testamol_500",
  "lang": "en",
  "mode": "template",
  "sections": {
    "purpose": [{ "text": "...", "source_id": "SRC_FIXTURE_01" }],
    "timing": [{ "text": "...", "source_id": "SRC_FIXTURE_01" }],
    "precautions": [{ "text": "...", "source_id": "SRC_FIXTURE_01" }],
    "warning_signs": [{ "text": "...", "source_id": "SRC_FIXTURE_01" }]
  },
  "source_ids": ["SRC_FIXTURE_01"],
  "disclaimer": "Informational aid only. Not a substitute for a doctor or pharmacist."
}
```

Backend logs **only** `medicine_id`, `lang`, `latency_ms`, and `mode`.

### `POST /tts`

Request:

```json
{
  "text": "Here is your guide for Dolo 500.",
  "lang": "en",
  "rate": 0.5
}
```

- Returns `audio/mpeg` with header `X-Voice-Name`:
  - `en`: `en-IN-NeerjaExpressiveNeural`
  - `hi`: `hi-IN-SwaraNeural`
  - `kn`: `kn-IN-SapnaNeural`
- `text` is trimmed and capped at 4,000 characters.

---

## Testing & Evaluation

### Run Tests

```bash
# Backend & eval unit/contract tests
python3 -m pytest -v backend/tests/ eval/test_eval.py

# Flutter contract & feature tests
cd app && flutter test
```

### Run Evaluation Scripts

```bash
# Interaction recall & false alerts against shared test vectors
python3 eval/interaction_recall.py

# Export human faithfulness review checklist CSV
python3 eval/faithfulness_export.py

# Score batch OCR results (generated by mobile BatchEvalScreen)
python3 eval/evaluate.py --labels eval/labels.csv --results eval/eval_results.csv
python3 eval/identification_eval.py --labels eval/labels.csv --results eval/eval_results.csv

# Aggregate backend /explain latency logs (p50, p95, max)
python3 eval/latency_report.py --log-file path/to/backend.log
```

---

## Safety Guardrails (R1–R7)

- **R1:** Only curated DB facts; LLM only simplifies/translates supplied text.
- **R2:** No fabricated clinical content or fake citations (`Testamol 500`, `Demovir` used for fixtures).
- **R3:** Every displayed claim links to `source_id`(s) via the **Source** button.
- **R4:** Invalid/failed LLM output falls back to verified `template` text.
- **R5:** Photos and My Medicine List stay on-device; no accounts, PII, or analytics.
- **R6:** Always requires user confirmation; never auto-accepts a match.
- **R7:** Disclaimer shown on every result screen (and spoken on first launch on mobile).

---

## Documentation Index

- [`SHARED_CONTRACT.md`](SHARED_CONTRACT.md) — Binding monorepo contract (mirror: [`shared/CONTRACT.md`](shared/CONTRACT.md))
- [`docs/README.md`](docs/README.md) — Backend & data quick guide
- [`docs/safety-design.md`](docs/safety-design.md) — Guardrail chain & automated vs. human review boundaries
- [`docs/usability-kit/`](docs/usability-kit/) — Consent form, task script & SUS questionnaire
- [`data/templates/README.md`](data/templates/README.md) — CSV template schema & build instructions
