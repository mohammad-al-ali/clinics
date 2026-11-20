-- Appointment reason, note, and NO_SHOW (D27). Arrival times keep no duration or overlap rule (D14).
ALTER TABLE appointments
    ADD COLUMN reason VARCHAR(16) CHARACTER SET ascii NULL,
    ADD COLUMN note VARCHAR(200) NULL,
    ADD COLUMN status_note VARCHAR(120) NULL;

-- V1 declared the status check without a name; MySQL named it appointments_chk_1.
ALTER TABLE appointments DROP CHECK appointments_chk_1;

ALTER TABLE appointments
    ADD CONSTRAINT ck_appointment_status CHECK (status IN ('BOOKED', 'ARRIVED', 'CANCELLED', 'NO_SHOW')),
    ADD CONSTRAINT ck_appointment_reason CHECK (reason IS NULL OR reason IN ('CHECKUP', 'CLEANING', 'FILLING',
        'EXTRACTION', 'ROOT_CANAL', 'PROSTHODONTICS', 'ORTHODONTICS', 'EMERGENCY', 'FOLLOW_UP', 'OTHER'));

CREATE INDEX ix_appointment_patient ON appointments (clinic_id, patient_id, arrival_at);
