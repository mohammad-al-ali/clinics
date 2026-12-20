-- Market-readiness stage B1 (D86): the remote update policy. The owner decides, per build number, which builds of an app
-- are offered, optional or mandatory, and the server itself refuses builds that are too old or revoked. No patient data
-- is held here; this replaces the repository file mobile/update-policy.json.

-- One row per build of an app. A release is never edited once registered except for these decisions; a fix is a new build.
-- status: STAGED (registered, offered to nobody), PUBLISHED (offered to rollout_percent of installs), PAUSED (no longer
-- offered, stays installed and keeps working), REVOKED (a bad build: it is told to move on, if there is anywhere to go).
-- There is no way back to STAGED, and no way out of REVOKED.
CREATE TABLE app_release (
    app VARCHAR(10) CHARACTER SET ascii NOT NULL,
    build INT NOT NULL,
    version_name VARCHAR(40) CHARACTER SET ascii NOT NULL,
    apk_url VARCHAR(500) CHARACTER SET ascii NOT NULL,
    sha256 CHAR(64) CHARACTER SET ascii NOT NULL,
    size_bytes BIGINT NOT NULL,
    notes_ar VARCHAR(1000) NULL,
    status VARCHAR(10) CHARACTER SET ascii NOT NULL DEFAULT 'STAGED',
    requirement VARCHAR(10) CHARACTER SET ascii NOT NULL DEFAULT 'OPTIONAL',
    -- A MANDATORY release becomes mandatory at this time; NULL means as soon as it is published.
    mandatory_from DATETIME(6) NULL,
    rollout_percent TINYINT UNSIGNED NOT NULL DEFAULT 100,
    revoke_reason VARCHAR(200) NULL,
    created_at DATETIME(6) NOT NULL,
    published_at DATETIME(6) NULL,
    updated_at DATETIME(6) NOT NULL,
    version INT NOT NULL DEFAULT 0,
    PRIMARY KEY (app, build),
    CONSTRAINT ck_app_release_app CHECK (app IN ('DOCTOR', 'ADMIN')),
    CONSTRAINT ck_app_release_build CHECK (build >= 1),
    CONSTRAINT ck_app_release_status CHECK (status IN ('STAGED', 'PUBLISHED', 'PAUSED', 'REVOKED')),
    CONSTRAINT ck_app_release_requirement CHECK (requirement IN ('OPTIONAL', 'MANDATORY')),
    CONSTRAINT ck_app_release_rollout CHECK (rollout_percent BETWEEN 0 AND 100)
) ENGINE=InnoDB;

-- One row per app: the lowest build that may still work, and a maintenance window.
CREATE TABLE app_policy (
    app VARCHAR(10) CHARACTER SET ascii NOT NULL PRIMARY KEY,
    min_build INT NOT NULL DEFAULT 0,
    maintenance_message VARCHAR(300) NULL,
    maintenance_until DATETIME(6) NULL,
    version INT NOT NULL DEFAULT 0,
    updated_at DATETIME(6) NOT NULL,
    CONSTRAINT ck_app_policy_app CHECK (app IN ('DOCTOR', 'ADMIN')),
    CONSTRAINT ck_app_policy_min CHECK (min_build >= 0)
) ENGINE=InnoDB;
INSERT INTO app_policy (app, min_build, version, updated_at) VALUES ('DOCTOR', 0, 0, UTC_TIMESTAMP(6)), ('ADMIN', 0, 0, UTC_TIMESTAMP(6));

-- The build a clinic's doctor app last reported in X-Clinics-Build on a signed-in request, and when it was written
-- (at most once an hour unless the build changed). It counts adoption and tells the owner how many clinics a decision
-- would reach. An offline phone shows its last value.
ALTER TABLE clinics
    ADD COLUMN last_build INT NULL,
    ADD COLUMN last_build_at DATETIME(6) NULL;
