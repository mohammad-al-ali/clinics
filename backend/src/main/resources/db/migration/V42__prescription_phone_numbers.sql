-- A phone numbers the prescriptions it writes by itself, so one written without a connection has its number at once:
-- the phone's short code in the clinic, then the phone's own count. The clinic's number stays as it was.
CREATE TABLE clinic_phones (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    device_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    code INT NOT NULL,
    PRIMARY KEY (clinic_id, device_id),
    UNIQUE KEY uq_clinic_phone_code (clinic_id, code),
    FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

ALTER TABLE prescriptions
    ADD COLUMN phone_code INT NULL,
    ADD COLUMN phone_number INT NULL,
    ADD UNIQUE KEY uq_prescription_phone (clinic_id, phone_code, phone_number);
