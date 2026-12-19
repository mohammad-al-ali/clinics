-- Medical interview rework (D80, increment 1a). Every question stores one of four states, and medicines and
-- allergies are lists. All of it is optional JSON, validated by the application against the catalogues in
-- com.clinics.patients; a NULL column means "nothing recorded", never "no".
--   answers      object: question code -> {"answer": YES|NO|UNKNOWN, "detail": text}; a question not asked is absent
--   steps        object: step code -> ASKED|UNKNOWN; a step not asked is absent
--   medicines    array of {class, name, dose, frequency}
--   allergies    array of {class, reaction, severity, note}
--   alert_codes  array of MedicalCondition codes: the ticked conditions plus what the answers, medicines, and
--                allergies raise. Derived by the application on every save.
-- Rows saved before this migration keep `conditions`, and their alerts are those conditions.

ALTER TABLE patient_medical_histories
    ADD COLUMN answers JSON NULL,
    ADD COLUMN steps JSON NULL,
    ADD COLUMN medicines JSON NULL,
    ADD COLUMN allergies JSON NULL,
    ADD COLUMN alert_codes JSON NULL;

ALTER TABLE patient_medical_history_revisions
    ADD COLUMN answers JSON NULL,
    ADD COLUMN steps JSON NULL,
    ADD COLUMN medicines JSON NULL,
    ADD COLUMN allergies JSON NULL,
    ADD COLUMN alert_codes JSON NULL;

UPDATE patient_medical_histories SET alert_codes = conditions;
UPDATE patient_medical_history_revisions SET alert_codes = conditions;

ALTER TABLE patient_medical_histories
    ADD CONSTRAINT ck_medical_answers_object CHECK (JSON_TYPE(answers) = 'OBJECT'),
    ADD CONSTRAINT ck_medical_steps_object CHECK (JSON_TYPE(steps) = 'OBJECT'),
    ADD CONSTRAINT ck_medical_medicines_array CHECK (JSON_TYPE(medicines) = 'ARRAY'),
    ADD CONSTRAINT ck_medical_allergies_array CHECK (JSON_TYPE(allergies) = 'ARRAY'),
    ADD CONSTRAINT ck_medical_alert_codes_array CHECK (JSON_TYPE(alert_codes) = 'ARRAY');

ALTER TABLE patient_medical_history_revisions
    ADD CONSTRAINT ck_medical_revision_answers_object CHECK (JSON_TYPE(answers) = 'OBJECT'),
    ADD CONSTRAINT ck_medical_revision_steps_object CHECK (JSON_TYPE(steps) = 'OBJECT'),
    ADD CONSTRAINT ck_medical_revision_medicines_array CHECK (JSON_TYPE(medicines) = 'ARRAY'),
    ADD CONSTRAINT ck_medical_revision_allergies_array CHECK (JSON_TYPE(allergies) = 'ARRAY'),
    ADD CONSTRAINT ck_medical_revision_alert_codes_array CHECK (JSON_TYPE(alert_codes) = 'ARRAY');
