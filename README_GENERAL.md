# AushadhiMitra — General Project Summary

> **Disclaimer:** *Informational aid only. Not a substitute for a doctor or pharmacist.*

---

## 1. Project Purpose

**AushadhiMitra** is an **offline-first, privacy-by-design, multilingual, voice-based medicine information and drug–drug interaction guide**. It helps users identify medicines from strip photos (via on-device OCR) or text queries, review structured medicine guidance in **English (`en`)**, **Hindi (`hi`)**, or **Kannada (`kn`)**, hear spoken explanations, and screen multiple medicines together for curated drug–drug interactions and duplicate active ingredients.

The project is engineered as a monorepo with strict safety guardrails: all medical knowledge originates exclusively from a curated local SQLite database (with an equivalent JSON catalog for Flutter Web), every displayed claim carries explicit `source_id` attribution, users must manually confirm every matched medicine, and any optional LLM simplification is deterministically validated before display—falling back to verified template text whenever validation fails or the backend is unreachable.

---

## 2. Problem Statement

Patients and caregivers frequently encounter medicine strips with unfamiliar brand names, dense technical leaflets, small print, and language barriers. Checking whether multiple prescribed or over-the-counter medicines share the same active ingredient or interact with one another is difficult without reliable clinical context. At the same time, general-purpose AI tools pose concrete risks when applied to healthcare information:

- **Hallucinations & ungrounded advice:** Free-form LLMs can invent dosages, drug interactions, or diagnoses.
- **Lack of traceability:** Users cannot verify where a medical statement came from.
- **Privacy exposure:** Uploading photos of medicine strips or personal medication lists to external servers risks leaking sensitive health information.
- **Connectivity & literacy barriers:** Relying solely on cloud APIs or dense English text excludes offline, low-connectivity, elderly, or regional-language users.

AushadhiMitra addresses these challenges by combining **on-device OCR and matching**, **deterministic interaction screening**, **curated multilingual records with source attribution**, **humanized text-to-speech**, and **strictly constrained, validated LLM simplification**.

---

## 3. Objectives

1. **Ground all clinical information in curated data** with traceable `source_id` citations and a formal review hierarchy (`UNVERIFIED_SAMPLE` → `DRAFT` → `PEER_CHECKED` → `EXPERT_REVIEWED`).
2. **Protect user privacy** by keeping strip photos, OCR processing, saved medication lists, and interaction checks on-device with no user accounts, no PII, and no analytics.
3. **Prevent silent misidentification** by requiring explicit user confirmation before displaying medicine details (no auto-accept).
4. **Guarantee safe language simplification** using a deterministic validator that blocks unverified numbers/doses, foreign drug names, missing citations, and banned directive/diagnostic phrases.
5. **Operate reliably offline and across platforms** (Android/iOS via SQLite + ML Kit + Flutter TTS; Web via in-memory JSON catalog + Tesseract.js WASM + neural TTS with browser fallback).
6. **Support multilingual accessibility** across English, Hindi, and Kannada with large high-contrast typography and conversational spoken scripts.
7. **Maintain cross-language parity** between Python (backend/data) and Dart (frontend) through a binding shared contract and shared test vectors.

---

## 4. Binding Safety & Privacy Principles (R1–R7)

Defined in [`SHARED_CONTRACT.md`](SHARED_CONTRACT.md) (and [`shared/CONTRACT.md`](shared/CONTRACT.md)):

| Rule | Principle | How It Is Enforced in the Project |
| :--- | :--- | :--- |
| **R1** | Curated knowledge only | Medical facts come solely from the SQLite database (`medicine.content_json`, `interaction.advice_json`). Gemini only simplifies/translates supplied text at `temperature=0.0`. |
| **R2** | No fabricated clinical content | Demo/test fixtures use fictional drugs (`Testamol 500`, `Demovir`). Real drafted entries in `data/templates/` are tagged `DRAFT` pending clinical review. |
| **R3** | Source attribution | Every statement carries `source_id`(s). A **Source** button reveals full source metadata (title, publisher, URL, accessed date, section). |
| **R4** | Safe fallback | Any LLM output failing `backend/validator.py`, or any backend error/timeout (> 8 s), falls back to verified template text (`mode="template"`). |
| **R5** | Privacy-by-design | Photos stay on-device. `/explain` sends only `{medicine_id, lang}` and logs only `medicine_id`, `lang`, `latency_ms`, and `mode`. My Medicine List is stored locally via `SharedPreferences`. No accounts, PII, or analytics. |
| **R6** | Mandatory user confirmation | The matcher returns `"confirm"`, `"pick"`, or `"not_found"`. No result is ever auto-accepted without explicit user confirmation. |
| **R7** | Visible & spoken disclaimer | `"Informational aid only. Not a substitute for a doctor or pharmacist."` appears on every result screen and is spoken on first launch on mobile platforms. |

> **Implementation Note on `/tts`:** While `/explain` strictly receives only `{medicine_id, lang}`, the optional backend neural TTS endpoint (`POST /tts`) receives the generated spoken text, language code, and speech rate to synthesize MP3 audio via `edge-tts` when used on Flutter Web. No photos, user identifiers, or persistent logs of text payloads are stored.

---

## 5. Key Features

### Medicine Identification
- **Live Camera Scan & Strip Photo Upload:**
  - *Mobile (Android/iOS):* On-device OCR using Google ML Kit Text Recognition (`google_mlkit_text_recognition`) with `image_picker`.
  - *Web:* Self-hosted **Tesseract.js** WASM engine (`app/web/ocr/`) via `app/web/ocr_bridge.js`, featuring a live camera modal, file upload fallback, percentile contrast stretching (2nd–98th percentile) to suppress blister-foil glare, a 3×3 sharpening kernel, font-height/confidence line ranking, `tessedit_pageseg_mode: '11'` (sparse text), and a raw-image fallback pass.
- **Brand & OCR Text Search:** Direct query matching or multi-signal noisy OCR extraction that strips packaging boilerplate (e.g., `IP`, `USP`, `MRP`, `Batch`, `Ltd`), strips dosage-form suffixes, weights top/larger lines higher, and aggregates candidates across the entire strip.
- **Mandatory Confirmation Flow:** Displays match percentage, active ingredient/strength/form preview, top-3 candidate selection when ambiguous, or a clear "Not in database" message.
- **Built-in Demo Helpers:** Includes a sample OCR button (`"DOLO 500 IP..."`), an instant Aspirin + Warfarin interaction demo, and category quick-example chips (`Fever & Pain`, `Heart & BP`, `Diabetes`, `Antibiotics & Gastro`).

### Medicine Guidance & Source Transparency
- Structured 4-section guidance: **Why Take It (Purpose)**, **Dosage & Timing**, **Features & Precautions**, and **Warning Signs & Side Effects**.
- Mode indicator (`llm` vs. `template`) and per-statement **Source** viewer backed by the `source` table.
- Automatic check against the user's saved **My Medicines** list on the detail screen.
- Debug/draft data banner displayed when records below `PEER_CHECKED` are present.

### Multilingual Voice & Accessibility
- Runtime language switching between **English (`en`)**, **Hindi (`hi`)**, and **Kannada (`kn`)** persisted locally via `SharedPreferences`.
- Speech script humanizer (`app/lib/core/speech_formatter.dart`) converts clinical abbreviations (`mg`, `mcg`, `ml`, `mg/ml`, `e.g.`, `i.e.`) into natural spoken phrasing in all three languages.
- Adjustable playback speed (**Slow**, **Normal**, **Fast**) and play/stop controls.
- Voice engine hierarchy:
  - *Web:* Prefers backend neural voices (`POST /tts` with `edge-tts`: `en-IN-NeerjaExpressiveNeural`, `hi-IN-SwaraNeural`, `kn-IN-SapnaNeural`) with client-side audio caching, falling back to browser Web Speech API with scored voice selection and chunked playback.
  - *Mobile:* Uses `flutter_tts` with `en-IN`, `hi-IN`, and `kn-IN` locales.
- Accessible Material 3 light theme (`AppColors`) with high-contrast text, minimum 56×56 touch targets, and centered responsive layout.

### Multi-Medicine Regimen Screening
- Private, on-device **My Medicines** list (no login, no cloud sync).
- Supports adding medicines individually or as comma/semicolon/newline/plus-separated lists (e.g., `"Ecosprin 75, Warfarin, Atorva"`).
- **Duplicate Active Ingredient Detection:** Flags when two or more saved brands share the same active molecule to warn against accidental double dosing.
- **Deterministic Pairwise Interaction Screening:** Checks all unique molecule pairs (`n*(n-1)/2`) against the curated `interaction` table using alphabetical ordering (`molecule_a < molecule_b`), sorts `major` before `moderate`, and provides spoken warnings.
- Includes one-tap preset regimens (2-drug `Aspirin + Warfarin`, 3-drug `Atorvastatin + Fluconazole + Colchicine`, and 3-drug clear `Dolo 500 + PAN 40 + Metformin`).

### Dataset Explorer & Debug Evaluation
- **Dataset Catalog Screen:** Browse and filter all curated medicines (by brand, molecule, or form) and interaction pairs (by text and severity: `ALL`, `MAJOR`, `MODERATE`).
- **Batch Evaluation Screen (Mobile Debug):** Runs local strip images from `/eval/images` through ML Kit OCR and the matcher, exporting `eval_results.csv` for accuracy scoring with `/eval/evaluate.py` and `/eval/identification_eval.py`.

---

## 6. System Modules

| Module | Directory | Responsibility |
| :--- | :--- | :--- |
| **Flutter Client** | `app/` | Cross-platform UI (6 screens), on-device OCR (ML Kit / Tesseract.js), SQLite or JSON catalog loader, normalization & fuzzy matcher, OCR noise extractor, regimen checker, speech formatter, TTS service, and shared contract tests. |
| **FastAPI Backend** | `backend/` | Serves `/health`, `/explain` (with optional Gemini simplification + deterministic validator + R4 fallback), and `/tts` (neural MP3 synthesis via `edge-tts`). Enforces optional `X-App-Key`, per-IP rate limiting, CORS, and privacy-safe logging. |
| **Data Pipeline** | `data/` | SQLite schema (`schema.sql`), strict dataset validator (`validate_data.py`), SQLite builder with `review_floor` filtering (`build_db.py`), real-data draft ingestion script (`ingest_real_data.py`), CSV templates (`templates/`), fictional fixtures (`fixtures/`), and built DBs. |
| **Shared Contract** | `shared/` & `SHARED_CONTRACT.md` | Binding engineering contract, matcher threshold config (`matcher_config.json`), and cross-language test vectors (`normalize.json`, `matcher.json`, `interactions.json`, `explain_examples.json`). |
| **Evaluation Suite** | `eval/` | Scripts for top-1/top-3 identification accuracy, interaction recall/false-alert checks, backend latency log aggregation (`p50`/`p95`/`max`), and faithfulness reviewer checklist CSV export. |
| **Documentation & Usability Kit** | `docs/` | Backend/data guide, safety design breakdown, and usability study materials (consent form, SUS questionnaire & scoring sheet, 4-task test script). |

### Application Screens (`app/lib/screens/`)

1. **`home_screen.dart`** — Landing screen with language selector, scan/upload cards, search bar, sample OCR & interaction demos, category quick-test chips, and navigation to My Medicines, Dataset Catalog, and Batch Eval.
2. **`confirm_medicine_screen.dart`** — Mandatory R6 confirmation screen showing match score, molecule/strength/form, top-3 candidate choices, or "Not in database" guidance.
3. **`medicine_detail_screen.dart`** — Full 4-section guidance, mode badge, `Source` metadata modal, interaction check against saved medicines, Save toggle, and humanized voice controls.
4. **`my_medicines_screen.dart`** — On-device medication list with multi-entry input, preset regimens, duplicate ingredient warnings, pairwise interaction cards, and spoken warning summary.
5. **`dataset_catalog_screen.dart`** — Searchable/filterable explorer for all medicines and interaction pairs.
6. **`batch_eval_screen.dart`** — Mobile-only debug utility that processes `/eval/images` and outputs `eval_results.csv`.

---

## 7. Technology Stack

| Layer | Technologies Used |
| :--- | :--- |
| **Frontend Framework** | Flutter (Material 3, Dart SDK `>=3.2.0 <4.0.0`) |
| **Mobile Capabilities** | `google_mlkit_text_recognition`, `image_picker`, `sqflite`, `path_provider`, `path`, `flutter_tts` |
| **Web Capabilities** | Self-hosted `Tesseract.js` (WASM + `eng.traineddata.gz`), browser `getUserMedia` camera bridge, Web Speech API fallback, `vercel.json` cache headers |
| **Shared Client Utilities** | `http`, `shared_preferences`, `unorm_dart` |
| **Backend API** | Python, FastAPI (`0.3.0`), Uvicorn, Pydantic v2 |
| **LLM Integration** | Google Gemini via `google-genai` SDK (default `gemini-2.5-flash`, `temperature=0.0`, structured JSON schema) |
| **Neural TTS** | `edge-tts` (`en-IN-NeerjaExpressiveNeural`, `hi-IN-SwaraNeural`, `kn-IN-SapnaNeural`) |
| **Database & Storage** | SQLite (`schema_version = 1`), CSV templates, JSON web catalog & fixtures, `SharedPreferences` |
| **Data Ingestion** | Python `requests` (in `data/ingest_real_data.py`), Indian-Medicine-Dataset CSV, openFDA Drug Label API / DailyMed URLs, Google Translate endpoint (`gtx`) |
| **Testing & QA** | `pytest`, `httpx` (FastAPI `TestClient`), `flutter_test`, `flutter_lints` |

---

## 8. Architecture Overview

```mermaid
flowchart TD
    User["User (Mobile or Web)"] --> Capture["Camera / Gallery / Brand Search"]
    Capture --> OCR["On-Device OCR<br/>Mobile: ML Kit | Web: Tesseract.js WASM"]
    OCR --> Extract["OCR Cleanup & Fuzzy Matcher<br/>normalize -> Jaro-Winkler + Levenshtein"]
    Extract --> Confirm["ConfirmMedicineScreen (R6)<br/>confirm | pick top-3 | not_found"]

    Confirm --> LocalDB["On-Device Data Store<br/>Mobile: SQLite | Web: JSON Catalog"]
    Confirm --> ExplainCall["POST /explain (8s timeout)<br/>Body: {medicine_id, lang} only"]

    ExplainCall --> Backend["FastAPI Backend"]
    Backend --> SQLiteBE["SQLite DB<br/>(medicine, brand, source, interaction)"]
    Backend --> Gemini["Optional Gemini Client<br/>temperature=0, JSON schema"]
    Gemini --> Validator["Deterministic Validator (R4)<br/>schema, source_id, digits, foreign drugs, banned phrases"]
    Validator -- "Valid" --> RespLLM["mode='llm'"]
    Validator -- "Invalid / Error" --> RespTpl["Fallback: mode='template'"]
    ExplainCall -. "Offline / Timeout / Error" .-> LocalDB

    Confirm --> MyList["MyMedicineList (SharedPreferences)"]
    MyList --> InterCheck["Deterministic On-Device Checker<br/>Duplicate Molecules + Pairwise Interactions"]

    RespLLM --> Detail["MedicineDetailScreen<br/>4 sections + Source IDs + Disclaimer (R7)"]
    RespTpl --> Detail
    LocalDB --> Detail
    InterCheck --> Detail

    Detail --> TTS["Voice Output<br/>Web: POST /tts (edge-tts) -> Web Speech fallback<br/>Mobile: flutter_tts"]
```

---

## 9. Core Algorithms & Data Model

### Text Normalization (Identical in Python & Dart)
1. Lowercase input.
2. Apply Unicode NFKD decomposition.
3. Strip combining diacritical marks (`[\u0300-\u036f]` in Dart / `unicodedata.combining` in Python).
4. Replace every character outside `[a-z0-9]` with a single space.
5. Collapse repeated whitespace and trim.

### Fuzzy Match Scoring & Decision Thresholds
For normalized strings `a` and `b`:

$$\text{score}(a, b) = 0.5 \cdot \text{jaro\_winkler}(a, b) + 0.5 \cdot \left(1 - \frac{\text{levenshtein}(a, b)}{\max(|a|, |b|)}\right)$$

- Per medicine, the highest score across its `brand_norm` entries is retained.
- Default thresholds (`shared/matcher_config.json`): `confirm_score = 0.90`, `confirm_margin = 0.05`, `not_found_below = 0.60`, `top_k = 3`.
- Decision rule:
  - `best >= 0.90` **and** `(best - second) >= 0.05` → `"confirm"`
  - `best < 0.60` → `"not_found"`
  - Otherwise → `"pick"` (top 3 candidates)

### SQLite Schema (`schema_version = 1`)

| Table | Columns | Purpose |
| :--- | :--- | :--- |
| `meta` | `key`, `value` | Stores `schema_version`, `data_version`, `built_at`, `review_floor`. |
| `source` | `id`, `title`, `publisher`, `url`, `accessed_on`, `section` | Provenance records referenced by `source_id`. |
| `medicine` | `id`, `molecule`, `strength`, `form`, `review_status`, `content_json` | Curated multilingual sections (`purpose`, `timing`, `precautions`, `warning_signs`). |
| `brand` | `brand_norm`, `brand_display`, `medicine_id` (FK) | Indexed (`idx_brand_norm`) brand-to-medicine mapping. |
| `interaction` | `id`, `molecule_a`, `molecule_b`, `severity`, `review_status`, `advice_json` | Order-independent pairs (`molecule_a < molecule_b`), severity `major` or `moderate`. |

### Current Repository Datasets

| Database / File | `data_version` | `review_floor` | Sources | Medicines | Brands | Interactions |
| :--- | :--- | :--- | ---: | ---: | ---: | ---: |
| `data/aushadhimitra.db` & `app/assets/aushadhimitra.db` | `draft-300-1.0.0` | `DRAFT` | 301 | 300 | 2,699 | 60 |
| `data/aushadhimitra.fixture.db` | `fixture-0.2.0` | `UNVERIFIED_SAMPLE` | 5 | 10 | 13 | 8 |
| `app/assets/aushadhimitra.fixture.db` | `fixture-0.1.0` | `UNVERIFIED_SAMPLE` | 3 | 4 | 6 | 2 |

> **Review Status Order:** `UNVERIFIED_SAMPLE` < `DRAFT` < `PEER_CHECKED` < `EXPERT_REVIEWED`. Release builds should be generated with `--review-floor PEER_CHECKED`.

### Deterministic Output Validator (`backend/validator.py`)
Automatically enforces:
1. Exact top-level keys (`purpose`, `timing`, `precautions`, `warning_signs`).
2. Matching item counts and non-empty text per section.
3. Valid, position-matched `source_id`s from the allowed source set.
4. Numeric/dose/unit preservation (normalizing Kannada digits `೦-೯` to ASCII `0-9`).
5. No foreign drug names injected from the database's known molecules/brands outside the current medicine's allowed names.
6. No EN or KN banned phrases defined in `backend/banned_phrases.json` (e.g., `stop taking`, `increase the dose`, `decrease the dose`, `double the dose`, `you have`, `i recommend`, `diagnos*`, `prescrib*`, and Kannada equivalents).

---

## 10. Languages & Data Status Nuance

- `SHARED_CONTRACT.md` originally defines `en` and `kn` as active languages with `hi` reserved to require only config + data.
- In the current codebase, **English (`en`), Hindi (`hi`), and Kannada (`kn`)** are all populated in `data/templates/*.csv`, `data/aushadhimitra.db`, `app/assets/catalog/*`, `app/lib/core/app_strings.dart`, `app/lib/core/speech_formatter.dart`, and `backend/app.py` (`AUSHADHIMITRA_SUPPORTED_LANGS` defaults to `en,hi,kn`, and `NEURAL_VOICES` maps all three).
- Hindi and Kannada UI labels in `app_strings.dart` are marked as needing native-speaker review, and the 300-medicine dataset in `data/templates/` is tagged `DRAFT` pending pharmacist and native-speaker verification.

---

## 11. Evaluation & Usability Kit

### Automated Evaluation Scripts (`eval/`)
- **`evaluate.py`** & **`identification_eval.py`**: Compute top-1 and top-3 accuracy (plus per-class top-1 errors) from `eval_results.csv` against `eval/labels.csv`.
- **`interaction_recall.py`**: Measures interaction recall and false alerts against `shared/test_vectors/interactions.json`.
- **`latency_report.py`**: Parses backend `/explain` logs and summarizes count, `p50_ms`, `p95_ms`, `max_ms`, modes, and languages.
- **`faithfulness_export.py`**: Runs `/explain` across every medicine in `en` and `kn` and writes `eval/faithfulness_checklist.csv` for human reviewer sign-off.

### Usability Study Kit (`docs/usability-kit/`)
- **`consent-form.md`**: Voluntary participation notice emphasizing fictional sample data and zero PII collection.
- **`task-script.md`**: 4-task evaluation protocol (`Testamol 500`, `Demovir 200`, language switching, My Medicine List, interaction warning, Source inspection).
- **`sus-questionnaire.md`**: Standard 10-item System Usability Scale (SUS) questionnaire with scoring formula (0–100; ≥ 68 is above average).

---

## 12. Automated vs. Manual Safety Boundaries & Current Limitations

| Area | Status in Current Repository |
| :--- | :--- |
| **Automatically Validated** | Schema structure, item counts, `source_id` integrity, EN/KN digit/dose preservation, foreign drug-name blocking, banned EN/KN directive/diagnostic phrases, alphabetical interaction pair ordering, cross-language normalization/matcher parity. |
| **Requires Human Review** | Clinical accuracy of `DRAFT` database entries, semantic nuance in machine-translated Hindi/Kannada phrasing that does not trigger rule-based checks, and native-speaker review of `hi`/`kn` UI labels. |
| **OCR Limitations** | Physical damaged/blurry blister strips require field evaluation; `eval/images/` currently contains only `.gitkeep`, and `eval/labels.csv` has 3 sample rows. `BatchEvalScreen` supports Android/iOS only. |
| **Backend Dependency Note** | `data/ingest_real_data.py` imports `requests`, which is not listed in `backend/requirements.txt`. |
| **Web Privacy Note** | On Flutter Web, `POST /tts` transmits generated spoken text to the backend to obtain neural MP3 audio; strip images and saved lists remain strictly client-side. |
| **Fixture Version Skew** | `data/aushadhimitra.fixture.db` (`fixture-0.2.0`: 10 meds, 8 interactions) is newer than `app/assets/aushadhimitra.fixture.db` (`fixture-0.1.0`: 4 meds, 2 interactions). |

---

## 13. Repository Ownership & Branching Guidelines

Per `SHARED_CONTRACT.md`:
- **Dev A:** `/data`, `/backend`, `/eval`, `/docs`
- **Dev B:** `/app`
- **Shared (both agree before editing):** `/shared`, `SHARED_CONTRACT.md`
- **Workflow:** Feature branches merged to `main` via PR (one phase per PR).
