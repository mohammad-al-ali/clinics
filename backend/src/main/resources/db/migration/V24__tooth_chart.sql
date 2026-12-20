-- The tooth chart (D83, C1): the state of each tooth of a patient, and every change kept.
-- A tooth with no row was never examined; it is not the same as a sound tooth (D80 applies here too).
-- The tooth is an FDI code, permanent (11 to 48) or primary (51 to 85). The state and the surfaces are validated
-- by the application against com.clinics.dental.ToothState and ToothSurface. Rows go with their patient.
CREATE TABLE tooth_states (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    tooth CHAR(2) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    state VARCHAR(24) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    surfaces VARCHAR(60) CHARACTER SET ascii COLLATE ascii_bin NULL,
    note VARCHAR(300) NULL,
    updated_at DATETIME(6) NOT NULL,
    updated_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    version BIGINT NOT NULL,
    PRIMARY KEY (clinic_id, patient_id, tooth),
    CONSTRAINT ck_tooth_code CHECK (tooth REGEXP '^([1-4][1-8]|[5-8][1-5])$'),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id) ON DELETE CASCADE,
    FOREIGN KEY (updated_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Append-only: a state that is later changed is never lost.
CREATE TABLE tooth_state_history (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    tooth CHAR(2) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    version BIGINT NOT NULL,
    state VARCHAR(24) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    surfaces VARCHAR(60) CHARACTER SET ascii COLLATE ascii_bin NULL,
    note VARCHAR(300) NULL,
    saved_at DATETIME(6) NOT NULL,
    saved_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    PRIMARY KEY (clinic_id, patient_id, tooth, version),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id) ON DELETE CASCADE,
    FOREIGN KEY (saved_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
