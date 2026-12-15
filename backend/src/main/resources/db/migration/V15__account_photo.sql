-- D65: the signed-in person's own picture, shown in the corner of every screen and in «حسابي». One
-- per account, replaced in place. The app shrinks a picture before sending it; the limit is 1 MiB.
CREATE TABLE account_photos (
    account_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    media_type VARCHAR(32) CHARACTER SET ascii NOT NULL,
    size_bytes INT NOT NULL,
    content MEDIUMBLOB NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    FOREIGN KEY (account_id) REFERENCES accounts(id) ON DELETE CASCADE,
    CHECK (size_bytes BETWEEN 1 AND 1048576 AND size_bytes = OCTET_LENGTH(content)),
    CHECK (media_type IN ('image/jpeg', 'image/png', 'image/webp'))
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
