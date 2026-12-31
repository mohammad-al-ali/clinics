-- What the clinic prints at the top and the bottom of what it hands to a patient (D112). Everything here is meant to be
-- read by patients. A field that is not filled is not printed. Documents already issued are not changed by it.
CREATE TABLE clinic_letterheads (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    doctor_name VARCHAR(120) NULL,
    credentials VARCHAR(160) NULL,
    license_number VARCHAR(40) NULL,
    phone VARCHAR(60) NULL,
    address VARCHAR(160) NULL,
    working_hours VARCHAR(120) NULL,
    footer VARCHAR(200) NULL,
    version BIGINT NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    CONSTRAINT fk_letterhead_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- One picture for each clinic, replaced in place. logo_id is new for every picture, so a device knows when the one it
-- keeps is old. The app shrinks a picture before sending it; the limit is 1 MiB, as for an account's photo.
CREATE TABLE clinic_logos (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    logo_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    media_type VARCHAR(32) CHARACTER SET ascii NOT NULL,
    size_bytes INT NOT NULL,
    content MEDIUMBLOB NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    CONSTRAINT fk_logo_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE,
    CONSTRAINT ck_logo_size CHECK (size_bytes BETWEEN 1 AND 1048576 AND size_bytes = OCTET_LENGTH(content)),
    CONSTRAINT ck_logo_type CHECK (media_type IN ('image/jpeg', 'image/png', 'image/webp'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
