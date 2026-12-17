-- docs/PLATFORM_READINESS.md, stage P2. The server decides whether a clinic may use the product: a trial, an
-- active licence, a suspension, an expiry, or a revocation. The stored status says what the owner chose; the
-- dates make a TRIAL or ACTIVE clinic expire without anyone touching the row, so what applies "now" is
-- computed by LicenseService, never read as a column. enforcement is an optional override of what an unusable
-- licence does (READ_ONLY keeps reads; BLOCK refuses everything but signing out and reading the account).
-- Nothing here holds patient data, and a licence change never deletes any.
CREATE TABLE clinic_license (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    status VARCHAR(10) CHARACTER SET ascii NOT NULL,
    plan VARCHAR(40) CHARACTER SET ascii NULL,
    trial_ends_at DATETIME(6) NULL,
    valid_until DATETIME(6) NULL,
    enforcement VARCHAR(9) CHARACTER SET ascii NULL,
    version BIGINT NOT NULL DEFAULT 0,
    updated_at DATETIME(6) NOT NULL,
    CONSTRAINT fk_license_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE,
    CONSTRAINT ck_license_status CHECK (status IN ('TRIAL', 'ACTIVE', 'SUSPENDED', 'EXPIRED', 'REVOKED')),
    CONSTRAINT ck_license_enforcement CHECK (enforcement IS NULL OR enforcement IN ('READ_ONLY', 'BLOCK'))
) ENGINE=InnoDB;

-- Every change to a licence, newest last. Append-only: the application only inserts. changed_by names who
-- made the change ("system" until the admin app exists, then the administrator).
CREATE TABLE license_event (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    from_status VARCHAR(10) CHARACTER SET ascii NULL,
    to_status VARCHAR(10) CHARACTER SET ascii NOT NULL,
    trial_ends_at DATETIME(6) NULL,
    valid_until DATETIME(6) NULL,
    enforcement VARCHAR(9) CHARACTER SET ascii NULL,
    reason VARCHAR(200) NULL,
    changed_by VARCHAR(40) CHARACTER SET ascii NOT NULL,
    occurred_at DATETIME(6) NOT NULL,
    KEY ix_license_event_clinic (clinic_id, occurred_at),
    CONSTRAINT fk_license_event_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Clinics that exist today keep working exactly as before: ACTIVE with no end date, until the owner sets one.
INSERT INTO clinic_license (clinic_id, status, version, updated_at)
SELECT id, 'ACTIVE', 0, UTC_TIMESTAMP(6) FROM clinics;
