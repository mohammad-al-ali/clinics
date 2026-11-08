CREATE TABLE patient_attachments (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    filename VARCHAR(160) NOT NULL,
    media_type VARCHAR(32) CHARACTER SET ascii NOT NULL,
    size_bytes INT NOT NULL,
    content MEDIUMBLOB NOT NULL,
    created_at DATETIME(6) NOT NULL,
    KEY ix_attachment_patient_created (clinic_id, patient_id, created_at, id),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id),
    CHECK (size_bytes BETWEEN 1 AND 5242880 AND size_bytes = OCTET_LENGTH(content)),
    CHECK (media_type IN ('application/pdf', 'image/jpeg', 'image/png'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
