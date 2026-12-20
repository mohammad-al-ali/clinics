-- Diagnosis forms (D87, C2): templates stored as data, the forms a doctor fills from them, and every saved version.
-- The built-in dental set is a row with no clinic (clinic_id NULL) that every clinic reads; a clinic's own copy is a
-- row with the clinic's id and a higher version. owner_key is the clinic's id, or all zeros for the built-in sets, so
-- that a code and version are unique per owner (a unique key over a NULL clinic_id would allow duplicates).
-- The definition and the answers are JSON validated by the application (com.clinics.diagnosis).
CREATE TABLE diagnosis_templates (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    owner_key CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    code VARCHAR(40) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    version INT NOT NULL,
    name VARCHAR(120) NOT NULL,
    definition JSON NOT NULL,
    created_at DATETIME(6) NOT NULL,
    UNIQUE KEY uq_diagnosis_template_version (owner_key, code, version),
    CONSTRAINT ck_diagnosis_definition_object CHECK (JSON_TYPE(definition) = 'OBJECT'),
    FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- One row per form. The id is chosen by the device (D78). template_code and template_version are kept with the id so
-- a form always says which wording it was filled with. completed_at is NULL while the form is a draft. Rows go with
-- their patient; a visit that is ever deleted only loses the link.
CREATE TABLE diagnosis_forms (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    visit_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    template_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    template_code VARCHAR(40) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    template_version INT NOT NULL,
    answers JSON NOT NULL,
    completed_at DATETIME(6) NULL,
    version BIGINT NOT NULL,
    created_at DATETIME(6) NOT NULL,
    created_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    updated_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    KEY ix_diagnosis_form_patient (clinic_id, patient_id, updated_at, id),
    CONSTRAINT ck_diagnosis_answers_object CHECK (JSON_TYPE(answers) = 'OBJECT'),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id) ON DELETE CASCADE,
    FOREIGN KEY (visit_id) REFERENCES dental_visits(id) ON DELETE SET NULL,
    FOREIGN KEY (template_id) REFERENCES diagnosis_templates(id),
    FOREIGN KEY (created_by) REFERENCES accounts(id),
    FOREIGN KEY (updated_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Append-only: one row for each saved version of a form, so what a draft said before it was changed is never lost.
CREATE TABLE diagnosis_form_history (
    form_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    version BIGINT NOT NULL,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    visit_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    answers JSON NOT NULL,
    completed BOOLEAN NOT NULL,
    saved_at DATETIME(6) NOT NULL,
    saved_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    PRIMARY KEY (form_id, version),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id) ON DELETE CASCADE,
    FOREIGN KEY (saved_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- The built-in dental set, version 1. The wording is a draft for the two dentists to review (reviewed is false).
-- suggestsState names a tooth state of com.clinics.dental.ToothState that the client offers for the tooth when the
-- finding is chosen; the server never changes the chart from a form. Field types: choice, multi_choice, number, text,
-- date, tooth, tooth_findings.
INSERT INTO diagnosis_templates (id, clinic_id, owner_key, code, version, name, definition, created_at)
VALUES ('8b0f6c3e-5a1d-4e7b-9c24-d1a9e0000001', NULL, '00000000-0000-0000-0000-000000000000', 'DENTAL', 1,
'التشخيص السني',
'{
  "reviewed": false,
  "sections": [
    {"id": "complaint", "title": "الشكوى الرئيسية", "fields": [
      {"id": "chiefComplaint", "type": "text", "label": "الشكوى بكلام المريض", "required": true, "maxLength": 500},
      {"id": "duration", "type": "choice", "label": "منذ متى؟", "options": [
        {"value": "TODAY", "label": "اليوم"},
        {"value": "DAYS", "label": "أيام"},
        {"value": "WEEKS", "label": "أسابيع"},
        {"value": "MONTHS", "label": "أشهر"},
        {"value": "OVER_YEAR", "label": "أكثر من سنة"}]},
      {"id": "pain", "type": "choice", "label": "شدة الألم", "options": [
        {"value": "NONE", "label": "لا يوجد"},
        {"value": "MILD", "label": "خفيف"},
        {"value": "MODERATE", "label": "متوسط"},
        {"value": "SEVERE", "label": "شديد"}]},
      {"id": "painKind", "type": "multi_choice", "label": "نوع الألم", "options": [
        {"value": "ON_COLD", "label": "عند البارد"},
        {"value": "ON_HEAT", "label": "عند الساخن"},
        {"value": "ON_BITING", "label": "عند العض"},
        {"value": "SPONTANEOUS", "label": "عفوي"},
        {"value": "AT_NIGHT", "label": "ليلًا"}]}
    ]},
    {"id": "examination", "title": "الفحص السريري", "fields": [
      {"id": "extraOral", "type": "text", "label": "الفحص خارج الفم", "maxLength": 500},
      {"id": "softTissue", "type": "text", "label": "الأنسجة الرخوة", "maxLength": 500},
      {"id": "oralHygiene", "type": "choice", "label": "نظافة الفم", "options": [
        {"value": "GOOD", "label": "جيدة"},
        {"value": "FAIR", "label": "متوسطة"},
        {"value": "POOR", "label": "سيئة"}]},
      {"id": "gums", "type": "choice", "label": "اللثة", "options": [
        {"value": "HEALTHY", "label": "سليمة"},
        {"value": "GINGIVITIS", "label": "التهاب لثة"},
        {"value": "PERIODONTITIS", "label": "التهاب نسج داعمة"}]},
      {"id": "mobility", "type": "choice", "label": "حركة الأسنان", "options": [
        {"value": "NONE", "label": "لا توجد"},
        {"value": "MILD", "label": "خفيفة"},
        {"value": "MODERATE", "label": "متوسطة"},
        {"value": "SEVERE", "label": "شديدة"}]},
      {"id": "bite", "type": "text", "label": "الإطباق", "maxLength": 300}
    ]},
    {"id": "teeth", "title": "تشخيص الأسنان", "fields": [
      {"id": "teethFindings", "type": "tooth_findings", "label": "تشخيص كل سن", "maxRows": 64, "noteMaxLength": 300, "options": [
        {"value": "CARIES_SUPERFICIAL", "label": "نخر سطحي", "suggestsState": "CARIES"},
        {"value": "CARIES_MODERATE", "label": "نخر متوسط", "suggestsState": "CARIES"},
        {"value": "CARIES_DEEP", "label": "نخر عميق", "suggestsState": "CARIES"},
        {"value": "PULPITIS_REVERSIBLE", "label": "التهاب لب عكوس", "suggestsState": "CARIES"},
        {"value": "PULPITIS_IRREVERSIBLE", "label": "التهاب لب غير عكوس", "suggestsState": "CARIES"},
        {"value": "PULP_NECROSIS", "label": "نخر لب", "suggestsState": "CARIES"},
        {"value": "APICAL_PERIODONTITIS", "label": "التهاب حول الذروة"},
        {"value": "FRACTURE", "label": "كسر", "suggestsState": "FRACTURED"},
        {"value": "NEEDS_EXTRACTION", "label": "يحتاج قلع", "suggestsState": "EXTRACTION_NEEDED"},
        {"value": "IMPACTED", "label": "سن مطمور", "suggestsState": "IMPACTED"}]}
    ]},
    {"id": "radiographic", "title": "الفحص الشعاعي", "fields": [
      {"id": "radiographKinds", "type": "multi_choice", "label": "نوع الصورة", "options": [
        {"value": "PERIAPICAL", "label": "ذروية"},
        {"value": "BITEWING", "label": "جناحية"},
        {"value": "PANORAMIC", "label": "بانورامية"}]},
      {"id": "radiographFindings", "type": "text", "label": "الموجودات الشعاعية", "maxLength": 1000}
    ]},
    {"id": "plan", "title": "الخطة", "fields": [
      {"id": "plan", "type": "text", "label": "الخطة المقترحة", "maxLength": 2000}
    ]}
  ]
}',
UTC_TIMESTAMP(6));
