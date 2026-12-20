-- Prescriptions (C4): the medicines a doctor writes for a patient, optionally for one visit. A prescription is never
-- edited and never deleted: it is issued, and it can be cancelled with a reason (a correction is a cancellation and a
-- new prescription). Each clinic numbers its prescriptions 1, 2, 3 ... without gaps: the number is taken from a counter
-- row that is locked in the same transaction that inserts the prescription, so a rolled-back issue gives its number back.
-- The id is chosen by the device (D78) and request_hash tells an exact repeat of the request from another request that
-- reuses the id (V17). Rows go with their patient.
CREATE TABLE prescription_counters (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    last_number BIGINT NOT NULL,
    FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

CREATE TABLE prescriptions (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    visit_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    number BIGINT NOT NULL,
    status VARCHAR(12) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    note VARCHAR(1000) NULL,
    issued_at DATETIME(6) NOT NULL,
    issued_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    -- How many allergy warnings the doctor was shown when issuing; the warnings themselves are not stored.
    warning_count INT NOT NULL,
    cancelled_at DATETIME(6) NULL,
    cancelled_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    cancel_reason VARCHAR(500) NULL,
    request_hash CHAR(64) CHARACTER SET ascii NULL,
    UNIQUE KEY uq_prescription_number (clinic_id, number),
    UNIQUE KEY uq_prescription_clinic_id (clinic_id, id),
    KEY ix_prescription_patient (clinic_id, patient_id, number),
    CONSTRAINT ck_prescription_status CHECK (status IN ('ISSUED', 'CANCELLED')),
    CONSTRAINT ck_prescription_cancelled CHECK ((status = 'ISSUED' AND cancelled_at IS NULL AND cancelled_by IS NULL
        AND cancel_reason IS NULL) OR (status = 'CANCELLED' AND cancelled_at IS NOT NULL AND cancelled_by IS NOT NULL
        AND cancel_reason IS NOT NULL)),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id) ON DELETE CASCADE,
    FOREIGN KEY (visit_id) REFERENCES dental_visits(id) ON DELETE SET NULL,
    FOREIGN KEY (issued_by) REFERENCES accounts(id),
    FOREIGN KEY (cancelled_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- The medicine lines, in the order the doctor wrote them. The medicine is free text: there is no bundled drug list.
-- The index serves the clinic's own suggestions (the names it prescribed before).
CREATE TABLE prescription_lines (
    prescription_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    line_number INT NOT NULL,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    medicine VARCHAR(120) NOT NULL,
    dose VARCHAR(60) NULL,
    frequency VARCHAR(60) NULL,
    duration VARCHAR(60) NULL,
    note VARCHAR(200) NULL,
    PRIMARY KEY (prescription_id, line_number),
    KEY ix_prescription_line_medicine (clinic_id, medicine),
    FOREIGN KEY (clinic_id, prescription_id) REFERENCES prescriptions(clinic_id, id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
