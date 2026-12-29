-- Two more of the clinic's own pick lists (D99), both used by the patient form:
--   AREA: a neighbourhood or town the clinic typed for a patient's address.
--   OCCUPATION: a patient's job.
-- Like the other kinds, an added entry is offered again next time and the folded name stores one word once.
ALTER TABLE clinic_list_items DROP CHECK ck_list_item_kind;
ALTER TABLE clinic_list_items
    ADD CONSTRAINT ck_list_item_kind CHECK (kind IN ('PROCEDURE', 'DISEASE', 'ALLERGY', 'AREA', 'OCCUPATION'));
