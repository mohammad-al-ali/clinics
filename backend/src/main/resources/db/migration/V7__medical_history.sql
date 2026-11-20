-- Optional medical history (D25): one current row per patient, plus every saved version.
-- Conditions are a JSON array of codes; the application validates them against MedicalCondition.
CREATE TABLE patient_medical_histories (
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    conditions JSON NOT NULL,
    medications VARCHAR(500) NULL,
    details VARCHAR(2000) NULL,
    reviewed_at DATETIME(6) NOT NULL,
    version BIGINT NOT NULL,
    CONSTRAINT ck_medical_conditions_array CHECK (JSON_TYPE(conditions) = 'ARRAY'),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Append-only: an alert that is later unticked is never lost.
CREATE TABLE patient_medical_history_revisions (
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    version BIGINT NOT NULL,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    conditions JSON NOT NULL,
    medications VARCHAR(500) NULL,
    details VARCHAR(2000) NULL,
    saved_at DATETIME(6) NOT NULL,
    saved_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    PRIMARY KEY (patient_id, version),
    CONSTRAINT ck_medical_revision_array CHECK (JSON_TYPE(conditions) = 'ARRAY'),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id),
    FOREIGN KEY (saved_by) REFERENCES doctors(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
