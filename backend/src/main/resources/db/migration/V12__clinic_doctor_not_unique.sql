-- One doctor may run more than one clinic later (docs/STAFF_ACCESS.md), so a clinic's doctor is no
-- longer unique across clinics. V1 declared doctor_id UNIQUE without a name; MySQL named that index
-- doctor_id. The plain index replaces it for the foreign key in the same statement.
ALTER TABLE clinics ADD INDEX ix_clinic_doctor (doctor_id), DROP INDEX doctor_id;
