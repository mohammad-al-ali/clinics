-- Staff accounts (D33, D46). A doctor row becomes an account: a person who signs in. Every id and
-- password hash stays, so the actor ids already stored in audit events, ledger entries, and medical
-- history revisions remain valid. MySQL repoints the foreign keys that reference the renamed table.
RENAME TABLE doctors TO accounts;

-- The actor of an audit event is the acting account, whatever its role. The foreign key follows
-- the column; its index keeps the name MySQL generated in V4 (actor_doctor_id).
ALTER TABLE audit_events RENAME COLUMN actor_doctor_id TO actor_account_id;
