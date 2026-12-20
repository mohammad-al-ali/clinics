-- The treatment plan (D90, C3): one ordered list of items per patient, with no separate plan row, and every saved
-- version of an item kept. An item is never deleted: a mistaken or refused one is DECLINED. The id is chosen by the
-- device (D78). The tooth is an FDI code, or NULL for a general scope. The procedure code is validated by the
-- application against com.clinics.dental.VisitProcedure (the list may change without a migration), the status
-- against com.clinics.plan.PlanStatus. The estimate is money (D33): the amount and its own currency are both set or
-- both NULL, with the precision of the ledger (DECIMAL(14,2), more than zero); the application returns it only to an
-- account that holds FINANCE_READ and lets only an account that holds FINANCE_WRITE set or change it. Rows go with
-- their patient; a visit that is ever deleted only loses the link.
CREATE TABLE treatment_plan_items (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    tooth CHAR(2) CHARACTER SET ascii COLLATE ascii_bin NULL,
    procedure_code VARCHAR(24) CHARACTER SET ascii COLLATE ascii_bin NULL,
    description VARCHAR(120) NOT NULL,
    status VARCHAR(12) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    estimate_amount DECIMAL(14,2) NULL,
    estimate_currency CHAR(3) CHARACTER SET ascii COLLATE ascii_bin NULL,
    note VARCHAR(300) NULL,
    sort_order INT NOT NULL,
    visit_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    version BIGINT NOT NULL,
    created_at DATETIME(6) NOT NULL,
    created_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    updated_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    KEY ix_plan_item_patient (clinic_id, patient_id, sort_order, created_at, id),
    CONSTRAINT ck_plan_item_tooth CHECK (tooth IS NULL OR tooth REGEXP '^([1-4][1-8]|[5-8][1-5])$'),
    CONSTRAINT ck_plan_item_status CHECK (status IN ('PROPOSED', 'ACCEPTED', 'IN_PROGRESS', 'DONE', 'DECLINED')),
    CONSTRAINT ck_plan_item_estimate CHECK ((estimate_amount IS NULL AND estimate_currency IS NULL)
        OR (estimate_amount > 0 AND estimate_currency IN ('SYP', 'USD'))),
    CONSTRAINT ck_plan_item_sort CHECK (sort_order >= 0),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id) ON DELETE CASCADE,
    FOREIGN KEY (visit_id) REFERENCES dental_visits(id) ON DELETE SET NULL,
    FOREIGN KEY (created_by) REFERENCES accounts(id),
    FOREIGN KEY (updated_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Append-only: one row for each saved version of an item, with every field, so a status, an estimate, or a wording
-- that is later changed is never lost. No endpoint reads it yet; it holds the estimate, so it is financial data (D33).
CREATE TABLE treatment_plan_item_history (
    item_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    version BIGINT NOT NULL,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    patient_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    tooth CHAR(2) CHARACTER SET ascii COLLATE ascii_bin NULL,
    procedure_code VARCHAR(24) CHARACTER SET ascii COLLATE ascii_bin NULL,
    description VARCHAR(120) NOT NULL,
    status VARCHAR(12) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    estimate_amount DECIMAL(14,2) NULL,
    estimate_currency CHAR(3) CHARACTER SET ascii COLLATE ascii_bin NULL,
    note VARCHAR(300) NULL,
    sort_order INT NOT NULL,
    visit_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    saved_at DATETIME(6) NOT NULL,
    saved_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    PRIMARY KEY (item_id, version),
    FOREIGN KEY (clinic_id, patient_id) REFERENCES patients(clinic_id, id) ON DELETE CASCADE,
    FOREIGN KEY (saved_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
