# AushadhiMitra Architecture

See [SHARED_CONTRACT.md](../SHARED_CONTRACT.md) for the binding contract.

## Quick Start

### 1. Build Fixture Database
```bash
python3 data/build_db.py
```
Outputs `data/aushadhimitra.fixture.db` with `review_floor=UNVERIFIED_SAMPLE`.
For release builds, pass `--review-floor PEER_CHECKED --out data/aushadhimitra.db`.

### 2. Run Backend
```bash
uvicorn backend.app:app --reload
```
- `GET /health`
- `POST /explain` with `{"medicine_id": "med_testamol_500", "lang": "en"}`

### 3. Run Contract Tests
```bash
pytest backend/tests/test_contract.py
```

### 4. Evaluate Batch OCR+Matcher Results
Place test images in `eval/images/`, run the app's debug **Batch eval** screen to produce `eval_results.csv`, and run:
```bash
python3 eval/evaluate.py --results path/to/eval_results.csv
```
