-- The clinic's own entries of the pick lists (D99): procedures, diseases, and allergies the built-in lists do not
-- have. An added entry is offered again next time. name_key is the folded name, so one word is stored once.
CREATE TABLE clinic_list_items (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    kind VARCHAR(20) CHARACTER SET ascii NOT NULL,
    name VARCHAR(80) NOT NULL,
    name_key VARCHAR(80) NOT NULL COLLATE utf8mb4_bin,
    created_at DATETIME(6) NOT NULL,
    PRIMARY KEY (clinic_id, kind, name_key),
    CONSTRAINT fk_list_item_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE,
    CONSTRAINT ck_list_item_kind CHECK (kind IN ('PROCEDURE', 'DISEASE', 'ALLERGY'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Diseases the doctor added by name; the built-in ones stay codes in conditions.
ALTER TABLE patient_medical_histories ADD COLUMN other_conditions TEXT NULL AFTER conditions;
ALTER TABLE patient_medical_history_revisions ADD COLUMN other_conditions TEXT NULL AFTER conditions;
