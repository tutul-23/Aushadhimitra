# AushadhiMitra Data Entry Templates

Use these CSV templates to author curated clinical content for AushadhiMitra.

## Files
1. `sources.csv`: `id,title,publisher,url,accessed_on,section`
2. `medicines.csv`: `id,molecule,strength,form,review_status,reviewed_by,reviewed_at,purpose_en,purpose_kn,purpose_source_id,timing_en,timing_kn,timing_source_id,precautions_en,precautions_kn,precautions_source_id,warning_signs_en,warning_signs_kn,warning_signs_source_id`
   - Use `|` to separate multiple statements in a section if needed (e.g. `Statement 1|Statement 2`).
3. `brands.csv`: `brand_display,medicine_id`
4. `interactions.csv`: `id,molecule_a,molecule_b,severity,review_status,reviewed_by,reviewed_at,advice_en,advice_kn,source_ids`
   - `molecule_a` MUST be alphabetically `< molecule_b` (lowercase).
   - `severity` must be `major` or `moderate`.
   - `source_ids` is `|`-separated if multiple sources apply.

## Review Status Order
`UNVERIFIED_SAMPLE` < `DRAFT` < `PEER_CHECKED` < `EXPERT_REVIEWED`

## Validation & Build
```bash
python3 data/validate_data.py --data-dir data/templates
python3 data/build_db.py --data-dir data/templates --out data/aushadhimitra.db --review-floor PEER_CHECKED
```
