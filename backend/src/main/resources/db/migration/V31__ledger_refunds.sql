-- Refunds on the patient account (D95). One more kind of entry, append-only like the rest:
--   REFUND: the clinic hands money back to the patient. It raises the balance and comes off what was collected.
-- It carries a written reason in `note`; the service requires it.
ALTER TABLE ledger_entries DROP CHECK ck_ledger_kind;
ALTER TABLE ledger_entries
    ADD CONSTRAINT ck_ledger_kind CHECK (kind IN ('CHARGE', 'PAYMENT', 'REFUND'));
