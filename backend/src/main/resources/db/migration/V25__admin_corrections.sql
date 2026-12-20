-- What the owner needs to correct his own mistakes (D81, the administrator's app).

-- A payment recorded by mistake is voided, never deleted: the row stays as the record of what happened, and
-- revenue counts only rows that are not voided.
ALTER TABLE subscription_payment
    ADD COLUMN voided_at DATETIME(6) NULL,
    ADD COLUMN voided_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    ADD COLUMN void_reason VARCHAR(200) NULL;

-- The last four characters of a code, so the owner can tell his unused codes apart. The code itself is still
-- stored only as a hash; eight of its twelve characters remain unknown to anyone reading the database.
ALTER TABLE activation_code
    ADD COLUMN code_hint CHAR(4) CHARACTER SET ascii NULL;
