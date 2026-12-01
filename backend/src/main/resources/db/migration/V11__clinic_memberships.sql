-- A membership links one account to one clinic with a role (docs/STAFF_ACCESS.md). The clinic's
-- doctor (clinics.doctor_id) holds every permission implicitly; what any other member may do is the
-- rows of membership_permissions. Memberships are unique per clinic and account, never per account
-- alone, so one person can belong to several clinics later; the application resolves exactly one
-- active membership for now.
CREATE TABLE clinic_memberships (
    id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    account_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    role VARCHAR(12) CHARACTER SET ascii NOT NULL,
    job_title VARCHAR(80) NULL,
    treats_patients BOOLEAN NOT NULL DEFAULT FALSE,
    status VARCHAR(8) CHARACTER SET ascii NOT NULL DEFAULT 'ACTIVE',
    created_at DATETIME(6) NOT NULL,
    UNIQUE KEY uq_membership_clinic_account (clinic_id, account_id),
    UNIQUE KEY uq_membership_clinic (clinic_id, id),
    -- Resolving the caller on every request: the active membership of one account.
    KEY ix_membership_account (account_id, status),
    CONSTRAINT fk_membership_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id),
    CONSTRAINT fk_membership_account FOREIGN KEY (account_id) REFERENCES accounts(id),
    CONSTRAINT ck_membership_role CHECK (role IN ('DOCTOR', 'SECRETARY')),
    CONSTRAINT ck_membership_status CHECK (status IN ('ACTIVE', 'DISABLED'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- The permission keys a membership holds. The catalogue of keys is defined in code (Permission),
-- so a new key needs no migration; a key the code no longer knows grants nothing. The clinic's
-- doctor has no rows: that account holds every key implicitly.
CREATE TABLE membership_permissions (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    membership_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    permission VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    PRIMARY KEY (clinic_id, membership_id, permission),
    CONSTRAINT fk_permission_membership FOREIGN KEY (clinic_id, membership_id)
        REFERENCES clinic_memberships(clinic_id, id)
) ENGINE=InnoDB;

-- Every existing clinic has one doctor, who becomes its first member.
INSERT INTO clinic_memberships (id, clinic_id, account_id, role, treats_patients, status, created_at)
SELECT UUID(), c.id, c.doctor_id, 'DOCTOR', TRUE, 'ACTIVE', a.created_at
FROM clinics c JOIN accounts a ON a.id = c.doctor_id;
