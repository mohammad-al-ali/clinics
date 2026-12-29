-- Terms of use and privacy policy (D103). The owner writes each one in the admin app; every save is a new numbered
-- version, and an old version is never edited or deleted, so an acceptance always names a text that still exists.
-- The current document of a kind is the row with the highest version. published_by has no foreign key on purpose,
-- like admin_audit.admin_id: the history outlives the administrator's account.
CREATE TABLE legal_documents (
    kind VARCHAR(10) CHARACTER SET ascii NOT NULL,
    version INT NOT NULL,
    body MEDIUMTEXT NOT NULL,
    published_at DATETIME(6) NOT NULL,
    published_by CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NULL,
    PRIMARY KEY (kind, version),
    CONSTRAINT ck_legal_document_kind CHECK (kind IN ('TERMS', 'PRIVACY')),
    CONSTRAINT ck_legal_document_version CHECK (version >= 1)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- Which version of which document an account accepted, and when. It is per account, not per clinic: the doctor and
-- each member of the staff accept for themselves. The rows of a removed account go with it. accepted_at is the first
-- time; accepting the same version again changes nothing.
CREATE TABLE legal_acceptances (
    account_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    kind VARCHAR(10) CHARACTER SET ascii NOT NULL,
    version INT NOT NULL,
    accepted_at DATETIME(6) NOT NULL,
    PRIMARY KEY (account_id, kind, version),
    CONSTRAINT fk_legal_acceptance_account FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE,
    CONSTRAINT fk_legal_acceptance_document FOREIGN KEY (kind, version) REFERENCES legal_documents(kind, version)
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
