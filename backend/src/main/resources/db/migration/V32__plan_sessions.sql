-- Sessions of a treatment (D97). A plan item may take several visits («مراجعات»): the doctor says how many are
-- expected and changes the number freely while treating. A visit may name the plan item it is a session of; the
-- sessions done and the amount charged so far are read from those visits and their fees, never stored twice.
ALTER TABLE treatment_plan_items
    ADD COLUMN planned_visits SMALLINT NOT NULL DEFAULT 1 AFTER estimate_currency,
    ADD CONSTRAINT ck_plan_item_visits CHECK (planned_visits BETWEEN 1 AND 50);
ALTER TABLE treatment_plan_item_history
    ADD COLUMN planned_visits SMALLINT NOT NULL DEFAULT 1 AFTER estimate_currency;
ALTER TABLE dental_visits
    ADD COLUMN plan_item_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    ADD KEY ix_visit_plan_item (clinic_id, plan_item_id),
    ADD CONSTRAINT fk_visit_plan_item FOREIGN KEY (plan_item_id) REFERENCES treatment_plan_items(id) ON DELETE SET NULL;
