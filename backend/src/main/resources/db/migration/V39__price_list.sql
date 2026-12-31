-- What the clinic asks for each procedure (D109). One currency for the whole list, because a visit's fee is in one
-- currency and nothing is converted (D28). A price is only a suggestion for the next fee or estimate: no visit, plan,
-- or ledger row refers to it, so changing it changes nothing already recorded.
CREATE TABLE price_lists (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
    currency CHAR(3) CHARACTER SET ascii NOT NULL,
    version BIGINT NOT NULL,
    updated_at DATETIME(6) NOT NULL,
    CONSTRAINT ck_price_list_currency CHECK (currency IN ('SYP', 'USD')),
    CONSTRAINT fk_price_list_clinic FOREIGN KEY (clinic_id) REFERENCES clinics(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;

-- A procedure with no row has no price. name_key is the folded name, so one procedure is priced once.
CREATE TABLE price_list_items (
    clinic_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    name_key VARCHAR(80) NOT NULL COLLATE utf8mb4_bin,
    name VARCHAR(80) NOT NULL,
    price DECIMAL(14,2) NOT NULL,
    PRIMARY KEY (clinic_id, name_key),
    CONSTRAINT ck_price_list_price CHECK (price > 0),
    CONSTRAINT fk_price_list_item FOREIGN KEY (clinic_id) REFERENCES price_lists(clinic_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
