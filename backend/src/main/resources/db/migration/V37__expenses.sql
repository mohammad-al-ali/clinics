-- What the clinic spends (D107). Append-only like the patient ledger: a row's amount, category, date, and note never
-- change. A mistake is cancelled (the row stays and stops counting) and, when it is corrected, a new row names the one
-- it replaces in corrects_id. Amounts are kept per currency and never converted (D28).
CREATE TABLE expenses (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    amount DECIMAL(14,2) NOT NULL,
    currency CHAR(3) CHARACTER SET ascii NOT NULL,
    -- The category's name as it was when recorded, so removing a category changes no past expense.
    category VARCHAR(40) NOT NULL,
    expense_date DATE NOT NULL,
    note VARCHAR(200) NULL,
    corrects_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    request_hash CHAR(64) CHARACTER SET ascii NOT NULL,
    created_at DATETIME(6) NOT NULL,
    created_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    cancelled_at DATETIME(6) NULL,
    cancelled_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    UNIQUE KEY uq_expense_corrects (corrects_id),
    KEY ix_expense_day (clinic_id, expense_date, created_at, id),
    CONSTRAINT ck_expense_currency CHECK (currency IN ('SYP', 'USD')),
    CONSTRAINT ck_expense_amount CHECK (amount > 0),
    CONSTRAINT ck_expense_cancelled CHECK ((cancelled_at IS NULL) = (cancelled_by IS NULL)),
    CONSTRAINT fk_expense_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE,
    CONSTRAINT fk_expense_author FOREIGN KEY (created_by) REFERENCES accounts(id),
    CONSTRAINT fk_expense_canceller FOREIGN KEY (cancelled_by) REFERENCES accounts(id)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- How a clinic's category list differs from the built-in one (ExpenseCategories): a category it added, or, with
-- hidden, one it removed. name_key is the folded name, so one word is stored once.
CREATE TABLE expense_categories (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    name VARCHAR(40) NOT NULL,
    name_key VARCHAR(40) NOT NULL COLLATE utf8mb4_bin,
    hidden BOOLEAN NOT NULL DEFAULT FALSE,
    created_at DATETIME(6) NOT NULL,
    PRIMARY KEY (clinic_id, name_key),
    CONSTRAINT fk_expense_category_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Income is read across patients by day.
CREATE INDEX ix_ledger_clinic_day ON ledger_entries (clinic_id, entry_date);
