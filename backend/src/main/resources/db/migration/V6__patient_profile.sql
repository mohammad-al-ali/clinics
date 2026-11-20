-- Realistic patient record (D24). Every new column may be empty: a patient booked quickly with
-- only a name and phone keeps an incomplete record until sex and birth date are entered.
ALTER TABLE patients
    ADD COLUMN sex VARCHAR(6) CHARACTER SET ascii NULL,
    ADD COLUMN birth_date DATE NULL,
    ADD COLUMN birth_date_estimated BOOLEAN NOT NULL DEFAULT FALSE,
    ADD COLUMN address VARCHAR(120) NULL,
    ADD COLUMN occupation VARCHAR(80) NULL,
    ADD COLUMN referral_source VARCHAR(16) CHARACTER SET ascii NULL,
    ADD COLUMN notes VARCHAR(1000) NULL,
    ADD CONSTRAINT ck_patient_sex CHECK (sex IS NULL OR sex IN ('MALE', 'FEMALE')),
    ADD CONSTRAINT ck_patient_referral CHECK (referral_source IS NULL OR referral_source IN
        ('FAMILY_FRIEND', 'EXISTING_PATIENT', 'DOCTOR', 'SOCIAL_MEDIA', 'INTERNET', 'CLINIC_SIGN', 'OTHER')),
    ADD CONSTRAINT ck_patient_birth_estimate CHECK (birth_date IS NOT NULL OR NOT birth_date_estimated);
