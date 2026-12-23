# AushadhiMitra

**Offline-first, privacy-by-design, multilingual voice-based medicine information & drug–drug interaction guide**

> [!IMPORTANT]
> **Medical Disclaimer:** *Informational aid only. Not a substitute for a doctor or pharmacist.*  
> The bundled real-world catalog (`data/aushadhimitra.db`, `draft-300-1.0.0`) is tagged **`DRAFT`** pending pharmacist and native-speaker verification. Production/release builds must be generated with `--review-floor PEER_CHECKED`.

---

## Table of Contents

- [Overview & Problem Statement](#overview--problem-statement)
- [Objectives](#objectives)
- [At a Glance](#at-a-glance)
- [Key Features & App Screens](#key-features--app-screens)
- [System Architecture](#system-architecture)
- [Technology Stack](#technology-stack)
- [Project Structure](#project-structure)
- [Data Model, Review Lifecycle & Core Algorithms](#data-model-review-lifecycle--core-algorithms)
- [Safety, Privacy & Guardrails (R1–R7)](#safety-privacy--guardrails-r1r7)
- [Getting Started](#getting-started)
- [API Reference](#api-reference)
- [Testing, Evaluation & Usability Kit](#testing-evaluation--usability-kit)
- [Known Limitations & Production Readiness](#known-limitations--production-readiness)
- [Documentation Index & Governance](#documentation-index--governance)

---

## Overview & Problem Statement

**AushadhiMitra** helps patients and caregivers identify medicines from physical strip photos or brand/text searches, understand their composition and usage in **English (`en`)**, **Hindi (`hi`)**, or **Kannada (`kn`)**, listen to conversational spoken explanations, and screen multiple medicines together for curated drug–drug interactions and duplicate active ingredients.

### Why It Exists

Medicine strips frequently display unfamiliar brand names, fine-print compositions, and dense leaflets primarily in English. At the same time, general-purpose AI chatbots are unsafe for direct medication guidance:

- **Hallucinations:** Unconstrained LLMs can fabricate dosages, indications, or interactions.
- **Opaque sources:** Users cannot inspect where a clinical statement originated.
- **Privacy risks:** Uploading strip photos or personal medication lists exposes sensitive health context.
- **Connectivity & literacy barriers:** Cloud-only, English-only, text-heavy interfaces exclude offline, elderly, and regional-language users.

AushadhiMitra solves these problems by combining **on-device OCR and fuzzy matching**, **deterministic interaction checks**, **curated multilingual records with source attribution**, **humanized TTS**, and **deterministically validated LLM simplification with template fallback**.

---

## Objectives

1. **Curated clinical grounding:** Every medical statement comes from a structured SQLite database (mirrored as JSON for Flutter Web) with explicit `source_id` citations.
2. **Privacy by design:** Strip photos, OCR processing, saved medication lists, and interaction checks stay on-device with no accounts, PII, or analytics.
3. **Human-in-the-loop identification:** Always require explicit user confirmation before displaying medicine details—never auto-accept.
4. **Validated AI simplification:** Constrain optional Gemini simplification (`temperature=0.0`, strict JSON schema) and verify every field deterministically before display, falling back to verified templates on any failure.
5. **Cross-platform offline resilience:** Support Android/iOS (`sqflite` + ML Kit + `flutter_tts`) and Web (in-memory JSON catalog + self-hosted Tesseract.js WASM + neural TTS with browser fallback).
6. **Accessible multilingual experience:** Deliver clear Material 3 typography, large touch targets, and natural spoken guidance in English, Hindi, and Kannada.
7. **Cross-language contract parity:** Enforce identical normalization, fuzzy scoring, and interaction rules in Python and Dart through shared test vectors.

---

## At a Glance

| Dimension | Actual Project Specification |
| :--- | :--- |
| **Client** | Flutter (Material 3, Dart SDK `>=3.2.0 <4.0.0`) — Android, iOS & Web |
| **Backend** | FastAPI (`version = 0.3.0`), Pydantic v2, Uvicorn |
| **Languages** | `en` (English), `hi` (Hindi), `kn` (Kannada)* |
| **Draft Real Catalog** | `draft-300-1.0.0` (`review_floor = DRAFT`) — **300 medicines**, **2,699 brands**, **60 interaction pairs**, **301 sources** |
| **Fixture Datasets** | `data/aushadhimitra.fixture.db` (`fixture-0.2.0`: 10 meds, 8 interactions) · `app/assets/aushadhimitra.fixture.db` (`fixture-0.1.0`: 4 meds, 2 interactions) |
| **On-Device OCR** | Google ML Kit (`google_mlkit_text_recognition`) on Mobile · Self-hosted Tesseract.js WASM (`app/web/ocr/`) on Web |
| **Optional LLM** | Google Gemini via `google-genai` (default `gemini-2.5-flash`, `temperature = 0.0`) |
| **Voice / TTS** | `flutter_tts` on Mobile · `edge-tts` neural voices via `POST /tts` with Web Speech API fallback on Web |

*\*Note: `SHARED_CONTRACT.md` defines `en` and `kn` as active with `hi` reserved for config + data. The current implementation actively includes `hi` across the UI, data templates, catalog DB, speech formatter, backend `AUSHADHIMITRA_SUPPORTED_LANGS` (default `en,hi,kn`), and `NEURAL_VOICES`. Hindi/Kannada UI labels and `DRAFT` dataset translations are marked for native-speaker review.*

---

## Key Features & App Screens

### Core Capabilities

- **Private Camera & Gallery Scanning:** Live camera capture and photo upload on both mobile and web. Web OCR (`app/web/ocr_bridge.js`) applies 2nd–98th percentile contrast stretching to suppress blister-foil glare, a 3×3 sharpening kernel, font-height/confidence line ranking, sparse-text mode (`tessedit_pageseg_mode: '11'`), and a raw-image fallback pass.
- **Noisy OCR Cleanup & Multi-Signal Matching:** `ocr_extractor.dart` strips packaging boilerplate (`Rx`, `IP`, `BP`, `USP`, `MRP`, `Batch`, `Ltd`, salt terms, etc.), removes dosage-form suffixes, prioritizes larger/top OCR lines, and aggregates candidates across the strip.
- **Source-Backed Guidance:** Four structured sections (*Why Take It / Purpose*, *Dosage & Timing*, *Features & Precautions*, *Warning Signs & Side Effects*) with a **Source** button revealing `title`, `publisher`, `url`, `accessed_on`, and `section`.
- **On-Device Multi-Medicine Screening:** Private **My Medicines** list supports single or comma/semicolon/newline/plus-separated input, detects **duplicate active ingredients**, and screens all unique pairs (`n*(n-1)/2`) deterministically against the curated `interaction` table.
- **Humanized Multilingual Voice:** `speech_formatter.dart` expands units/abbreviations (`mg`, `mcg`, `ml`, `mg/ml`, `e.g.`, `i.e.`) into natural spoken phrasing in EN/HI/KN with **Slow**, **Normal**, and **Fast** playback controls and caching for neural MP3 responses.

### Application Screens (`app/lib/screens/`)

| Screen | Role |
| :--- | :--- |
| **`HomeScreen`** | Language selector (EN/HI/KN), camera/gallery scan triggers, brand/OCR search, sample OCR demo (`"DOLO 500 IP..."`), instant Aspirin + Warfarin demo, category chips (`Fever & Pain`, `Heart & BP`, `Diabetes`, `Antibiotics & Gastro`), and navigation shortcuts. |
| **`ConfirmMedicineScreen`** | Mandatory **R6** confirmation screen displaying match %, molecule/strength/form, top-3 choices when ambiguous, or a *Not in database* message. |
| **`MedicineDetailScreen`** | Full 4-section guidance, `llm`/`template` mode badge, **Source** metadata modal, automatic interaction check against saved medicines, Save toggle, and humanized TTS controls. |
| **`MyMedicinesScreen`** | On-device saved list, multi-medicine input, preset regimens (2-drug `Aspirin + Warfarin`, 3-drug `Atorvastatin + Fluconazole + Colchicine`, 3-drug clear `Dolo 500 + PAN 40 + Metformin`), duplicate ingredient alerts, interaction cards (`major` sorted before `moderate`), and spoken warnings. |
| **`DatasetCatalogScreen`** | Browse and filter all 300 medicines (by brand, molecule, or form) and 60 interaction pairs (by query and severity: `ALL` / `MAJOR` / `MODERATE`). |
| **`BatchEvalScreen`** | Mobile-only debug screen that runs `/eval/images` through ML Kit OCR + matcher and writes `eval_results.csv`. |

---

## System Architecture

```mermaid
flowchart TD
    User["User (Android / iOS / Web)"] --> Input["Camera / Gallery / Brand Search"]
    Input --> OCR["On-Device OCR<br/>Mobile: ML Kit | Web: Tesseract.js WASM"]
    OCR --> Match["OCR Cleanup & Fuzzy Matcher<br/>normalize -> Jaro-Winkler + Levenshtein"]
    Match --> Confirm["ConfirmMedicineScreen (R6)<br/>confirm | pick top-3 | not_found"]

    Confirm --> LocalStore["On-Device Store<br/>Mobile: SQLite | Web: JSON Catalog"]
    Confirm --> MyList["MyMedicineList (SharedPreferences)"]
    MyList --> Checker["Deterministic Regimen Checker<br/>Duplicate Molecules + n*(n-1)/2 Pairwise Lookup"]

    Confirm --> APIReq["POST /explain (8s timeout)<br/>{medicine_id, lang} only"]
    APIReq --> FastAPI["FastAPI Backend"]
    FastAPI --> DB["SQLite DB"]
    FastAPI --> Gemini["Optional GoogleGenAIClient<br/>temperature=0.0, JSON schema"]
    Gemini --> Validator["Deterministic Validator (R4)<br/>keys, counts, source_id, EN/KN digits,<br/>foreign drugs, banned phrases"]
    Validator -- "Pass" --> ModeLLM["200 OK (mode='llm')"]
    Validator -- "Fail / Upstream Error" --> ModeTpl["Fallback 200 OK (mode='template')"]
    APIReq -. "Offline / Timeout / Error" .-> LocalStore

    ModeLLM --> Detail["MedicineDetailScreen<br/>4 sections + Source IDs + Disclaimer (R7)"]
    ModeTpl --> Detail
    LocalStore --> Detail
    Checker --> Detail

    Detail --> TTS["Voice Output<br/>Web: POST /tts (edge-tts) -> Web Speech fallback<br/>Mobile: flutter_tts"]
```

---

## Technology Stack

| Layer | Technologies & Packages |
| :--- | :--- |
| **Frontend Framework** | Flutter (Material 3, Dart `>=3.2.0 <4.0.0`) |
| **Mobile Plugins** | `google_mlkit_text_recognition`, `image_picker`, `sqflite`, `path_provider`, `path`, `flutter_tts` |
| **Web Runtime** | Self-hosted `Tesseract.js` WASM (`eng.traineddata.gz`), `getUserMedia` camera modal, Web Speech API fallback, `app/web/vercel.json` cache headers |
| **Shared Client Libs** | `http`, `shared_preferences`, `unorm_dart` |
| **Backend API** | Python 3, FastAPI (`0.3.0`), Uvicorn, Pydantic v2 |
| **LLM & Neural TTS** | `google-genai` (`gemini-2.5-flash`), `edge-tts` (`en-IN-NeerjaExpressiveNeural`, `hi-IN-SwaraNeural`, `kn-IN-SapnaNeural`) |
| **Data & Ingestion** | SQLite (`schema_version = 1`), CSV/JSON pipelines, `requests` (in `ingest_real_data.py`), Indian-Medicine-Dataset CSV, openFDA Drug Label API / DailyMed, Google Translate endpoint (`gtx`) |
| **Testing & Lint** | `pytest`, `httpx` (`TestClient`), `flutter_test`, `flutter_lints` |

---

## Project Structure

```text
Aushadhimitra/
├── app/                         # Flutter monorepo package (Android, iOS, Web)
│   ├── assets/
│   │   ├── aushadhimitra.db     # Bundled draft-300-1.0.0 SQLite DB
│   │   ├── aushadhimitra.fixture.db
│   │   ├── matcher_config.json
│   │   ├── catalog/             # JSON mirror of draft-300-1.0.0 for Flutter Web
│   │   └── fixtures/            # Fictional fixture JSONs
│   ├── lib/
│   │   ├── main.dart            # App bootstrap, Material 3 theme, BACKEND_URL
│   │   ├── core/                # api_service, app_strings, db_service, interaction_checker,
│   │   │                        # matcher, my_medicine_list, normalize, ocr_extractor,
│   │   │                        # speech_formatter, tts_service, web_ocr*, web_tts*
│   │   ├── screens/             # home, confirm_medicine, medicine_detail,
│   │   │                        # my_medicines, dataset_catalog, batch_eval
│   │   └── widgets/app_shell.dart
│   ├── test/                    # contract_test.dart, app_features_test.dart
│   ├── web/                     # index.html, manifest.json, ocr/, ocr_bridge.js, tts_bridge.js, vercel.json
│   └── pubspec.yaml
├── backend/                     # FastAPI service
│   ├── app.py                   # /health, /explain, /tts, CORS, X-App-Key, rate limiter
│   ├── gemini_client.py         # GoogleGenAIClient protocol & SDK implementation
│   ├── validator.py             # Pure R4 output validator (EN & KN)
│   ├── banned_phrases.json      # EN & KN prohibited regex patterns
│   ├── interactions.py / matcher.py / normalize.py
│   ├── requirements.txt
│   └── tests/                   # test_api, test_contract, test_matcher, test_validator
├── data/                        # Schema, validators, builders, ingestion & datasets
│   ├── schema.sql
│   ├── validate_data.py
│   ├── build_db.py
│   ├── ingest_real_data.py
│   ├── fixtures/                # Fictional test data (UNVERIFIED_SAMPLE)
│   ├── templates/               # 300-med / 60-interaction DRAFT CSVs + README.md
│   ├── aushadhimitra.db
│   └── aushadhimitra.fixture.db
├── eval/                        # Evaluation scripts & labels
│   ├── evaluate.py / identification_eval.py
│   ├── interaction_recall.py / latency_report.py / faithfulness_export.py
│   ├── labels.csv / images/ / test_eval.py
├── shared/                      # Shared contract, config & cross-language test vectors
│   ├── CONTRACT.md
│   ├── matcher_config.json
│   └── test_vectors/            # normalize, matcher, interactions, explain_examples
├── docs/                        # README.md, safety-design.md, usability-kit/
├── .env.example
└── SHARED_CONTRACT.md
```

---

## Data Model, Review Lifecycle & Core Algorithms

### SQLite Schema (`data/schema.sql`, `schema_version = 1`)

| Table | Key Columns | Purpose |
| :--- | :--- | :--- |
| `meta` | `key`, `value` | `schema_version`, `data_version`, `built_at`, `review_floor` |
| `source` | `id`, `title`, `publisher`, `url`, `accessed_on`, `section` | Reference metadata shown in the **Source** viewer |
| `medicine` | `id`, `molecule`, `strength`, `form`, `review_status`, `content_json` | Multilingual `purpose`, `timing`, `precautions`, `warning_signs` |
| `brand` | `brand_norm`, `brand_display`, `medicine_id` (FK) | Indexed (`idx_brand_norm`) brand-to-medicine lookup |
| `interaction` | `id`, `molecule_a`, `molecule_b`, `severity`, `review_status`, `advice_json` | Order-independent pairs (`molecule_a < molecule_b`), `major` or `moderate` |

**Review Status Order:** `UNVERIFIED_SAMPLE` < `DRAFT` < `PEER_CHECKED` < `EXPERT_REVIEWED`.

### Normalization (Identical in Python & Dart)

`lowercase` → `Unicode NFKD` → `drop combining marks` → `replace [^a-z0-9] with space` → `collapse spaces` → `trim`

### Fuzzy Match Formula & Thresholds (`shared/matcher_config.json`)

$$\text{score}(a, b) = 0.5 \cdot \text{jaro\_winkler}(a, b) + 0.5 \cdot \left(1 - \frac{\text{levenshtein}(a, b)}{\max(|a|, |b|)}\right)$$

Per medicine, the matcher takes the maximum score across its `brand_norm` values and ranks the top `top_k = 3`:
- `best >= 0.90` **and** `(best - second) >= 0.05` → `"confirm"`
- `best < 0.60` → `"not_found"`
- Otherwise → `"pick"` (user selects from top 3)

---

## Safety, Privacy & Guardrails (R1–R7)

| Rule | Guarantee | Enforcement Mechanism |
| :--- | :--- | :--- |
| **R1** | Curated knowledge only | Facts originate exclusively from SQLite; Gemini receives only retrieved text + target language (`temperature=0.0`, `"Use only the supplied text. Do not add, diagnose, or advise."`). |
| **R2** | No invented clinical facts | Fixtures use fictional drugs (`Testamol 500`, `Demovir`). Drafted real entries are explicitly marked `DRAFT`. |
| **R3** | Source attribution | Every displayed statement includes `source_id`(s); tapping **Source** displays provenance metadata. |
| **R4** | Deterministic fallback | `backend/validator.py` rejects bad schemas, mismatched counts, invalid `source_id`s, unverified numbers/doses (normalizing Kannada digits `೦-೯` → `0-9`), foreign drug names, and banned EN/KN phrases (`backend/banned_phrases.json`). Failures or timeouts (> 8 s) fall back to `template` mode. |
| **R5** | Privacy by design | Photos, OCR, saved lists (`SharedPreferences`), and interaction checks stay on-device. `/explain` accepts only `{medicine_id, lang}` and logs only `medicine_id`, `lang`, `latency_ms`, and `mode`. No accounts, PII, or analytics.* |
| **R6** | Mandatory confirmation | No auto-accept; user explicitly confirms or chooses from top-3 candidates. |
| **R7** | Clear disclaimer | `"Informational aid only. Not a substitute for a doctor or pharmacist."` shown on every result screen and spoken on first launch on mobile. |

*\*On Flutter Web, `POST /tts` transmits the generated spoken script text (capped at 4,000 characters) to synthesize MP3 neural audio; images, user identity, and medication lists are never uploaded.*

### Automated Checks vs. Human Review

- **Validated automatically:** Structural keys, item counts, `source_id` matching, EN/KN numeric/dose preservation, foreign drug-name injection, banned EN/KN phrases, alphabetical interaction pair ordering, and cross-language matcher parity.
- **Requires human review:** Clinical accuracy of `DRAFT` database entries, semantic nuance in machine-translated Hindi/Kannada text, native-speaker review of `hi`/`kn` UI strings, and field OCR accuracy on worn/glare-heavy blister strips.

---

## Getting Started

### Prerequisites

- **Python 3** + `pip`
- **Flutter SDK** (Dart `>=3.2.0 <4.0.0`)
- **Optional:** `GEMINI_API_KEY` (without it, `/explain` operates safely in `template` mode)

### 1. Install Backend Dependencies & Configure `.env`

```bash
# macOS / Linux
python3 -m pip install -r backend/requirements.txt
cp .env.example .env
```

```powershell
# Windows PowerShell
python -m pip install -r backend\requirements.txt
Copy-Item .env.example .env
```

| Env Variable | Default in Code | Purpose |
| :--- | :--- | :--- |
| `GEMINI_API_KEY` | *(unset)* | Optional Gemini API key; enables `llm` mode on `/explain`. |
| `GEMINI_MODEL` | `gemini-2.5-flash` | Gemini model name used by `GoogleGenAIClient`. |
| `APP_API_KEY` | *(empty)* | Optional shared secret enforced via `X-App-Key` header. |
| `AUSHADHIMITRA_DB_PATH` | `data/aushadhimitra.db` (fallback: fixture DB) | SQLite database path. (`.env.example` sets `data/aushadhimitra.fixture.db`.) |
| `AUSHADHIMITRA_SUPPORTED_LANGS` | `en,hi,kn` | Comma-separated language codes accepted by `/explain` and `/tts`. |

### 2. Validate & Build SQLite Database

```bash
# Development fixture DB (fictional drugs, UNVERIFIED_SAMPLE)
python3 data/validate_data.py --data-dir data/fixtures
python3 data/build_db.py --data-dir data/fixtures --out data/aushadhimitra.fixture.db

# Release DB (includes only PEER_CHECKED and EXPERT_REVIEWED rows)
python3 data/validate_data.py --data-dir data/templates
python3 data/build_db.py --data-dir data/templates --out data/aushadhimitra.db --review-floor PEER_CHECKED
```

### 3. Run the FastAPI Backend

```bash
uvicorn backend.app:app --host 0.0.0.0 --port 8000
```

> **Import-path note:** `backend/app.py` imports sibling modules (`gemini_client`, `validator`). If running from the repository root raises `ModuleNotFoundError`, start it with:
> ```bash
> uvicorn app:app --app-dir backend --host 0.0.0.0 --port 8000
> ```

### 4. Run the Flutter Client

```bash
cd app
flutter pub get

# Default (Android emulator -> 10.0.2.2:8000; others/Web -> 127.0.0.1:8000)
flutter run

# Web (Chrome) with explicit backend URL
flutter run -d chrome --dart-define=BACKEND_URL=http://127.0.0.1:8000

# Production Web build (Vercel cache headers in app/web/vercel.json)
flutter build web --dart-define=BACKEND_URL=https://your-backend-url.example.com
```

---

## API Reference

- **Base version:** `0.3.0` (`backend/app.py`)
- **CORS:** `http(s)://localhost(:port)`, `http(s)://127.0.0.1(:port)`, and `https://*.vercel.app`
- **Rate limiting:** Sliding-window per-IP limit of **60 requests / 60 seconds** on `/explain` and `/tts`
- **Auth:** Optional `X-App-Key` header when `APP_API_KEY` is non-empty

| Method | Endpoint | Description | Responses |
| :--- | :--- | :--- | :--- |
| `GET` | `/health` | Service health & SQLite `meta.data_version` | `200`, `503` |
| `POST` | `/explain` | Simplified or template medicine guidance | `200`, `401`, `404`, `422`, `429`, `503` |
| `POST` | `/tts` | Neural MP3 audio synthesis via `edge-tts` | `200`, `401`, `422`, `429`, `503` |

### `GET /health`

```json
{ "status": "ok", "data_version": "draft-300-1.0.0" }
```

### `POST /explain`

```json
// Request
{ "medicine_id": "med_testamol_500", "lang": "en" }

// Response (200 OK)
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

### `POST /tts`

```json
// Request (text trimmed & capped at 4,000 chars)
{ "text": "Here is your guide for Dolo 500.", "lang": "en", "rate": 0.5 }
```

Returns `audio/mpeg` with `X-Voice-Name` set to `en-IN-NeerjaExpressiveNeural` (`en`), `hi-IN-SwaraNeural` (`hi`), or `kn-IN-SapnaNeural` (`kn`).

---

## Testing, Evaluation & Usability Kit

### Automated Tests

```bash
# Backend & eval test suites (API, contract, matcher, validator, eval)
python3 -m pytest -v backend/tests/ eval/test_eval.py

# Flutter contract & feature tests
cd app && flutter test
```

### Evaluation Scripts (`eval/`)

| Script | Purpose | Command |
| :--- | :--- | :--- |
| `interaction_recall.py` | Recall & false-alert count vs. `shared/test_vectors/interactions.json` | `python3 eval/interaction_recall.py` |
| `faithfulness_export.py` | Exports `eval/faithfulness_checklist.csv` across all meds in `en` & `kn` | `python3 eval/faithfulness_export.py` |
| `evaluate.py` | Top-1 / top-3 accuracy from `eval_results.csv` vs. `eval/labels.csv` | `python3 eval/evaluate.py --labels eval/labels.csv --results eval/eval_results.csv` |
| `identification_eval.py` | Top-1 / top-3 accuracy + per-class top-1 error breakdown | `python3 eval/identification_eval.py --labels eval/labels.csv --results eval/eval_results.csv` |
| `latency_report.py` | Aggregates `/explain` logs (`count`, `p50_ms`, `p95_ms`, `max_ms`, modes, langs) | `python3 eval/latency_report.py --log-file backend.log` |

### Usability Study Kit (`docs/usability-kit/`)

- **`consent-form.md`:** Voluntary study notice (fictional sample drugs, zero PII).
- **`task-script.md`:** 4 tasks covering scan/confirm (`Testamol 500`), EN/KN audio & toggle, saving `Demovir 200` to My Medicine List, and inspecting interaction warnings & `Source` IDs.
- **`sus-questionnaire.md`:** Standard 10-item System Usability Scale with scoring formula (0–100; ≥ 68 is above average).

---

## Known Limitations & Production Readiness

1. **Clinical & translation sign-off pending:** `data/templates/*.csv` and `data/aushadhimitra.db` are tagged `DRAFT`. Pharmacist review and native Hindi/Kannada speaker review are required before promoting rows to `PEER_CHECKED` / `EXPERT_REVIEWED`.
2. **Real-world OCR benchmark incomplete:** `eval/images/` contains only `.gitkeep` and `eval/labels.csv` has 3 sample rows. `BatchEvalScreen` is mobile-only (Android/iOS).
3. **Ingestion script dependency:** `data/ingest_real_data.py` imports `requests`, which is not listed in `backend/requirements.txt`.
4. **Fixture DB version skew:** `data/aushadhimitra.fixture.db` is `fixture-0.2.0` (10 meds, 8 interactions), whereas `app/assets/aushadhimitra.fixture.db` is `fixture-0.1.0` (4 meds, 2 interactions).
5. **Contract vs. implementation note:** Keep `SHARED_CONTRACT.md` aligned with the active `hi` support and `/tts` endpoint if both team members agree on updating the binding contract.

---

## Documentation Index & Governance

### Repository Docs
- [`SHARED_CONTRACT.md`](SHARED_CONTRACT.md) (mirror: [`shared/CONTRACT.md`](shared/CONTRACT.md)) — Binding rules, schema, API, and test-vector contract
- [`docs/README.md`](docs/README.md) — Backend & data setup guide
- [`docs/safety-design.md`](docs/safety-design.md) — Guardrail chain and validation boundaries
- [`docs/usability-kit/`](docs/usability-kit/) — Usability study protocol, consent form, and SUS sheet
- [`data/templates/README.md`](data/templates/README.md) — CSV authoring format and DB build commands

### Monorepo Ownership (`SHARED_CONTRACT.md`)
- **Dev A:** `/data`, `/backend`, `/eval`, `/docs`
- **Dev B:** `/app`
- **Shared (mutual agreement required):** `/shared`, `SHARED_CONTRACT.md`
- **Branching:** Feature branches merged to `main` via PR (one phase per PR).
