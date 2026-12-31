-- The clinic manages every pick list (D110), not only adds to it. hidden marks a name it removed from the choices: one
-- it had added, or a built-in one, which has no row until then. Nothing already recorded refers to these rows, so
-- hiding a name changes no record, and adding it again brings it back.
-- New kinds: MEDICINE (the clinic's favourite medicines), DOSE, FREQUENCY and DURATION (the tap-to-write wordings of a
-- prescription line), and VISIT_REASON (why an appointment is booked). A medicine's name may be longer than the others.
ALTER TABLE clinic_list_items DROP CHECK ck_list_item_kind;
ALTER TABLE clinic_list_items
    MODIFY COLUMN name VARCHAR(120) NOT NULL,
    MODIFY COLUMN name_key VARCHAR(120) NOT NULL COLLATE utf8mb4_bin,
    ADD COLUMN hidden BOOLEAN NOT NULL DEFAULT FALSE,
    ADD CONSTRAINT ck_list_item_kind CHECK (kind IN ('PROCEDURE', 'DISEASE', 'ALLERGY', 'AREA', 'OCCUPATION',
        'MEDICINE', 'DOSE', 'FREQUENCY', 'DURATION', 'VISIT_REASON'));
