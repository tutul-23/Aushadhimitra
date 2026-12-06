# AushadhiMitra Backend & Data Guide

See [SHARED_CONTRACT.md](../SHARED_CONTRACT.md) (and `/shared/CONTRACT.md`) for the binding contract.

## Setup
```bash
python3 -m pip install -r backend/requirements.txt
cp .env.example .env
# Edit .env with your GEMINI_API_KEY and GEMINI_MODEL (e.g. gemini-2.5-flash)
```

## Validate & Build SQLite Database
```bash
python3 data/validate_data.py --data-dir data/fixtures
python3 data/build_db.py --data-dir data/fixtures --out data/aushadhimitra.fixture.db
```
For release builds (filtering `review_status >= PEER_CHECKED`):
```bash
python3 data/validate_data.py --data-dir data/templates
python3 data/build_db.py --data-dir data/templates --out data/aushadhimitra.db --review-floor PEER_CHECKED
```

## Run Backend
```bash
uvicorn backend.app:app --host 0.0.0.0 --port 8000
```
Endpoints:
- `GET /health` -> `{"status": "ok", "data_version": "..."}`
- `POST /explain` -> `{"medicine_id": "...", "lang": "en|kn"}` (optional `X-App-Key` header if `APP_API_KEY` is set)

## Run Tests & Evaluations
```bash
python3 -m pytest -v backend/tests/ eval/test_eval.py
python3 eval/interaction_recall.py
python3 eval/faithfulness_export.py
```

## Deploy Notes
- Never commit `.env` or API keys.
- Set `APP_API_KEY` in production to require `X-App-Key`.
- Keep `AUSHADHIMITRA_DB_PATH` pointing to a release DB built with `--review-floor PEER_CHECKED`.
- Backend logs contain only `medicine_id`, `lang`, `latency_ms`, and `mode` (no PII or request bodies, per R5).
