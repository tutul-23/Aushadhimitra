-- AushadhiMitra SQLite Schema (schema_version = 1)
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT); -- schema_version, data_version, built_at, review_floor
CREATE TABLE source(
    id TEXT PRIMARY KEY,
    title TEXT,
    publisher TEXT,
    url TEXT,
    accessed_on TEXT,
    section TEXT
);
CREATE TABLE medicine(
    id TEXT PRIMARY KEY,
    molecule TEXT NOT NULL,
    strength TEXT,
    form TEXT,
    review_status TEXT NOT NULL,
    content_json TEXT NOT NULL
);
CREATE TABLE brand(
    brand_norm TEXT NOT NULL,
    brand_display TEXT NOT NULL,
    medicine_id TEXT NOT NULL REFERENCES medicine(id)
);
CREATE INDEX idx_brand_norm ON brand(brand_norm);
CREATE TABLE interaction(
    id TEXT PRIMARY KEY,
    molecule_a TEXT NOT NULL,
    molecule_b TEXT NOT NULL,
    severity TEXT CHECK(severity IN ('major','moderate')),
    review_status TEXT NOT NULL,
    advice_json TEXT NOT NULL
);
