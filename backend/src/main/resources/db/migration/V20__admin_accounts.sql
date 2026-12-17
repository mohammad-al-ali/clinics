-- docs/PLATFORM_READINESS.md, stage P3a (D44, D79). The owner's administrator account and what protects it.
-- An administrator is not a clinic account: it has its own table, its own sign-in, and its own tokens, so a clinic
-- session can never be taken for one. No patient data is held here.
CREATE TABLE admin_user (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    username VARCHAR(40) CHARACTER SET ascii COLLATE ascii_bin NOT NULL UNIQUE,
    password_hash VARCHAR(100) NOT NULL,
    -- The authenticator secret and a secret still being enrolled, sealed with the server key (AES-GCM). Never plain.
    totp_secret VARBINARY(128) NULL,
    totp_pending VARBINARY(128) NULL,
    totp_confirmed_at DATETIME(6) NULL,
    -- The last 30 second step accepted, so one code cannot be used twice.
    totp_last_step BIGINT NULL,
    status VARCHAR(8) CHARACTER SET ascii NOT NULL DEFAULT 'ACTIVE',
    created_at DATETIME(6) NOT NULL,
    CONSTRAINT ck_admin_status CHECK (status IN ('ACTIVE', 'DISABLED'))
) ENGINE=InnoDB;

-- One-time recovery codes, shown once at enrolment. Only the SHA-256 of a code is kept; the codes are random enough that a fast hash is safe.
CREATE TABLE admin_recovery_code (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    admin_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    code_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    used_at DATETIME(6) NULL,
    KEY ix_admin_recovery_admin (admin_id),
    CONSTRAINT fk_admin_recovery FOREIGN KEY (admin_id) REFERENCES admin_user(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- A bearer token is the SHA-256 of a random value; the value itself is never stored. kind says what the token may do:
-- PENDING_MFA (after the password, may only send the code), ENROLLING (may only enrol the authenticator), FULL.
CREATE TABLE admin_session (
    token_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    admin_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    kind VARCHAR(11) CHARACTER SET ascii NOT NULL,
    attempts INT NOT NULL DEFAULT 0,
    created_at DATETIME(6) NOT NULL,
    last_seen_at DATETIME(6) NOT NULL,
    expires_at DATETIME(6) NOT NULL,
    -- When the second factor was last proven; sensitive actions need it to be recent.
    mfa_at DATETIME(6) NULL,
    KEY ix_admin_session_admin (admin_id),
    KEY ix_admin_session_expiry (expires_at),
    CONSTRAINT fk_admin_session FOREIGN KEY (admin_id) REFERENCES admin_user(id) ON DELETE CASCADE,
    CONSTRAINT ck_admin_session_kind CHECK (kind IN ('PENDING_MFA', 'ENROLLING', 'FULL'))
) ENGINE=InnoDB;

-- Administrative actions, append-only. Each row carries the hash of the one before it, so a removed or edited row breaks the chain.
-- admin_id has no foreign key on purpose: history outlives the account. Details are metadata, never a secret or patient data.
CREATE TABLE admin_audit (
    seq BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    admin_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    action VARCHAR(32) CHARACTER SET ascii NOT NULL,
    target_type VARCHAR(16) CHARACTER SET ascii NULL,
    target_id VARCHAR(40) CHARACTER SET ascii NULL,
    details VARCHAR(500) NULL,
    occurred_at DATETIME(6) NOT NULL,
    prev_hash CHAR(64) CHARACTER SET ascii NOT NULL,
    hash CHAR(64) CHARACTER SET ascii NOT NULL
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- The hash of the newest row. Updating this single row serialises appends, so the chain never forks.
CREATE TABLE admin_audit_head (
    id TINYINT NOT NULL PRIMARY KEY,
    hash CHAR(64) CHARACTER SET ascii NOT NULL
) ENGINE=InnoDB;
INSERT INTO admin_audit_head (id, hash) VALUES (1, REPEAT('0', 64));
