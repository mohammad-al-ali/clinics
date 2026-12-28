-- A device that may open a session again without the code (D106). The device holds a random token; only its SHA-256
-- digest is here. It works while it has not been unused longer than the person chose, never past expires_at, and only
-- while the password it was made under is still the account's (password_stamp).
CREATE TABLE remembered_logins (
    token_hash CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    account_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    password_stamp CHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    idle_minutes INT NOT NULL,
    last_used_at DATETIME(6) NOT NULL,
    expires_at DATETIME(6) NOT NULL,
    PRIMARY KEY (token_hash),
    KEY ix_remembered_account (account_id),
    CONSTRAINT fk_remembered_account FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
