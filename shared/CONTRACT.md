# AushadhiMitra — SHARED CONTRACT (binding for both developers and both agents)
Changing this file requires both developers to agree. Neither agent may edit it alone.

## Rules (R1–R7)
R1. Medical knowledge comes ONLY from the curated database. The LLM only simplifies/translates retrieved text. It never creates, adds or infers medical facts.
R2. No agent writes real clinical content (purposes, timings, precautions, warnings, interactions) from its own knowledge, and never invents sources, URLs, DOIs or reviewers. Demos use FICTIONAL fixtures only ("Testamol 500", "Demovir"). The team fills real data later.
R3. Every shown statement carries source_id(s); a "Source" button reveals them.
R4. If LLM output fails validation, show verified template text instead. Never show unvalidated LLM output.
R5. Photos never leave the device. Backend receives only {medicine_id, lang}. No accounts, no PII, no analytics. My Medicine List is on-device only.
R6. User must always confirm the matched medicine. No auto-accept.
R7. Disclaimer on every result screen: "Informational aid only. Not a substitute for a doctor or pharmacist." Spoken on first launch.

## Languages
"en", "kn". "hi" is reserved: adding it must need config + data only.

## Normalisation (both Python and Dart must be identical)
lowercase -> Unicode NFKD -> drop combining marks -> replace every char not in [a-z0-9] with a space -> collapse spaces -> trim.

## Match score (config in /shared/matcher_config.json)
score(a,b) = 0.5 * jaro_winkler(a,b) + 0.5 * (1 - levenshtein(a,b) / max(len(a),len(b))), on normalised strings. Per medicine, take the max over its brand_norm values.
Defaults: {"confirm_score":0.90, "confirm_margin":0.05, "not_found_below":0.60, "top_k":3}
Action: best>=confirm_score AND best-second>=confirm_margin -> "confirm"; best<not_found_below -> "not_found"; else "pick" (top-3).
Tolerance in tests: 1e-3.

## SQLite schema (schema_version = 1), file: aushadhimitra.db, built by /data/build_db.py, bundled in app assets
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT);            -- schema_version, data_version, built_at, review_floor
CREATE TABLE source(id TEXT PRIMARY KEY, title TEXT, publisher TEXT, url TEXT, accessed_on TEXT, section TEXT);
CREATE TABLE medicine(id TEXT PRIMARY KEY, molecule TEXT NOT NULL, strength TEXT, form TEXT, review_status TEXT NOT NULL, content_json TEXT NOT NULL);
CREATE TABLE brand(brand_norm TEXT NOT NULL, brand_display TEXT NOT NULL, medicine_id TEXT NOT NULL REFERENCES medicine(id));
CREATE INDEX idx_brand_norm ON brand(brand_norm);
CREATE TABLE interaction(id TEXT PRIMARY KEY, molecule_a TEXT NOT NULL, molecule_b TEXT NOT NULL, severity TEXT CHECK(severity IN ('major','moderate')), review_status TEXT NOT NULL, advice_json TEXT NOT NULL);
-- molecule_a < molecule_b (lowercase, alphabetical) so pair lookup is order-independent.
review_status order: UNVERIFIED_SAMPLE < DRAFT < PEER_CHECKED < EXPERT_REVIEWED.
meta.review_floor: release builds use only rows >= floor (default PEER_CHECKED); debug builds show a red "UNVERIFIED DATA" banner.

content_json = {"en": {"purpose":[{"text":"","source_id":""}], "timing":[...], "precautions":[...], "warning_signs":[...]}, "kn": {same}}
advice_json  = {"en": {"text":"","source_ids":[""]}, "kn": {"text":"","source_ids":[""]}}

## Backend API (FastAPI)
GET /health -> {"status":"ok","data_version":"..."}
POST /explain  request {"medicine_id":"str","lang":"en|kn"}
  200 {"medicine_id","lang","mode":"llm|template","sections":{"purpose":[{"text","source_id"}],"timing":[...],"precautions":[...],"warning_signs":[...]},"source_ids":[...],"disclaimer":"..."}
  404 unknown medicine_id, 422 bad lang, 503 upstream failure.
App timeout 8 s. On timeout/error/offline the app builds the same sections from content_json on-device (mode="template").
Backend logs only medicine_id, lang, latency, mode. Never request bodies beyond that.
Interactions are deterministic and on-device. No LLM.

## Shared files (owner: Dev A, committed FIRST so Dev B is unblocked)
/shared/matcher_config.json
/shared/test_vectors/normalize.json      [{input, expected}]
/shared/test_vectors/matcher.json        {cases:[{query, expected_top1_medicine_id, expected_in_top3, expected_action}]}
/shared/test_vectors/interactions.json   [{medicine_ids:[...], expected_interaction_ids:[...]}]
/shared/test_vectors/explain_examples.json   sample 200 responses (llm + template mode) for app mocks
/data/fixtures/*  and a built /data/aushadhimitra.fixture.db (fictional drugs, all rows UNVERIFIED_SAMPLE)

## Batch-eval handoff (identification accuracy)
Dev B's app has a debug "Batch eval" screen that runs images from /eval/images through OCR+matcher and writes eval_results.csv:
image,top1,top2,top3,score1,score2,score3,action
Dev A's /eval script computes top-1/top-3 accuracy against /eval/labels.csv (image,medicine_id).

## Ownership (monorepo, never edit the other's folders)
Dev A: /data /backend /eval /docs   Dev B: /app   Shared (both agree): /shared
Branches: a/<topic>, b/<topic>. Merge to main by PR, one phase per PR.
