-- D81: a doctor registers the clinic himself and starts a trial whose length the owner sets; the owner activates a
-- clinic on a plan, directly or with a code the doctor enters. Nothing here holds patient data.

-- When a clinic came to exist, and the SHA-256 of the address it was registered from (NULL when the administrator
-- created it), so that one address cannot register without limit. Clinics from before have neither.
ALTER TABLE clinics
    ADD COLUMN created_at DATETIME(6) NULL,
    ADD COLUMN registered_address CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NULL,
    ADD KEY ix_clinic_registered (registered_address, created_at);

-- What the owner controls centrally. One row.
CREATE TABLE platform_settings (
    id TINYINT NOT NULL PRIMARY KEY,
    trial_days INT NOT NULL,
    support_whatsapp VARCHAR(20) CHARACTER SET ascii NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    CONSTRAINT ck_settings_one_row CHECK (id = 1),
    CONSTRAINT ck_settings_trial_days CHECK (trial_days BETWEEN 0 AND 365)
) ENGINE=InnoDB;
INSERT INTO platform_settings (id, trial_days, support_whatsapp, updated_at) VALUES (1, 14, '+963935200536', UTC_TIMESTAMP(6));

-- A plan is a length and a price. A plan that was used is never deleted, only switched off.
CREATE TABLE subscription_plan (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    name VARCHAR(80) NOT NULL,
    duration_days INT NOT NULL,
    price DECIMAL(14,2) NOT NULL,
    currency CHAR(3) CHARACTER SET ascii NOT NULL,
    active BOOLEAN NOT NULL,
    created_at DATETIME(6) NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    CONSTRAINT ck_plan_duration CHECK (duration_days BETWEEN 1 AND 3660),
    CONSTRAINT ck_plan_price CHECK (price >= 0),
    CONSTRAINT ck_plan_currency CHECK (currency IN ('SYP', 'USD'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- A code the owner hands to one clinic's doctor. Only its SHA-256 is stored. It works once, for that clinic, until
-- it expires or is cancelled.
CREATE TABLE activation_code (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    code_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    plan_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    amount DECIMAL(14,2) NOT NULL,
    currency CHAR(3) CHARACTER SET ascii NOT NULL,
    note VARCHAR(200) NULL,
    created_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    created_at DATETIME(6) NOT NULL,
    expires_at DATETIME(6) NOT NULL,
    used_at DATETIME(6) NULL,
    cancelled_at DATETIME(6) NULL,
    CONSTRAINT uq_activation_code UNIQUE (code_hash),
    KEY ix_activation_code_clinic (clinic_id),
    CONSTRAINT fk_activation_code_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE,
    CONSTRAINT fk_activation_code_plan FOREIGN KEY (plan_id) REFERENCES subscription_plan(id),
    CONSTRAINT ck_activation_code_amount CHECK (amount >= 0),
    CONSTRAINT ck_activation_code_currency CHECK (currency IN ('SYP', 'USD'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- One row per activation: the plan, the period it bought, and the amount the owner recorded. Revenue is the sum
-- of these; the payment itself happens outside the product. Append-only: the application only inserts.
CREATE TABLE subscription_payment (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    plan_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    amount DECIMAL(14,2) NOT NULL,
    currency CHAR(3) CHARACTER SET ascii NOT NULL,
    period_start DATETIME(6) NOT NULL,
    period_end DATETIME(6) NOT NULL,
    source VARCHAR(6) CHARACTER SET ascii NOT NULL,
    admin_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    note VARCHAR(200) NULL,
    created_at DATETIME(6) NOT NULL,
    KEY ix_subscription_payment_clinic (clinic_id, created_at),
    KEY ix_subscription_payment_created (created_at),
    CONSTRAINT fk_subscription_payment_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE,
    CONSTRAINT fk_subscription_payment_plan FOREIGN KEY (plan_id) REFERENCES subscription_plan(id),
    CONSTRAINT ck_subscription_payment_amount CHECK (amount >= 0),
    CONSTRAINT ck_subscription_payment_currency CHECK (currency IN ('SYP', 'USD')),
    CONSTRAINT ck_subscription_payment_source CHECK (source IN ('DIRECT', 'CODE'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
