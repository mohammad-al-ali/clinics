-- What a clinic sets about one disease or allergy of its lists (D117): how strongly the app warns about one it added
-- itself, and for an allergy the medicines that warn when they are written. name is the clinic's own name, or the code
-- of a built-in condition. A row holds only what the doctor chose; nothing is filled in for a clinic.
CREATE TABLE clinic_list_settings (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    kind VARCHAR(20) NOT NULL,
    name_key VARCHAR(80) NOT NULL COLLATE utf8mb4_bin,
    name VARCHAR(80) NOT NULL,
    level VARCHAR(10) NULL,
    medicines TEXT NOT NULL,
    PRIMARY KEY (clinic_id, kind, name_key),
    FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE,
    CONSTRAINT ck_list_setting_kind CHECK (kind IN ('DISEASE', 'ALLERGY')),
    CONSTRAINT ck_list_setting_level CHECK (level IN ('HIGH', 'CAUTION', 'RECORD'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
