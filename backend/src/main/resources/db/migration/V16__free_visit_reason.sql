-- D69, D73: the visit reason is free text, and a patient booked by name may have no phone yet.
-- The codes of V8 become the words the app showed for them, so every stored reason reads the same.
ALTER TABLE appointments DROP CHECK ck_appointment_reason;

ALTER TABLE appointments MODIFY reason VARCHAR(80) NULL;

UPDATE appointments SET reason = CASE reason
        WHEN 'CHECKUP' THEN 'فحص'
        WHEN 'CLEANING' THEN 'تنظيف'
        WHEN 'FILLING' THEN 'حشوة'
        WHEN 'EXTRACTION' THEN 'خلع'
        WHEN 'ROOT_CANAL' THEN 'علاج عصب'
        WHEN 'PROSTHODONTICS' THEN 'تركيبات'
        WHEN 'ORTHODONTICS' THEN 'تقويم'
        WHEN 'EMERGENCY' THEN 'ألم طارئ'
        WHEN 'FOLLOW_UP' THEN 'متابعة'
        WHEN 'OTHER' THEN 'أخرى'
        ELSE reason END
    WHERE reason IS NOT NULL;

-- The clinic's own suggestion list is the reasons it has used; this reads it without its appointments.
CREATE INDEX ix_appointment_reason ON appointments (clinic_id, reason, created_at);

ALTER TABLE patients MODIFY phone VARCHAR(40) NULL;
