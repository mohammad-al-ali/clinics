CREATE TABLE audit_events (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    actor_doctor_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    action VARCHAR(40) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    target_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    target_version BIGINT NOT NULL,
    occurred_at DATETIME(6) NOT NULL,
    KEY ix_audit_clinic_target (clinic_id, target_id, occurred_at, id),
    FOREIGN KEY (clinic_id) REFERENCES clinics(id),
    FOREIGN KEY (actor_doctor_id) REFERENCES doctors(id)
) ENGINE=InnoDB;
