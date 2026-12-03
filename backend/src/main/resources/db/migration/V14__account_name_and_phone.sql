-- D60 (docs/STAFF_ACCESS.md). A person signs in by phone or email and has a display name. A
-- secretary is created with a name, a Syrian mobile number, and a PIN, and no email, so the email
-- column becomes optional; a unique index allows several NULLs in MySQL. Existing accounts keep
-- their email and get no phone and no name. The phone is stored normalised, +9639XXXXXXXX, by the
-- application (PhoneNumbers); the column is wide enough for the E.164 maximum.
ALTER TABLE accounts
    MODIFY COLUMN email VARCHAR(254) CHARACTER SET ascii COLLATE ascii_bin NULL,
    ADD COLUMN display_name VARCHAR(80) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL AFTER email,
    ADD COLUMN phone VARCHAR(16) CHARACTER SET ascii COLLATE ascii_bin NULL AFTER display_name,
    ADD CONSTRAINT uq_account_phone UNIQUE (phone),
    -- An account must be reachable by one of the two names it signs in with.
    ADD CONSTRAINT ck_account_identity CHECK (email IS NOT NULL OR phone IS NOT NULL);
