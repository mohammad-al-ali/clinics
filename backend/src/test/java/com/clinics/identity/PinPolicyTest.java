package com.clinics.identity;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Arrays;
import java.util.EnumSet;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import com.clinics.identity.PasswordPolicy.Reason;
import com.clinics.shared.ApiException;

/** The PIN rule of D60 as a table, and the permission templates. No database. */
class PinPolicyTest {
    /** The secretary's phone; the last eight digits of it, 44000101, are not an acceptable PIN. */
    private static final String PHONE = "+963944000101";

    @ParameterizedTest(name = "{0} -> {1}")
    @CsvSource(delimiter = '|', textBlock = """
            1234567 | PIN_FORMAT
            123456789 | PIN_FORMAT
            '' | PIN_FORMAT
            '        ' | PIN_FORMAT
            ' 7391 8264' | PIN_FORMAT
            7391826a | PIN_FORMAT
            7391-826 | PIN_FORMAT
            +7391826 | PIN_FORMAT
            ٧٣٩١٨٢٦ | PIN_FORMAT
            00000000 | PIN_OBVIOUS
            11111111 | PIN_OBVIOUS
            99999999 | PIN_OBVIOUS
            12345678 | PIN_OBVIOUS
            23456789 | PIN_OBVIOUS
            01234567 | PIN_OBVIOUS
            87654321 | PIN_OBVIOUS
            98765432 | PIN_OBVIOUS
            76543210 | PIN_OBVIOUS
            67890123 | PIN_OBVIOUS
            32109876 | PIN_OBVIOUS
            ١٢٣٤٥٦٧٨ | PIN_OBVIOUS
            ٨٨٨٨٨٨٨٨ | PIN_OBVIOUS
            44000101 | PIN_OBVIOUS
            ٤٤٠٠٠١٠١ | PIN_OBVIOUS
            """)
    void aPinThatBreaksARuleIsRefusedWithAGenericReason(String pin, Reason expected) {
        assertThat(PinPolicy.violation(pin, PHONE)).contains(expected);
        assertThatThrownBy(() -> PinPolicy.require(pin, PHONE)).isInstanceOfSatisfying(ApiException.class, error -> {
            assertThat(error.status().value()).isEqualTo(400);
            assertThat(error.code()).isEqualTo("WEAK_PASSWORD");
            assertThat(error.properties()).containsEntry("reason", expected.name());
            if (!pin.isBlank()) assertThat(error.getMessage()).doesNotContain(pin.strip());
        });
    }

    @ParameterizedTest(name = "{0} is accepted")
    @CsvSource({"73918264", "10293847", "12345679", "12341234", "13579246", "00000001", "٧٣٩١٨٢٦٤", "۷۳۹۱۸۲۶۴"})
    void anyOtherEightDigitsAreAccepted(String pin) {
        assertThat(PinPolicy.violation(pin, PHONE)).isEqualTo(Optional.empty());
        PinPolicy.require(pin, PHONE);
        assertThat(PinPolicy.normalise(pin)).matches("[0-9]{8}");
    }

    @Test
    void thePhoneRuleNeedsAPhoneAndAnAccountWithoutOneOnlyGetsTheOtherRules() {
        assertThat(PinPolicy.violation("44000101", null)).isEmpty();
        assertThat(PinPolicy.violation("44000101", "+963933123456")).isEmpty();
        assertThat(PinPolicy.violation("33123456", "+963933123456")).contains(Reason.PIN_OBVIOUS);
    }

    @Test
    void theSecretaryPresetIsTheSecretaryTemplateAndNoTemplateGrantsStaffManagement() {
        assertThat(Role.SECRETARY.preset()).isSameAs(PermissionTemplate.SECRETARY.permissions());
        for (PermissionTemplate template : PermissionTemplate.values()) {
            assertThat(template.permissions()).as(template.id()).isNotEmpty().doesNotContain(Permission.STAFF_MANAGE);
            assertThat(template.label()).isNotBlank();
            assertThat(template.description()).isNotBlank();
            assertThat(PermissionTemplate.find(template.id())).contains(template);
        }
        assertThat(PermissionTemplate.find("secretary")).isEmpty();
        assertThat(PermissionTemplate.find("DOCTOR")).isEmpty();
        assertThat(Arrays.stream(PermissionTemplate.values()).map(PermissionTemplate::id))
                .containsExactly("SECRETARY", "NURSE", "ACCOUNTANT");
        assertThat(PermissionTemplate.NURSE.permissions()).isEqualTo(EnumSet.of(Permission.PATIENTS_READ,
                Permission.APPOINTMENTS_READ, Permission.MEDICAL_READ, Permission.MEDICAL_WRITE, Permission.VISITS_READ,
                Permission.VISITS_WRITE, Permission.PRESCRIPTIONS_READ, Permission.FILES_READ, Permission.FILES_WRITE,
                Permission.ASSISTANT_USE));
        assertThat(PermissionTemplate.ACCOUNTANT.permissions()).isEqualTo(EnumSet.of(Permission.PATIENTS_READ,
                Permission.APPOINTMENTS_READ, Permission.FINANCE_READ, Permission.FINANCE_WRITE,
                Permission.STATISTICS_READ));
        assertThatThrownBy(() -> PermissionTemplate.SECRETARY.permissions().add(Permission.FINANCE_READ))
                .isInstanceOf(UnsupportedOperationException.class);
    }
}
