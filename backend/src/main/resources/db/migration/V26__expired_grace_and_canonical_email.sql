-- Market-readiness stage A (D81 amendment, 2026-12-20).

-- 1. How long a clinic whose licence EXPIRED stays read-only before it is blocked altogether. The owner sets it
-- centrally; 0 blocks at once. It never applies to a clinic whose licence carries its own enforcement choice.
ALTER TABLE platform_settings
    ADD COLUMN expired_read_only_days INT NOT NULL DEFAULT 30,
    ADD CONSTRAINT ck_settings_expired_days CHECK (expired_read_only_days BETWEEN 0 AND 365);

-- 2. One person, one trial. email_canonical is the e-mail with its +tag removed on every domain, dots removed and
-- googlemail.com read as gmail.com for Gmail, and lower case (the application's EmailAddresses.canonical does the same).
-- A registration whose canonical e-mail is already in this column is refused whatever the licence state of the
-- clinic that holds it, so a stopped clinic's doctor cannot get a fresh trial with a +tag or a dotted spelling.
-- The phone needs no new column: it is stored normalised (+9639XXXXXXXX) and already unique (V14).
ALTER TABLE accounts
    ADD COLUMN email_canonical VARCHAR(254) CHARACTER SET ascii COLLATE ascii_bin NULL AFTER email;

UPDATE accounts SET email_canonical = LOWER(email) WHERE email IS NOT NULL;

-- Remove the +tag (kept when the local part would be empty). The local part is everything before the last '@'.
UPDATE accounts
SET email_canonical = CONCAT(
        IF(LOCATE('+', LEFT(email_canonical, CHAR_LENGTH(email_canonical) - CHAR_LENGTH(SUBSTRING_INDEX(email_canonical, '@', -1)) - 1)) > 1,
           SUBSTRING_INDEX(LEFT(email_canonical, CHAR_LENGTH(email_canonical) - CHAR_LENGTH(SUBSTRING_INDEX(email_canonical, '@', -1)) - 1), '+', 1),
           LEFT(email_canonical, CHAR_LENGTH(email_canonical) - CHAR_LENGTH(SUBSTRING_INDEX(email_canonical, '@', -1)) - 1)),
        '@', SUBSTRING_INDEX(email_canonical, '@', -1))
WHERE email_canonical LIKE '_%@%';

-- Gmail ignores dots in the local part, and googlemail.com is the same mailbox as gmail.com.
UPDATE accounts
SET email_canonical = CONCAT(
        IF(CHAR_LENGTH(REPLACE(LEFT(email_canonical, CHAR_LENGTH(email_canonical) - CHAR_LENGTH(SUBSTRING_INDEX(email_canonical, '@', -1)) - 1), '.', '')) > 0,
           REPLACE(LEFT(email_canonical, CHAR_LENGTH(email_canonical) - CHAR_LENGTH(SUBSTRING_INDEX(email_canonical, '@', -1)) - 1), '.', ''),
           LEFT(email_canonical, CHAR_LENGTH(email_canonical) - CHAR_LENGTH(SUBSTRING_INDEX(email_canonical, '@', -1)) - 1)),
        '@gmail.com')
WHERE SUBSTRING_INDEX(email_canonical, '@', -1) IN ('gmail.com', 'googlemail.com') AND email_canonical LIKE '_%@%';

-- Accounts that already collide once canonical (for example a.b@gmail.com and ab@gmail.com) must not make the unique
-- index fail, and none is deleted or locked out: the oldest keeps its canonical e-mail and the later ones keep NULL, so
-- they sign in as before but do not guard their spelling. DISTINCT keeps MySQL from merging the derived table into the
-- UPDATE, which it forbids for the table being updated.
UPDATE accounts SET email_canonical = NULL
WHERE id IN (
    SELECT id FROM (
        SELECT DISTINCT later.id AS id
        FROM accounts later JOIN accounts earlier
          ON earlier.email_canonical = later.email_canonical AND earlier.id <> later.id
         AND (earlier.created_at < later.created_at OR (earlier.created_at = later.created_at AND earlier.id < later.id))
    ) AS duplicates
);

ALTER TABLE accounts ADD CONSTRAINT uq_account_email_canonical UNIQUE (email_canonical);
