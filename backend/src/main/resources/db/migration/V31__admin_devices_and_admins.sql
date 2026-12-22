-- Several administrators and trusted phones (D92, docs/ADMIN_ACCESS.md, increment 1). No patient data is held here.

-- 1. A new administrator is given a temporary password by the server and must replace it before anything else. The
-- status column of V20 already holds ACTIVE or DISABLED; disabling is a status change, never a deletion.
ALTER TABLE admin_user
    ADD COLUMN must_change_password TINYINT(1) NOT NULL DEFAULT 0;

-- 2. A token that may do only one thing: replace the temporary password. 'PASSWORD_CHANGE' is longer than the column was.
ALTER TABLE admin_session DROP CHECK ck_admin_session_kind;
ALTER TABLE admin_session MODIFY kind VARCHAR(16) CHARACTER SET ascii NOT NULL;
ALTER TABLE admin_session
    ADD CONSTRAINT ck_admin_session_kind CHECK (kind IN ('PENDING_MFA', 'ENROLLING', 'FULL', 'PASSWORD_CHANGE'));

-- 3. A trusted phone of an administrator. Only the PUBLIC key is kept (an ECDSA P-256 key, X.509 SubjectPublicKeyInfo,
-- base64); the private key never leaves the phone. A phone is revoked, not deleted, so the audit can still name it.
CREATE TABLE admin_device (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    admin_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    label VARCHAR(60) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL,
    public_key VARCHAR(160) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    created_at DATETIME(6) NOT NULL,
    last_used_at DATETIME(6) NULL,
    revoked_at DATETIME(6) NULL,
    KEY ix_admin_device_admin (admin_id),
    CONSTRAINT fk_admin_device FOREIGN KEY (admin_id) REFERENCES admin_user(id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- 4. A one-use challenge for a phone to sign, valid for 60 seconds. Only the SHA-256 of the challenge is kept. device_id
-- has no foreign key on purpose: a challenge is issued with the same answer whether or not the phone exists, so that
-- nobody can use this route to find out which phones exist. address_hash (SHA-256 of the client address) only bounds how
-- many live challenges one address may hold.
CREATE TABLE admin_device_challenge (
    challenge_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    device_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    address_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    expires_at DATETIME(6) NOT NULL,
    KEY ix_admin_challenge_expiry (expires_at),
    KEY ix_admin_challenge_address (address_hash, expires_at)
) ENGINE=InnoDB;
