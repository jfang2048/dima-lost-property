PRAGMA journal_mode = WAL;

CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    role TEXT NOT NULL CHECK (role IN ('passenger', 'staff', 'operator'))
);

CREATE TABLE IF NOT EXISTS sessions (
    token_hash TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    expires_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS lost_reports (
    id TEXT PRIMARY KEY,
    passenger_id TEXT NOT NULL REFERENCES users(id),
    category TEXT NOT NULL,
    description TEXT NOT NULL,
    private_distinguishing_details TEXT NOT NULL,
    journey_id TEXT NOT NULL,
    occurred_at TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'open'
        CHECK (status IN ('open', 'verifying', 'ready_for_return', 'closed')),
    collection_instructions TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS found_items (
    id TEXT PRIMARY KEY,
    staff_id TEXT NOT NULL REFERENCES users(id),
    category TEXT NOT NULL,
    description TEXT NOT NULL,
    journey_id TEXT NOT NULL,
    found_at TEXT NOT NULL,
    on_board_location TEXT,
    storage_location TEXT NOT NULL,
    photo_path TEXT NOT NULL UNIQUE,
    status TEXT NOT NULL DEFAULT 'stored' CHECK (status IN ('stored', 'reserved', 'returned'))
);

CREATE TABLE IF NOT EXISTS matches (
    id TEXT PRIMARY KEY,
    report_id TEXT NOT NULL REFERENCES lost_reports(id) ON DELETE CASCADE,
    found_item_id TEXT NOT NULL REFERENCES found_items(id) ON DELETE CASCADE,
    score INTEGER NOT NULL CHECK (score BETWEEN 0 AND 100),
    status TEXT NOT NULL DEFAULT 'suggested'
        CHECK (status IN ('suggested', 'reviewing', 'rejected', 'verified', 'returned')),
    operator_id TEXT REFERENCES users(id),
    verification_note TEXT,
    updated_at TEXT NOT NULL,
    UNIQUE (report_id, found_item_id)
);

CREATE UNIQUE INDEX IF NOT EXISTS one_active_match_per_report
ON matches (report_id) WHERE status IN ('reviewing', 'verified', 'returned');

CREATE UNIQUE INDEX IF NOT EXISTS one_reservation_per_item
ON matches (found_item_id) WHERE status IN ('verified', 'returned');

CREATE TABLE IF NOT EXISTS notifications (
    id TEXT PRIMARY KEY,
    match_id TEXT NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('contact', 'collection')),
    status TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending', 'sending', 'accepted', 'failed', 'uncertain', 'simulated')),
    attempts INTEGER NOT NULL DEFAULT 0,
    first_attempt_at TEXT,
    updated_at TEXT NOT NULL,
    provider_id TEXT,
    UNIQUE (match_id, kind)
);

CREATE INDEX IF NOT EXISTS reports_by_passenger ON lost_reports (passenger_id);
CREATE INDEX IF NOT EXISTS reports_by_category_and_journey ON lost_reports (category, journey_id);
CREATE INDEX IF NOT EXISTS items_by_category_and_journey ON found_items (category, journey_id);
CREATE INDEX IF NOT EXISTS matches_by_item ON matches (found_item_id);
