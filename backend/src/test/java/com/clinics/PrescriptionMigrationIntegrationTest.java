package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.datasource.DriverManagerDataSource;

/**
 * V30 (prescriptions) applied to a database that already has V28 with a clinic, a patient, and a visit: nothing that
 * was there is changed, and the new tables hold the rules the application relies on (a number once per clinic, the
 * status and cancellation checks, rows that go with their patient, a visit that only loses the link).
 *
 * <p>It rebuilds the schema, so it runs without a Spring context and refuses any database that is not a disposable
 * {@code clinics_test_*} one before it changes anything.
 */
class PrescriptionMigrationIntegrationTest {
    private static final String PASSWORD_HASH = "$2a$04$abcdefghijklmnopqrstuuabcdefghijklmnopqrstuvwxyz01234";

    @Test
    void theMigrationAppliesOverVersion28KeepsItsRowsAndEnforcesTheNumberAndCancellationRules() {
        String url = System.getenv("DB_URL");
        assertThat(url).as("DB_URL must name a disposable test database").isNotNull().contains("/clinics_test_");
        DataSource source = new DriverManagerDataSource(url, System.getenv("DB_USERNAME"), System.getenv("DB_PASSWORD"));
        JdbcTemplate jdbc = new JdbcTemplate(source);
        assertThat(jdbc.queryForObject("SELECT DATABASE()", String.class))
                .as("Tests must never rebuild an application database").startsWith("clinics_test_");

        Flyway current = Flyway.configure().dataSource(source).locations("classpath:db/migration").load();
        try {
            Flyway base = Flyway.configure().dataSource(source).locations("classpath:db/migration").target("28")
                    .cleanDisabled(false).load();
            base.clean();
            base.migrate();
            assertThat(jdbc.queryForObject("SELECT MAX(CAST(version AS UNSIGNED)) FROM flyway_schema_history", Integer.class))
                    .isEqualTo(28);
            assertThat(tableCount(jdbc, "prescriptions")).isZero();

            String account = UUID.randomUUID().toString();
            String otherAccount = UUID.randomUUID().toString();
            String clinic = UUID.randomUUID().toString();
            String otherClinic = UUID.randomUUID().toString();
            String patient = UUID.randomUUID().toString();
            String visit = UUID.randomUUID().toString();
            jdbc.update("INSERT INTO accounts (id, email, password_hash, created_at) VALUES (?, 'before@example.test', ?, NOW(6)), "
                    + "(?, 'other@example.test', ?, NOW(6))", account, PASSWORD_HASH, otherAccount, PASSWORD_HASH);
            jdbc.update("INSERT INTO clinics (id, doctor_id, name, timezone) VALUES (?, ?, 'عيادة', 'Asia/Damascus'), "
                    + "(?, ?, 'عيادة أخرى', 'Asia/Damascus')", clinic, account, otherClinic, otherAccount);
            jdbc.update("INSERT INTO patients (id, clinic_id, name, phone, created_at) VALUES (?, ?, 'مريضة', '0944000111', NOW(6))",
                    patient, clinic);
            jdbc.update("INSERT INTO dental_visits (id, clinic_id, patient_id, occurred_at, created_at, notes) "
                    + "VALUES (?, ?, ?, '2026-11-10 08:00:00', NOW(6), 'فحص')", visit, clinic, patient);

            current.migrate();

            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM flyway_schema_history WHERE version = '30' AND success = 1",
                    Integer.class)).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM patients", Integer.class)).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM dental_visits", Integer.class)).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM clinics", Integer.class)).isEqualTo(2);
            assertThat(tableCount(jdbc, "prescriptions")).isEqualTo(1);
            assertThat(tableCount(jdbc, "prescription_lines")).isEqualTo(1);
            assertThat(tableCount(jdbc, "prescription_counters")).isEqualTo(1);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM prescriptions", Integer.class)).as("nothing is invented").isZero();

            String first = UUID.randomUUID().toString();
            issued(jdbc, first, clinic, patient, visit, 1, account);
            jdbc.update("INSERT INTO prescription_lines (prescription_id, line_number, clinic_id, medicine) VALUES (?, 0, ?, 'Amoxicillin')",
                    first, clinic);

            // A number belongs to one prescription of a clinic, and another clinic has its own.
            assertThatThrownBy(() -> issued(jdbc, UUID.randomUUID().toString(), clinic, patient, null, 1, account))
                    .as("a number is used once per clinic").isInstanceOf(DataIntegrityViolationException.class);
            String otherPatient = UUID.randomUUID().toString();
            jdbc.update("INSERT INTO patients (id, clinic_id, name, phone, created_at) VALUES (?, ?, 'مريض', '0944000112', NOW(6))",
                    otherPatient, otherClinic);
            issued(jdbc, UUID.randomUUID().toString(), otherClinic, otherPatient, null, 1, otherAccount);
            // A prescription of one clinic cannot name another clinic's patient, nor a line another clinic's prescription.
            assertThatThrownBy(() -> issued(jdbc, UUID.randomUUID().toString(), clinic, otherPatient, null, 2, account))
                    .isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> jdbc.update("INSERT INTO prescription_lines (prescription_id, line_number, clinic_id, "
                    + "medicine) VALUES (?, 1, ?, 'x')", first, otherClinic)).isInstanceOf(DataIntegrityViolationException.class);
            assertThatThrownBy(() -> issued(jdbc, UUID.randomUUID().toString(), clinic, patient, null, 3, UUID.randomUUID().toString()))
                    .as("the issuing account exists").isInstanceOf(DataIntegrityViolationException.class);

            // Status and cancellation fields agree.
            assertThatThrownBy(() -> jdbc.update("UPDATE prescriptions SET status = 'DELETED' WHERE id = ?", first))
                    .isInstanceOf(org.springframework.dao.DataAccessException.class);
            assertThatThrownBy(() -> jdbc.update("UPDATE prescriptions SET status = 'CANCELLED' WHERE id = ?", first))
                    .as("a cancellation needs its time, account, and reason")
                    .isInstanceOf(org.springframework.dao.DataAccessException.class).hasMessageContaining("ck_prescription_cancelled");
            assertThatThrownBy(() -> jdbc.update("UPDATE prescriptions SET cancel_reason = 'x' WHERE id = ?", first))
                    .as("an issued prescription carries no cancellation")
                    .isInstanceOf(org.springframework.dao.DataAccessException.class).hasMessageContaining("ck_prescription_cancelled");
            jdbc.update("UPDATE prescriptions SET status = 'CANCELLED', cancelled_at = NOW(6), cancelled_by = ?, "
                    + "cancel_reason = 'خطأ' WHERE id = ?", account, first);

            // The visit only loses the link; the patient takes the prescription and its lines with it.
            jdbc.update("DELETE FROM dental_visits WHERE id = ?", visit);
            assertThat(jdbc.queryForObject("SELECT visit_id FROM prescriptions WHERE id = ?", String.class, first)).isNull();
            jdbc.update("DELETE FROM patients WHERE id = ?", patient);
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM prescriptions WHERE clinic_id = ?", Integer.class, clinic)).isZero();
            assertThat(jdbc.queryForObject("SELECT COUNT(*) FROM prescription_lines", Integer.class)).isZero();
        } finally {
            // Whatever happened, leave the current schema for the classes that run after this one.
            current.migrate();
        }
    }

    private static int tableCount(JdbcTemplate jdbc, String table) {
        return jdbc.queryForObject("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = DATABASE() "
                + "AND table_name = ?", Integer.class, table);
    }

    private static void issued(JdbcTemplate jdbc, String id, String clinic, String patient, String visit, long number,
            String account) {
        jdbc.update("INSERT INTO prescriptions (id, clinic_id, patient_id, visit_id, number, status, issued_at, issued_by, "
                + "warning_count) VALUES (?, ?, ?, ?, ?, 'ISSUED', NOW(6), ?, 0)", id, clinic, patient, visit, number, account);
    }
}
