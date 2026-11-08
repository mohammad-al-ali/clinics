CREATE TABLE dental_visits (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    occurred_at DATETIME(6) NOT NULL,
    created_at DATETIME(6) NOT NULL,
    notes TEXT,
    KEY ix_visit_patient_time (clinic_id, patient_id, occurred_at, id),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

CREATE TABLE dental_visit_procedures (
    visit_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    line_number TINYINT UNSIGNED NOT NULL,
    description VARCHAR(240) NOT NULL,
    tooth_code CHAR(2) CHARACTER SET ascii COLLATE ascii_bin,
    PRIMARY KEY (visit_id, line_number),
    FOREIGN KEY (visit_id) REFERENCES dental_visits(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
