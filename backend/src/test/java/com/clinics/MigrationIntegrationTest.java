package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.jdbc.datasource.DriverManagerDataSource;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Permission;
import com.clinics.identity.Role;

/**
 * A clinic that exists before staff accounts keeps working after the upgrade: a schema at V9 with
 * a row in every table migrates to the current version on real MySQL, every id, password hash, and
 * stored actor survives, and the foreign keys that pointed at {@code doctors} still hold.
 *
 * <p>It rebuilds the schema, so it runs without a Spring context and refuses any database that is
 * not a disposable {@code clinics_test_*} one before it sends a single statement that changes anything.
 */
class MigrationIntegrationTest {
    private static final String DOCTOR = "11111111-1111-4111-8111-111111111111";
    private static final String OTHER_DOCTOR = "22222222-2222-4222-8222-222222222222";
    private static final String CLINIC = "33333333-3333-4333-8333-333333333333";
    private static final String OTHER_CLINIC = "44444444-4444-4444-8444-444444444444";
    private static final String PATIENT = "55555555-5555-4555-8555-555555555555";
    private static final String VISIT = "66666666-6666-4666-8666-666666666666";
    private static final String ENTRY = "77777777-7777-4777-8777-777777777777";
    private static final String PASSWORD = "Synthetic-test-only-123!";

    @Test
    void aSchemaAtVersionNineWithDataUpgradesAndKeepsEveryAccountActorAndForeignKey() {
        String url = System.getenv("DB_URL");
        assertThat(url).as("DB_URL must name a disposable test database").isNotNull().contains("/clinics_test_");
        DataSource source = new DriverManagerDataSource(url, System.getenv("DB_USERNAME"), System.getenv("DB_PASSWORD"));
        JdbcTemplate jdbc = new JdbcTemplate(source);
        assertThat(jdbc.queryForObject("SELECT DATABASE()", String.class))
                .as("Tests must never rebuild an application database").startsWith("clinics_test_");

        Flyway current = Flyway.configure().dataSource(source).locations("classpath:db/migration").load();
        try {
            Flyway nine = Flyway.configure().dataSource(source).locations("classpath:db/migration").target("9")
                    .cleanDisabled(false).load();
            nine.clean();
            nine.migrate();
            assertThat(jdbc.queryForObject("SELECT MAX(CAST(version AS UNSIGNED)) FROM flyway_schema_history", Integer.class))
                    .isEqualTo(9);
            String hash = new BCryptPasswordEncoder(4).encode(PASSWORD);
            insertVersionNineRows(jdbc, hash);
            Map<String, Long> before = counts(jdbc, List.of("clinics", "patients", "appointments", "patient_attachments",
                    "dental_visits", "dental_visit_procedures", "patient_medical_histories",
                    "patient_medical_history_revisions", "audit_events", "ledger_entries"));

            current.migrate();

            // Accounts: the doctors' rows under a new name, untouched.
            assertThat(jdbc.queryForList("SELECT id, email, password_hash, CAST(created_at AS CHAR) AS created_at "
                    + "FROM accounts ORDER BY email")).containsExactly(
                    Map.of("id", DOCTOR, "email", "before@example.test", "password_hash", hash,
                            "created_at", "2026-01-02 03:04:05.123456"),
                    Map.of("id", OTHER_DOCTOR, "email", "other-before@example.test", "password_hash", hash,
                            "created_at", "2026-02-03 04:05:06.000000"));
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() "
                    + "AND table_name = 'doctors'", Integer.class)).isZero();
            assertThat(counts(jdbc, List.copyOf(before.keySet()))).as("No clinic record is lost or added").isEqualTo(before);

            // V13 (increment 1.4) adds the sign-in counters and the audit read index, and touches no data.
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM login_throttle", Integer.class)).isZero();
            assertThat(jdbc.queryForList("SELECT DISTINCT index_name FROM information_schema.statistics WHERE "
                    + "table_schema = DATABASE() AND table_name = 'audit_events'", String.class))
                    .contains("ix_audit_clinic_target", "ix_audit_clinic_time");

            // V14 (D60) gives accounts an optional name and phone and makes the email optional; no existing
            // account gets a phone or a name, and every one keeps its email.
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM accounts WHERE phone IS NULL AND display_name IS NULL "
                    + "AND email IS NOT NULL", Integer.class)).isEqualTo(2);
            String staffAccount = UUID.randomUUID().toString();
            jdbc.update("INSERT INTO accounts (id, display_name, phone, password_hash, created_at) "
                    + "VALUES (?, 'موظفة', '+963944000101', ?, NOW(6))", staffAccount, hash);
            jdbc.update("INSERT INTO accounts (id, display_name, phone, password_hash, created_at) "
                    + "VALUES (?, 'موظفة أخرى', '+963944000102', ?, NOW(6))", UUID.randomUUID().toString(), hash);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM accounts WHERE email IS NULL", Integer.class)).isEqualTo(2);
            assertThatThrownBy(() -> jdbc.update("INSERT INTO accounts (id, phone, password_hash, created_at) "
                    + "VALUES (?, '+963944000101', ?, NOW(6))", UUID.randomUUID().toString(), hash))
                    .as("a phone belongs to one account").isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> jdbc.update("INSERT INTO accounts (id, password_hash, created_at) VALUES (?, ?, NOW(6))",
                    UUID.randomUUID().toString(), hash)).as("an account needs an email or a phone")
                    .isInstanceOf(org.springframework.dao.DataAccessException.class);
            jdbc.update("DELETE FROM accounts WHERE email IS NULL");

            // V15 (D65) adds the accounts' own photos, and no existing account has one.
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM account_photos", Integer.class)).isZero();

            // V16 (D69) turns a stored reason code into the words the app showed for it.
            assertThat(jdbc.queryForObject("SELECT reason FROM appointments", String.class)).isEqualTo("حشوة");

            // V21 (D80) adds the interview columns. A history saved before keeps its ticked conditions as its alerts
            // and has no answers, steps, medicines, or allergies: «not asked», never «no».
            assertThat(jdbc.queryForMap("SELECT CAST(conditions AS CHAR) AS conditions, CAST(alert_codes AS CHAR) AS alerts, "
                    + "answers, steps, medicines, allergies FROM patient_medical_histories")).containsEntry("conditions", "[\"DIABETES\"]")
                    .containsEntry("alerts", "[\"DIABETES\"]").containsEntry("answers", null).containsEntry("steps", null)
                    .containsEntry("medicines", null).containsEntry("allergies", null);
            assertThat(jdbc.queryForObject("SELECT CAST(alert_codes AS CHAR) FROM patient_medical_history_revisions "
                    + "WHERE version = 1", String.class)).isEqualTo("[]");
            assertThatThrownBy(() -> jdbc.update("UPDATE patient_medical_histories SET answers = '[]'"))
                    .isInstanceOf(org.springframework.dao.DataAccessException.class).hasMessageContaining("ck_medical_answers_object");

            // One active DOCTOR membership per clinic, for the clinic's doctor, with no stored keys.
            assertThat(jdbc.queryForList("SELECT clinic_id, account_id, role, status, treats_patients, "
                    + "CAST(created_at AS CHAR) AS created_at FROM clinic_memberships ORDER BY clinic_id"))
                    .containsExactly(
                            Map.of("clinic_id", CLINIC, "account_id", DOCTOR, "role", "DOCTOR", "status", "ACTIVE",
                                    "treats_patients", true, "created_at", "2026-01-02 03:04:05.123456"),
                            Map.of("clinic_id", OTHER_CLINIC, "account_id", OTHER_DOCTOR, "role", "DOCTOR",
                                    "status", "ACTIVE", "treats_patients", true, "created_at", "2026-02-03 04:05:06.000000"));
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM membership_permissions", Integer.class)).isZero();

            // The stored actors still name the same account.
            assertThat(jdbc.queryForObject("SELECT actor_account_id FROM audit_events", String.class)).isEqualTo(DOCTOR);
            assertThat(jdbc.queryForObject("SELECT created_by FROM ledger_entries", String.class)).isEqualTo(DOCTOR);
            assertThat(jdbc.queryForObject("SELECT saved_by FROM patient_medical_history_revisions", String.class))
                    .isEqualTo(DOCTOR);
            assertThat(jdbc.queryForObject("SELECT CAST(amount AS CHAR) FROM ledger_entries", String.class)).isEqualTo("75.50");

            // The foreign keys that pointed at doctors now point at accounts, and still refuse an unknown account.
            assertThat(jdbc.queryForList("SELECT table_name FROM information_schema.referential_constraints "
                    + "WHERE constraint_schema = DATABASE() AND referenced_table_name = 'accounts' ORDER BY table_name",
                    String.class)).containsExactly("account_photos", "audit_events", "clinic_memberships", "clinics", "diagnosis_form_history",
                    "diagnosis_forms", "diagnosis_forms", "expenses", "expenses", "ledger_entries", "legal_acceptances", "patient_medical_history_revisions", "prescriptions", "prescriptions", "remembered_logins",
                    "tooth_state_history", "tooth_states", "treatment_plan_item_history", "treatment_plan_items",
                    "treatment_plan_items");
            String nobody = UUID.randomUUID().toString();
            assertThatThrownBy(() -> audit(jdbc, nobody)).isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> ledger(jdbc, nobody)).isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> revision(jdbc, 2, nobody)).isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> clinic(jdbc, UUID.randomUUID().toString(), nobody))
                    .isInstanceOf(DataIntegrityViolationException.class);
            audit(jdbc, DOCTOR);
            ledger(jdbc, DOCTOR);
            revision(jdbc, 2, DOCTOR);

            // The upgraded doctor is resolved as the clinic's doctor, holding every permission, and the
            // password that was stored still matches.
            Actor doctor = new ClinicContext(JdbcClient.create(source)).find(DOCTOR).orElseThrow();
            assertThat(doctor.clinicId()).isEqualTo(CLINIC);
            assertThat(doctor.accountId()).isEqualTo(DOCTOR);
            assertThat(doctor.role()).isEqualTo(Role.DOCTOR);
            assertThat(doctor.clinicDoctor()).isTrue();
            assertThat(doctor.permissions()).containsExactly(Permission.values());
            assertThat(new BCryptPasswordEncoder().matches(PASSWORD,
                    jdbc.queryForObject("SELECT password_hash FROM accounts WHERE id = ?", String.class, DOCTOR))).isTrue();

            // The schema no longer blocks what comes later: a doctor with a second clinic, a clinic with
            // several members, and one account in several clinics. It still allows a person once per clinic.
            String second = UUID.randomUUID().toString();
            clinic(jdbc, second, DOCTOR);
            membership(jdbc, second, DOCTOR, "DOCTOR");
            membership(jdbc, CLINIC, OTHER_DOCTOR, "SECRETARY");
            assertThatThrownBy(() -> membership(jdbc, CLINIC, OTHER_DOCTOR, "SECRETARY"))
                    .isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> membership(jdbc, CLINIC, nobody, "SECRETARY"))
                    .isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> jdbc.update("INSERT INTO clinic_memberships (id, clinic_id, account_id, role, "
                    + "created_at) VALUES (?, ?, ?, 'OWNER', NOW(6))", UUID.randomUUID().toString(), OTHER_CLINIC, DOCTOR))
                    .isInstanceOf(org.springframework.dao.DataAccessException.class)
                    .hasMessageContaining("ck_membership_role");
            // A permission row belongs to a membership of the same clinic.
            assertThatThrownBy(() -> jdbc.update("INSERT INTO membership_permissions (clinic_id, membership_id, permission) "
                    + "SELECT ?, id, 'FINANCE_READ' FROM clinic_memberships WHERE clinic_id = ? AND account_id = ?",
                    OTHER_CLINIC, CLINIC, OTHER_DOCTOR)).isInstanceOf(DataIntegrityViolationException.class);
        } finally {
            // Whatever happened, leave the current schema for the classes that run after this one.
            current.migrate();
        }
    }

    /**
     * V26 gives every account a canonical e-mail (lower case, +tag removed, dots removed for Gmail) behind a unique index.
     * Accounts that already collide once canonical must not make the migration fail: all keep signing in, the oldest keeps
     * the canonical form, and the later ones are left without one.
     */
    @Test
    void canonicalEmailsAreBackfilledAndAnExistingCollisionKeepsEveryAccountWithTheOldestGuardingTheName() {
        String url = System.getenv("DB_URL");
        assertThat(url).as("DB_URL must name a disposable test database").isNotNull().contains("/clinics_test_");
        DataSource source = new DriverManagerDataSource(url, System.getenv("DB_USERNAME"), System.getenv("DB_PASSWORD"));
        JdbcTemplate jdbc = new JdbcTemplate(source);
        assertThat(jdbc.queryForObject("SELECT DATABASE()", String.class)).startsWith("clinics_test_");
        Flyway current = Flyway.configure().dataSource(source).locations("classpath:db/migration").load();
        try {
            Flyway before = Flyway.configure().dataSource(source).locations("classpath:db/migration").target("25")
                    .cleanDisabled(false).load();
            before.clean();
            before.migrate();
            String hash = new BCryptPasswordEncoder(4).encode(PASSWORD);
            Map<String, String> typed = new java.util.LinkedHashMap<>();
            typed.put("First.Last@Gmail.com", "2026-01-01 00:00:00");
            typed.put("firstlast+x@gmail.com", "2026-02-01 00:00:00");
            typed.put("Sam+Tag@Example.Test", "2026-01-05 00:00:00");
            typed.put("sam@example.test", "2026-03-01 00:00:00");
            typed.put("dotted.name@example.test", "2026-01-01 00:00:00");
            typed.put("someone@googlemail.com", "2026-01-01 00:00:00");
            typed.put("+odd@example.test", "2026-01-01 00:00:00");
            typed.forEach((email, created) -> jdbc.update("INSERT INTO accounts (id, email, password_hash, created_at) VALUES (?, ?, ?, ?)",
                    UUID.randomUUID().toString(), email, hash, created));
            jdbc.update("INSERT INTO accounts (id, display_name, phone, password_hash, created_at) VALUES (?, 'موظفة', '+963944000101', ?, NOW(6))",
                    UUID.randomUUID().toString(), hash);

            current.migrate();

            Map<String, Object> canonical = new java.util.HashMap<>();
            jdbc.query("SELECT email, email_canonical FROM accounts WHERE email IS NOT NULL",
                    rs -> { canonical.put(rs.getString(1), rs.getString(2)); });
            assertThat(canonical).hasSize(7).containsEntry("First.Last@Gmail.com", "firstlast@gmail.com")
                    .containsEntry("firstlast+x@gmail.com", null).containsEntry("Sam+Tag@Example.Test", "sam@example.test")
                    .containsEntry("sam@example.test", null).containsEntry("dotted.name@example.test", "dotted.name@example.test")
                    .containsEntry("someone@googlemail.com", "someone@gmail.com").containsEntry("+odd@example.test", "+odd@example.test");
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM accounts", Integer.class)).as("nobody is removed").isEqualTo(8);
            assertThat(jdbc.queryForObject("SELECT email_canonical FROM accounts WHERE phone IS NOT NULL", String.class))
                    .as("an account with no e-mail has none").isNull();
            assertThat(jdbc.queryForObject("SELECT expired_read_only_days FROM platform_settings", Integer.class)).isEqualTo(30);
            assertThatThrownBy(() -> jdbc.update("INSERT INTO accounts (id, email, email_canonical, password_hash, created_at) "
                    + "VALUES (?, 'another@example.test', 'sam@example.test', ?, NOW(6))", UUID.randomUUID().toString(), hash))
                    .as("the canonical e-mail is unique now").isInstanceOf(DataIntegrityViolationException.class);
        } finally {
            current.migrate();
        }
    }

    /** Rows as the application wrote them at V9, one in every table, in two clinics. */
    private static void insertVersionNineRows(JdbcTemplate jdbc, String hash) {
        jdbc.update("INSERT INTO doctors (id, email, password_hash, created_at) VALUES (?, 'before@example.test', ?, "
                + "'2026-01-02 03:04:05.123456'), (?, 'other-before@example.test', ?, '2026-02-03 04:05:06')",
                DOCTOR, hash, OTHER_DOCTOR, hash);
        jdbc.update("INSERT INTO clinics (id, doctor_id, name, timezone) VALUES (?, ?, 'عيادة قبل الترقية', 'Asia/Damascus'), "
                + "(?, ?, 'عيادة أخرى', 'Asia/Baghdad')", CLINIC, DOCTOR, OTHER_CLINIC, OTHER_DOCTOR);
        jdbc.update("INSERT INTO patients (id, clinic_id, name, phone, sex, birth_date, created_at) "
                + "VALUES (?, ?, 'مريضة قبل الترقية', '0944000111', 'FEMALE', '1990-01-15', NOW(6))", PATIENT, CLINIC);
        jdbc.update("INSERT INTO appointments (id, clinic_id, patient_id, arrival_at, status, reason, idempotency_key, "
                + "request_hash, created_at) VALUES (?, ?, ?, '2026-11-10 07:00:00', 'NO_SHOW', 'FILLING', ?, ?, NOW(6))",
                UUID.randomUUID().toString(), CLINIC, PATIENT, UUID.randomUUID().toString(), "a".repeat(64));
        jdbc.update("INSERT INTO patient_attachments (id, clinic_id, patient_id, filename, media_type, size_bytes, content, "
                + "created_at) VALUES (?, ?, ?, 'x.pdf', 'application/pdf', 5, '%PDF-', NOW(6))",
                UUID.randomUUID().toString(), CLINIC, PATIENT);
        jdbc.update("INSERT INTO dental_visits (id, clinic_id, patient_id, occurred_at, created_at, notes) "
                + "VALUES (?, ?, ?, '2026-11-10 08:00:00', NOW(6), 'فحص')", VISIT, CLINIC, PATIENT);
        jdbc.update("INSERT INTO dental_visit_procedures (visit_id, line_number, description, tooth_code) "
                + "VALUES (?, 0, 'حشوة', '46')", VISIT);
        jdbc.update("INSERT INTO patient_medical_histories (patient_id, clinic_id, conditions, reviewed_at, version) "
                + "VALUES (?, ?, '[\"DIABETES\"]', NOW(6), 1)", PATIENT, CLINIC);
        revision(jdbc, 1, DOCTOR);
        jdbc.update("INSERT INTO audit_events (id, clinic_id, actor_doctor_id, action, target_id, target_version, "
                + "occurred_at) VALUES (?, ?, ?, 'MEDICAL_HISTORY_SAVED', ?, 1, NOW(6))",
                UUID.randomUUID().toString(), CLINIC, DOCTOR, PATIENT);
        jdbc.update("INSERT INTO ledger_entries (id, clinic_id, patient_id, kind, amount, currency, entry_date, visit_id, "
                + "created_at, created_by) VALUES (?, ?, ?, 'CHARGE', 75.50, 'USD', '2026-11-10', ?, NOW(6), ?)",
                ENTRY, CLINIC, PATIENT, VISIT, DOCTOR);
    }

    private static void revision(JdbcTemplate jdbc, int version, String savedBy) {
        jdbc.update("INSERT INTO patient_medical_history_revisions (patient_id, version, clinic_id, conditions, saved_at, "
                + "saved_by) VALUES (?, ?, ?, '[]', NOW(6), ?)", PATIENT, version, CLINIC, savedBy);
    }

    private static void audit(JdbcTemplate jdbc, String actor) {
        jdbc.update("INSERT INTO audit_events (id, clinic_id, actor_account_id, action, target_id, target_version, "
                + "occurred_at) VALUES (?, ?, ?, 'PATIENT_UPDATED', ?, 1, NOW(6))",
                UUID.randomUUID().toString(), CLINIC, actor, PATIENT);
    }

    private static void ledger(JdbcTemplate jdbc, String createdBy) {
        jdbc.update("INSERT INTO ledger_entries (id, clinic_id, patient_id, kind, amount, currency, entry_date, created_at, "
                + "created_by) VALUES (?, ?, ?, 'PAYMENT', 10, 'USD', '2026-11-11', NOW(6), ?)",
                UUID.randomUUID().toString(), CLINIC, PATIENT, createdBy);
    }

    private static void clinic(JdbcTemplate jdbc, String id, String doctor) {
        jdbc.update("INSERT INTO clinics (id, doctor_id, name, timezone) VALUES (?, ?, 'عيادة ثانية', 'Asia/Damascus')",
                id, doctor);
    }

    private static void membership(JdbcTemplate jdbc, String clinic, String account, String role) {
        jdbc.update("INSERT INTO clinic_memberships (id, clinic_id, account_id, role, created_at) VALUES (?, ?, ?, ?, NOW(6))",
                UUID.randomUUID().toString(), clinic, account, role);
    }

    private static Map<String, Long> counts(JdbcTemplate jdbc, List<String> tables) {
        var counts = new java.util.TreeMap<String, Long>();
        tables.forEach(table -> counts.put(table, jdbc.queryForObject("SELECT COUNT(*) FROM " + table, Long.class)));
        return counts;
    }
}
