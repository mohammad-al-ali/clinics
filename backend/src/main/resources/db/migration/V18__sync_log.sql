-- OFFLINE_SYNC.md: one row for every change to what a device keeps, written in the transaction of the
-- change. seq is the cursor a device pulls after. Rows made before this table existed are not
-- backfilled: a device takes a snapshot first and pulls from the cursor that comes with it.
CREATE TABLE sync_log (
    seq BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    entity VARCHAR(16) CHARACTER SET ascii NOT NULL,
    entity_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    KEY ix_sync_clinic_seq (clinic_id, seq),
    FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB;
