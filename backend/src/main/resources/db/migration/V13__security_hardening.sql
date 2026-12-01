-- Increment 1.4 (docs/STAFF_ACCESS.md). Durable counters of failed sign-ins, so a restart or a second
-- server does not reset a lock. A row is a key and its failures inside one window; the key is a SHA-256
-- hex digest, of the lower-cased email for kind EMAIL and of the client address for kind IP, so no
-- email or address is stored. There is no clinic id: an attacker's attempts name no clinic. Rows hold
-- no patient data and are purged once their window and any lock have passed.
CREATE TABLE login_throttle (
    kind VARCHAR(5) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    key_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    failures INT NOT NULL,
    window_started_at DATETIME(6) NOT NULL,
    locked_until DATETIME(6) NULL,
    PRIMARY KEY (kind, key_hash),
    KEY ix_login_throttle_window (window_started_at),
    CONSTRAINT ck_login_throttle_kind CHECK (kind IN ('EMAIL', 'IP'))
) ENGINE=InnoDB;

-- GET /api/audit lists a clinic's newest events first, across targets.
ALTER TABLE audit_events ADD KEY ix_audit_clinic_time (clinic_id, occurred_at, id);
