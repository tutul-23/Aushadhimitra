#!/usr/bin/env python3
"""Ingest 300 real Indian medicines and 60 drug-drug interactions from
Indian-Medicine-Dataset + openFDA Drug Label API into data/templates/*.csv.

Every record is tagged review_status=DRAFT and cites the retrieved DailyMed/openFDA
monograph URL (plus Indian-Medicine-Dataset for brand mappings) for pharmacist &
native Kannada speaker review before production release.
"""

from __future__ import annotations

import argparse
import csv
import datetime as dt
import io
import json
import re
import time
import unicodedata
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any

import requests

HERE = Path(__file__).resolve().parent
INDIAN_CSV_URL = (
    "https://raw.githubusercontent.com/junioralive/Indian-Medicine-Dataset/"
    "main/DATA/indian_medicine_data.csv"
)
OPENFDA_URL = "https://api.fda.gov/drug/label.json"
TRANSLATE_URL = "https://translate.googleapis.com/translate_a/single"

# Map Indian INN/BAN names to USAN names used by openFDA.
INN_TO_USAN = {
    "paracetamol": "acetaminophen",
    "amoxycillin": "amoxicillin",
    "frusemide": "furosemide",
    "salbutamol": "albuterol",
    "lignocaine": "lidocaine",
    "glibenclamide": "glyburide",
    "adrenaline": "epinephrine",
    "noradrenaline": "norepinephrine",
    "cholecalciferol": "cholecalciferol",
    "dicyclomine": "dicyclomine",
    "cyclosporin": "cyclosporine",
    "ciclosporin": "cyclosporine",
    "phenobarbitone": "phenobarbital",
    "pethidine": "meperidine",
    "chlorpheniramine": "chlorpheniramine",
    "thyroxine": "levothyroxine",
    "levothyroxine": "levothyroxine",
    "rifampicin": "rifampin",
    "trimethoprim": "trimethoprim",
    "azathioprine": "azathioprine",
    "methylcobalamin": "cyanocobalamin",
    "mecobalamin": "cyanocobalamin",
    "diclofenac": "diclofenac",
    "aceclofenac": "diclofenac",
    "rabeprazole": "rabeprazole",
    "pantoprazole": "pantoprazole",
    "atorvastatin": "atorvastatin",
    "rosuvastatin": "rosuvastatin",
    "telmisartan": "telmisartan",
    "amlodipine": "amlodipine",
    "metformin": "metformin",
    "glimepiride": "glimepiride",
    "aspirin": "aspirin",
    "clopidogrel": "clopidogrel",
    "warfarin": "warfarin",
    "ibuprofen": "ibuprofen",
    "omeprazole": "omeprazole",
    "azithromycin": "azithromycin",
    "ciprofloxacin": "ciprofloxacin",
    "ofloxacin": "ofloxacin",
    "levofloxacin": "levofloxacin",
    "fluconazole": "fluconazole",
    "itraconazole": "itraconazole",
    "ondansetron": "ondansetron",
    "cetirizine": "cetirizine",
    "levocetirizine": "levocetirizine",
    "fexofenadine": "fexofenadine",
    "montelukast": "montelukast",
    "metronidazole": "metronidazole",
    "ranitidine": "ranitidine",
    "losartan": "losartan",
    "ramipril": "ramipril",
    "enalapril": "enalapril",
    "atenolol": "atenolol",
    "metoprolol": "metoprolol",
    "propranolol": "propranolol",
    "digoxin": "digoxin",
    "lithium": "lithium",
    "carbamazepine": "carbamazepine",
    "phenytoin": "phenytoin",
    "valproate": "valproic acid",
    "sodium valproate": "valproic acid",
    "sertraline": "sertraline",
    "fluoxetine": "fluoxetine",
    "escitalopram": "escitalopram",
    "alprazolam": "alprazolam",
    "clonazepam": "clonazepam",
    "lorazepam": "lorazepam",
    "prednisolone": "prednisolone",
    "dexamethasone": "dexamethasone",
    "hydrocortisone": "hydrocortisone",
    "sildenafil": "sildenafil",
    "tamsulosin": "tamsulosin",
    "allopurinol": "allopurinol",
    "gabapentin": "gabapentin",
    "pregabalin": "pregabalin",
    "tramadol": "tramadol",
    "simvastatin": "simvastatin",
    "pravastatin": "pravastatin",
    "lisinopril": "lisinopril",
    "hydrochlorothiazide": "hydrochlorothiazide",
    "spironolactone": "spironolactone",
    "amiodarone": "amiodarone",
    "verapamil": "verapamil",
    "diltiazem": "diltiazem",
    "clarithromycin": "clarithromycin",
    "erythromycin": "erythromycin",
    "doxycycline": "doxycycline",
    "ketoconazole": "ketoconazole",
    "linezolid": "linezolid",
    "methotrexate": "methotrexate",
    "colchicine": "colchicine",
    "celecoxib": "celecoxib",
    "naproxen": "naproxen",
    "meloxicam": "meloxicam",
    "pioglitazone": "pioglitazone",
    "sitagliptin": "sitagliptin",
    "insulin": "insulin",
    "acyclovir": "acyclovir",
    "oseltamivir": "oseltamivir",
    "albendazole": "albendazole",
    "ivermectin": "ivermectin",
    "hydroxychloroquine": "hydroxychloroquine",
    "theophylline": "theophylline",
    "budesonide": "budesonide",
    "fluticasone": "fluticasone",
}

PRIORITY_MOLECULES = [
    "paracetamol",
    "amoxycillin",
    "azithromycin",
    "metformin",
    "atorvastatin",
    "amlodipine",
    "telmisartan",
    "pantoprazole",
    "omeprazole",
    "aspirin",
    "clopidogrel",
    "warfarin",
    "ibuprofen",
    "diclofenac",
    "naproxen",
    "ciprofloxacin",
    "levofloxacin",
    "doxycycline",
    "metronidazole",
    "fluconazole",
    "itraconazole",
    "clarithromycin",
    "losartan",
    "ramipril",
    "enalapril",
    "lisinopril",
    "atenolol",
    "metoprolol",
    "propranolol",
    "furosemide",
    "frusemide",
    "spironolactone",
    "hydrochlorothiazide",
    "digoxin",
    "amiodarone",
    "verapamil",
    "diltiazem",
    "glimepiride",
    "pioglitazone",
    "sitagliptin",
    "rosuvastatin",
    "simvastatin",
    "levothyroxine",
    "sertraline",
    "fluoxetine",
    "escitalopram",
    "tramadol",
    "alprazolam",
    "clonazepam",
    "lorazepam",
    "carbamazepine",
    "phenytoin",
    "lithium",
    "gabapentin",
    "pregabalin",
    "cetirizine",
    "levocetirizine",
    "fexofenadine",
    "montelukast",
    "ondansetron",
    "salbutamol",
    "budesonide",
    "prednisolone",
    "dexamethasone",
    "allopurinol",
    "colchicine",
    "methotrexate",
    "sildenafil",
    "tamsulosin",
    "theophylline",
    "linezolid",
    "celecoxib",
    "meloxicam",
    "hydroxychloroquine",
    "acyclovir",
    "rabeprazole",
    "esomeprazole",
    "lansoprazole",
    "famotidine",
    "ketoconazole",
    "rifampicin",
]

PRIORITY_BRAND_PREFIXES = (
    "dolo",
    "crocin",
    "calpol",
    "p 500",
    "p 650",
    "azithral",
    "almox",
    "mox",
    "novamox",
    "pan ",
    "pantocid",
    "pantop",
    "omez",
    "omee",
    "glycomet",
    "glucophage",
    "atorva",
    "tonact",
    "telma",
    "amlokind",
    "stamlo",
    "ecosprin",
    "plavix",
    "clopivas",
    "brufen",
    "voveran",
    "cifran",
    "ciplox",
    "metrogyl",
    "allegra",
    "cetzine",
    "okacet",
    "montair",
    "lasix",
    "thyronorm",
    "eltroxin",
    "zyloric",
    "warf",
    "lanoxin",
    "avil",
    "rantac",
    "zinetac",
)

MAJOR_KEYWORDS = (
    "contraindicated",
    "do not use",
    "avoid",
    "fatal",
    "life-threatening",
    "severe",
    "hemorrhage",
    "bleeding",
    "toxicity",
    "serotonin syndrome",
    "qt prolongation",
    "lactic acidosis",
    "hyperkalemia",
    "rhabdomyolysis",
    "myopathy",
    "respiratory depression",
    "hypotension",
    "arrhythmia",
)


def normalize_text(text: str) -> str:
    s = text.lower()
    s = unicodedata.normalize("NFKD", s)
    s = "".join(ch for ch in s if not unicodedata.combining(ch))
    s = re.sub(r"[^a-z0-9]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s


def slugify(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")


def clean_fda_snippet(raw_list: Any, max_len: int = 260) -> str:
    if not raw_list:
        return ""
    text = " ".join(str(x) for x in raw_list if x)
    text = text.replace("|", "; ")
    text = re.sub(r"\s+", " ", text).strip()
    # Strip leading FDA section headers.
    headers = [
        r"^(?:\d+(?:\.\d+)?\s*)?(?:INDICATIONS AND USAGE|INDICATIONS|PURPOSE|USES)\s*[:\-]?\s*",
        r"^(?:\d+(?:\.\d+)?\s*)?(?:DOSAGE AND ADMINISTRATION|DIRECTIONS|DOSAGE)\s*[:\-]?\s*",
        r"^(?:\d+(?:\.\d+)?\s*)?(?:WARNINGS AND PRECAUTIONS|WARNINGS|PRECAUTIONS|DO NOT USE|ASK A DOCTOR(?: OR PHARMACIST)?(?: BEFORE USE)?|WHEN USING THIS PRODUCT)\s*[:\-]?\s*",
        r"^(?:\d+(?:\.\d+)?\s*)?(?:ADVERSE REACTIONS|STOP USE AND ASK A DOCTOR(?: IF)?|SIDE EFFECTS)\s*[:\-]?\s*",
    ]
    for _ in range(3):
        prev = text
        for pat in headers:
            text = re.sub(pat, "", text, flags=re.IGNORECASE).strip()
        if text == prev:
            break
    if not text:
        return ""
    # Take 1-2 clean sentences up to max_len.
    sentences = re.split(r"(?<=[.!?])\s+", text)
    out = ""
    for sent in sentences:
        sent = sent.strip()
        if len(sent) < 12:
            continue
        candidate = f"{out} {sent}".strip() if out else sent
        if len(candidate) <= max_len:
            out = candidate
            if len(out) >= 110:
                break
        elif not out:
            out = sent[: max_len - 3].rsplit(" ", 1)[0].rstrip(" ,;:") + "..."
            break
        else:
            break
    if not out:
        out = text[: max_len - 3].rsplit(" ", 1)[0].rstrip(" ,;:") + "..."
    return out.replace("|", ";")


def extract_form(pack_label: str, brand_name: str) -> str:
    combined = f"{pack_label} {brand_name}".lower()
    for form in (
        "tablet",
        "capsule",
        "syrup",
        "suspension",
        "injection",
        "solution",
        "cream",
        "ointment",
        "gel",
        "drop",
        "inhaler",
        "powder",
        "spray",
    ):
        if form in combined:
            return form
    return "tablet"


def load_indian_candidates(csv_path: Path) -> dict[str, list[dict[str, str]]]:
    if not csv_path.exists():
        print(f"Downloading {INDIAN_CSV_URL}...")
        r = requests.get(INDIAN_CSV_URL, timeout=60)
        r.raise_for_status()
        csv_path.write_bytes(r.content)

    raw_text = csv_path.read_text(encoding="utf-8", errors="ignore")
    reader = csv.DictReader(io.StringIO(raw_text))
    by_mol: dict[str, list[dict[str, str]]] = defaultdict(list)

    for row in reader:
        if (row.get("Is_discontinued") or "").strip().upper() == "TRUE":
            continue
        c1 = (row.get("short_composition1") or "").strip()
        c2 = (row.get("short_composition2") or "").strip()
        if not c1 or c2:
            continue
        m = re.match(r"^([A-Za-z][A-Za-z0-9\s\-]{2,45}?)\s*\(([^)]+)\)", c1)
        if not m:
            continue
        mol = re.sub(r"\s+", " ", m.group(1)).strip().lower()
        # Skip salt-only variants that split oddly or overly long names.
        if any(bad in mol for bad in ("+", "/", "extract", "elemental")):
            continue
        strength = re.sub(r"\s+", " ", m.group(2)).strip()
        name = re.sub(r"\s+", " ", (row.get("name") or "")).strip()
        pack = re.sub(r"\s+", " ", (row.get("pack_size_label") or "")).strip()
        if not name or len(normalize_text(name)) < 3:
            continue
        by_mol[mol].append(
            {
                "brand_display": name,
                "strength": strength,
                "form": extract_form(pack, name),
            }
        )
    return by_mol


def fetch_openfda_label(mol: str, session: requests.Session) -> dict[str, Any] | None:
    usan = INN_TO_USAN.get(mol, mol)
    queries = [f'openfda.generic_name:"{usan}"']
    if usan != mol:
        queries.append(f'openfda.generic_name:"{mol}"')
    # Try first word if salt/ester (e.g. cefpodoxime proxetil -> cefpodoxime).
    first_word = usan.split()[0]
    if first_word != usan and len(first_word) >= 5:
        queries.append(f'openfda.generic_name:"{first_word}"')

    for q in queries:
        for attempt in range(2):
            try:
                resp = session.get(
                    OPENFDA_URL,
                    params={
                        "search": f"{q} AND _exists_:indications_and_usage",
                        "limit": 3,
                    },
                    timeout=12,
                )
                if resp.status_code == 200:
                    results = resp.json().get("results") or []
                    for item in results:
                        purpose = clean_fda_snippet(
                            item.get("indications_and_usage") or item.get("purpose")
                        )
                        timing = clean_fda_snippet(
                            item.get("dosage_and_administration")
                        )
                        precautions = clean_fda_snippet(
                            item.get("warnings_and_cautions")
                            or item.get("warnings")
                            or item.get("precautions")
                            or item.get("do_not_use")
                            or item.get("ask_doctor")
                        )
                        warning_signs = clean_fda_snippet(
                            item.get("adverse_reactions")
                            or item.get("stop_use")
                            or item.get("warnings")
                        )
                        if purpose and timing and precautions and warning_signs:
                            set_id = item.get("set_id") or item.get("id") or ""
                            interactions_raw = " ".join(
                                str(x) for x in (item.get("drug_interactions") or [])
                            )
                            return {
                                "mol": mol,
                                "usan": usan,
                                "set_id": set_id,
                                "purpose_en": purpose,
                                "timing_en": timing,
                                "precautions_en": precautions,
                                "warning_signs_en": warning_signs,
                                "drug_interactions_text": interactions_raw,
                            }
                elif resp.status_code == 429:
                    time.sleep(1.5 * (attempt + 1))
                    continue
                break
            except Exception:
                time.sleep(0.5)
    return None


def translate_lang_batch(
    texts: list[str],
    target_lang: str,
    cache: dict[str, str],
    session: requests.Session,
) -> None:
    missing = [t for t in dict.fromkeys(texts) if t and t not in cache]
    if not missing:
        return

    def _translate_one(t: str) -> tuple[str, str]:
        for _ in range(3):
            try:
                r = session.get(
                    TRANSLATE_URL,
                    params={
                        "client": "gtx",
                        "sl": "en",
                        "tl": target_lang,
                        "dt": "t",
                        "q": t,
                    },
                    timeout=12,
                )
                if r.status_code == 200:
                    data = r.json()
                    translated = "".join(
                        seg[0] for seg in data[0] if seg and seg[0]
                    ).strip()
                    if translated:
                        return t, translated.replace("|", ";")
                time.sleep(0.4)
            except Exception:
                time.sleep(0.5)
        return t, t

    with ThreadPoolExecutor(max_workers=8) as pool:
        for orig, translated in pool.map(_translate_one, missing):
            cache[orig] = translated


def extract_interaction_sentence(text: str, target_terms: list[str]) -> str:
    clean = re.sub(r"\s+", " ", text.replace("|", ";")).strip()
    if not clean:
        return ""
    sentences = re.split(r"(?<=[.!?])\s+", clean)
    for sent in sentences:
        low = sent.lower()
        for term in target_terms:
            if re.search(rf"\b{re.escape(term)}\b", low):
                s = sent.strip()
                if len(s) > 250:
                    s = s[:247].rsplit(" ", 1)[0].rstrip(" ,;:") + "..."
                if len(s) >= 20:
                    return s
    return ""


def main() -> int:
    parser = argparse.ArgumentParser(description="Ingest 300 real medicines & 60 interactions.")
    parser.add_argument("--target-meds", type=int, default=300)
    parser.add_argument("--target-interactions", type=int, default=60)
    parser.add_argument("--out-dir", type=Path, default=HERE / "templates")
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=HERE / ".ingest_cache",
    )
    args = parser.parse_args()

    args.cache_dir.mkdir(parents=True, exist_ok=True)
    by_mol = load_indian_candidates(args.cache_dir / "indian_medicine_data.csv")
    print(f"Loaded {len(by_mol)} single-molecule candidates from Indian-Medicine-Dataset.")

    # Order molecules: priority list first, then by brand count descending.
    ordered_mols: list[str] = []
    seen_mol: set[str] = set()
    for m in PRIORITY_MOLECULES:
        if m in by_mol and m not in seen_mol:
            ordered_mols.append(m)
            seen_mol.add(m)
    for m, _ in sorted(by_mol.items(), key=lambda kv: -len(kv[1])):
        if m not in seen_mol:
            ordered_mols.append(m)
            seen_mol.add(m)

    fda_cache_path = args.cache_dir / "openfda_cache.json"
    fda_cache: dict[str, Any] = (
        json.loads(fda_cache_path.read_text(encoding="utf-8"))
        if fda_cache_path.exists()
        else {}
    )

    session = requests.Session()
    selected: list[dict[str, Any]] = []
    # Query in small batches until we reach target_meds.
    idx = 0
    candidate_pool = ordered_mols[:900]
    to_fetch: list[str] = []
    for m in candidate_pool:
        if m in fda_cache:
            if fda_cache[m] is not None:
                selected.append(fda_cache[m])
                if len(selected) >= args.target_meds:
                    break
        else:
            to_fetch.append(m)

    if len(selected) < args.target_meds:
        print(f"Have {len(selected)} cached openFDA records; fetching more...")
        batch_size = 24
        while len(selected) < args.target_meds and idx < len(to_fetch):
            batch = to_fetch[idx : idx + batch_size]
            idx += batch_size
            with ThreadPoolExecutor(max_workers=4) as pool:
                futs = {pool.submit(fetch_openfda_label, m, session): m for m in batch}
                for fut in as_completed(futs):
                    mol = futs[fut]
                    res = fut.result()
                    fda_cache[mol] = res
                    if res is not None and len(selected) < args.target_meds:
                        selected.append(res)
            fda_cache_path.write_text(
                json.dumps(fda_cache, ensure_ascii=False), encoding="utf-8"
            )
            print(f"  progress: {len(selected)}/{args.target_meds} medicines matched")

    # Re-sort selected cleanly (priority first, then alphabetical) and cap at target_meds.
    prio_rank = {m: i for i, m in enumerate(PRIORITY_MOLECULES)}
    selected.sort(key=lambda r: (prio_rank.get(r["mol"], 9999), r["mol"]))
    selected = selected[: args.target_meds]
    if len(selected) < args.target_meds:
        raise RuntimeError(f"Only found {len(selected)} medicines; need {args.target_meds}")

    # Build interaction pairs from retrieved openFDA drug_interactions text.
    mol_set = {r["mol"] for r in selected}
    fda_by_mol = {r["mol"]: r for r in selected}
    alias_to_mol: dict[str, str] = {}
    for r in selected:
        alias_to_mol[r["mol"]] = r["mol"]
        alias_to_mol[r["usan"]] = r["mol"]

    interactions_found: list[dict[str, Any]] = []
    seen_pairs: set[tuple[str, str]] = set()
    for r in selected:
        raw_inter = r.get("drug_interactions_text") or ""
        if not raw_inter:
            continue
        src_mol = r["mol"]
        for other_r in selected:
            other_mol = other_r["mol"]
            if other_mol == src_mol:
                continue
            a, b = sorted((src_mol, other_mol))
            if not (a < b) or (a, b) in seen_pairs:
                continue
            terms = [other_mol]
            if other_r["usan"] != other_mol:
                terms.append(other_r["usan"])
            sent = extract_interaction_sentence(raw_inter, terms)
            if not sent:
                continue
            low_sent = sent.lower()
            sev = (
                "major"
                if any(k in low_sent for k in MAJOR_KEYWORDS)
                else "moderate"
            )
            seen_pairs.add((a, b))
            interactions_found.append(
                {
                    "id": f"int_{slugify(a)}_{slugify(b)}",
                    "molecule_a": a,
                    "molecule_b": b,
                    "severity": sev,
                    "advice_en": f"{sent} Consult a doctor or pharmacist before combining {a} and {b}.",
                    "source_set_id": r["set_id"],
                    "source_mol": src_mol,
                }
            )
            if len(interactions_found) >= args.target_interactions * 2:
                break
        if len(interactions_found) >= args.target_interactions * 2:
            break

    # Prioritize major interactions first, keep exact target_interactions.
    interactions_found.sort(key=lambda x: (0 if x["severity"] == "major" else 1, x["id"]))
    interactions_found = interactions_found[: args.target_interactions]
    print(f"Extracted {len(interactions_found)} interactions from openFDA labels.")

    # Translate all English strings to Kannada and Hindi.
    kn_cache_path = args.cache_dir / "kn_cache.json"
    kn_cache: dict[str, str] = (
        json.loads(kn_cache_path.read_text(encoding="utf-8"))
        if kn_cache_path.exists()
        else {}
    )
    hi_cache_path = args.cache_dir / "hi_cache.json"
    hi_cache: dict[str, str] = (
        json.loads(hi_cache_path.read_text(encoding="utf-8"))
        if hi_cache_path.exists()
        else {}
    )
    all_en = []
    for r in selected:
        all_en.extend(
            [
                r["purpose_en"],
                r["timing_en"],
                r["precautions_en"],
                r["warning_signs_en"],
            ]
        )
    for inter in interactions_found:
        all_en.append(inter["advice_en"])

    print(f"Translating {len(set(all_en))} unique strings to Kannada and Hindi...")
    translate_lang_batch(all_en, "kn", kn_cache, session)
    kn_cache_path.write_text(json.dumps(kn_cache, ensure_ascii=False), encoding="utf-8")
    translate_lang_batch(all_en, "hi", hi_cache, session)
    hi_cache_path.write_text(json.dumps(hi_cache, ensure_ascii=False), encoding="utf-8")

    # Assemble CSV rows.
    today = dt.date.today().isoformat()
    sources_rows: list[dict[str, str]] = [
        {
            "id": "SRC_IN_MED_DATASET",
            "title": "Indian Medicine Dataset (Brand-to-Composition Index)",
            "publisher": "Indian-Medicine-Dataset (GitHub Community Open Data)",
            "url": INDIAN_CSV_URL,
            "accessed_on": today,
            "section": "indian_medicine_data.csv",
        }
    ]
    source_id_by_mol: dict[str, str] = {}
    for idx_m, r in enumerate(selected, start=1):
        sid = f"SRC_FDA_{idx_m:03d}"
        source_id_by_mol[r["mol"]] = sid
        set_id = r["set_id"]
        url = (
            f"https://dailymed.nlm.nih.gov/dailymed/drugInfo.cfm?setid={set_id}"
            if set_id
            else f"https://api.fda.gov/drug/label.json?search=openfda.generic_name:{r['usan']}"
        )
        sources_rows.append(
            {
                "id": sid,
                "title": f"FDA/DailyMed Drug Label — {r['mol'].title()}",
                "publisher": "U.S. FDA / NLM DailyMed (via openFDA)",
                "url": url,
                "accessed_on": today,
                "section": "Indications, Dosage, Warnings, Interactions",
            }
        )

    med_rows: list[dict[str, str]] = []
    brand_rows: list[dict[str, str]] = []
    used_brand_norms: set[str] = set()

    for r in selected:
        mol = r["mol"]
        candidates = by_mol[mol]
        # Prefer recognizable priority brands first, then shorter clean names.
        candidates_sorted = sorted(
            candidates,
            key=lambda c: (
                0
                if any(c["brand_display"].lower().startswith(p) for p in PRIORITY_BRAND_PREFIXES)
                else 1,
                len(c["brand_display"]),
                c["brand_display"],
            ),
        )
        primary = candidates_sorted[0]
        med_id = f"med_{slugify(mol)}"
        sid = source_id_by_mol[mol]
        med_rows.append(
            {
                "id": med_id,
                "molecule": mol,
                "strength": primary["strength"],
                "form": primary["form"],
                "review_status": "DRAFT",
                "reviewed_by": "pending_pharmacist_review",
                "reviewed_at": "",
                "purpose_en": r["purpose_en"],
                "purpose_hi": hi_cache.get(r["purpose_en"], r["purpose_en"]),
                "purpose_kn": kn_cache.get(r["purpose_en"], r["purpose_en"]),
                "purpose_source_id": sid,
                "timing_en": r["timing_en"],
                "timing_hi": hi_cache.get(r["timing_en"], r["timing_en"]),
                "timing_kn": kn_cache.get(r["timing_en"], r["timing_en"]),
                "timing_source_id": sid,
                "precautions_en": r["precautions_en"],
                "precautions_hi": hi_cache.get(r["precautions_en"], r["precautions_en"]),
                "precautions_kn": kn_cache.get(r["precautions_en"], r["precautions_en"]),
                "precautions_source_id": sid,
                "warning_signs_en": r["warning_signs_en"],
                "warning_signs_hi": hi_cache.get(r["warning_signs_en"], r["warning_signs_en"]),
                "warning_signs_kn": kn_cache.get(r["warning_signs_en"], r["warning_signs_en"]),
                "warning_signs_source_id": sid,
            }
        )

        # Add up to 8 distinct brand names per medicine + generic molecule name.
        added_for_med = 0
        for c in candidates_sorted:
            disp = c["brand_display"]
            bn = normalize_text(disp)
            if not bn or bn in used_brand_norms:
                continue
            used_brand_norms.add(bn)
            brand_rows.append({"brand_display": disp, "medicine_id": med_id})
            added_for_med += 1
            if added_for_med >= 8:
                break
        # Ensure molecule name itself is also searchable if unused.
        mol_norm = normalize_text(mol)
        if mol_norm and mol_norm not in used_brand_norms:
            used_brand_norms.add(mol_norm)
            brand_rows.append({"brand_display": mol.title(), "medicine_id": med_id})

    inter_rows: list[dict[str, str]] = []
    for inter in interactions_found:
        sid = source_id_by_mol[inter["source_mol"]]
        inter_rows.append(
            {
                "id": inter["id"],
                "molecule_a": inter["molecule_a"],
                "molecule_b": inter["molecule_b"],
                "severity": inter["severity"],
                "review_status": "DRAFT",
                "reviewed_by": "pending_pharmacist_review",
                "reviewed_at": "",
                "advice_en": inter["advice_en"],
                "advice_hi": hi_cache.get(inter["advice_en"], inter["advice_en"]),
                "advice_kn": kn_cache.get(inter["advice_en"], inter["advice_en"]),
                "source_ids": sid,
            }
        )

    args.out_dir.mkdir(parents=True, exist_ok=True)
    _write_csv(
        args.out_dir / "sources.csv",
        ["id", "title", "publisher", "url", "accessed_on", "section"],
        sources_rows,
    )
    _write_csv(
        args.out_dir / "medicines.csv",
        [
            "id",
            "molecule",
            "strength",
            "form",
            "review_status",
            "reviewed_by",
            "reviewed_at",
            "purpose_en",
            "purpose_hi",
            "purpose_kn",
            "purpose_source_id",
            "timing_en",
            "timing_hi",
            "timing_kn",
            "timing_source_id",
            "precautions_en",
            "precautions_hi",
            "precautions_kn",
            "precautions_source_id",
            "warning_signs_en",
            "warning_signs_hi",
            "warning_signs_kn",
            "warning_signs_source_id",
        ],
        med_rows,
    )
    _write_csv(
        args.out_dir / "brands.csv",
        ["brand_display", "medicine_id"],
        brand_rows,
    )
    _write_csv(
        args.out_dir / "interactions.csv",
        [
            "id",
            "molecule_a",
            "molecule_b",
            "severity",
            "review_status",
            "reviewed_by",
            "reviewed_at",
            "advice_en",
            "advice_hi",
            "advice_kn",
            "source_ids",
        ],
        inter_rows,
    )
    print(
        f"Wrote {len(sources_rows)} sources, {len(med_rows)} medicines, "
        f"{len(brand_rows)} brands, {len(inter_rows)} interactions to {args.out_dir}"
    )
    return 0


def _write_csv(path: Path, fieldnames: list[str], rows: list[dict[str, str]]) -> None:
    with path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)


if __name__ == "__main__":
    raise SystemExit(main())
