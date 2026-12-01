package com.clinics.identity;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import com.clinics.identity.PasswordPolicy.Reason;
import com.clinics.shared.ApiException;

/** The password rules as a table: one row per rule, plus what passes. No database. */
class PasswordPolicyTest {
    private static final String EMAIL = "Zebrafish.Local@Example.Test";

    @ParameterizedTest(name = "{0} -> {1}")
    @CsvSource(delimiter = '|', textBlock = """
            short-pw-1 | TOO_SHORT
            11-chars-ab | TOO_SHORT
            '            ' | TOO_SHORT
            password1234 | TOO_COMMON
            PASSWORD1234 | TOO_COMMON
            1Q2W3E4R5T6Y | TOO_COMMON
            123456789012 | TOO_COMMON
            ١٢٣٤٥٦٧٨٩٠١٢ | TOO_COMMON
            zzzzzzzzzzzzzzzz | TOO_COMMON
            zebrafish.local@example.test | SAME_AS_EMAIL
            ZEBRAFISH.LOCAL@EXAMPLE.TEST | SAME_AS_EMAIL
            Zebrafish.Local | SAME_AS_EMAIL
            """)
    void eachRuleIsRefusedWithItsOwnGenericReason(String password, Reason expected) {
        assertThat(PasswordPolicy.violation(EMAIL, password)).contains(expected);
        assertThatThrownBy(() -> PasswordPolicy.require(EMAIL, password))
                .isInstanceOfSatisfying(ApiException.class, error -> {
                    assertThat(error.status().value()).isEqualTo(400);
                    assertThat(error.code()).isEqualTo("WEAK_PASSWORD");
                    assertThat(error.properties()).containsEntry("reason", expected.name());
                    // The refusal never repeats the password.
                    if (!password.isBlank()) assertThat(error.getMessage() + error.properties()).doesNotContain(password.strip());
                });
    }

    @ParameterizedTest
    @CsvSource(delimiter = '|', textBlock = """
            Synthetic-test-only-123!
            correct horse battery staple
            zebrafish-local-2026
            Zebrafish.Local.Extra
            كلمة سر طويلة وغير شائعة 77
            """)
    void otherPasswordsPass(String password) {
        assertThat(PasswordPolicy.violation(EMAIL, password)).isEqualTo(Optional.empty());
        PasswordPolicy.require(EMAIL, password);
    }

    @Test
    void aPasswordOverSeventyTwoBytesIsAValidationErrorNotAWeakOne() {
        String arabic = "كلمة".repeat(10); // 40 characters, 80 UTF-8 bytes
        assertThat(PasswordPolicy.violation(EMAIL, arabic)).isEmpty();
        assertThatThrownBy(() -> PasswordPolicy.require(EMAIL, arabic))
                .isInstanceOfSatisfying(ApiException.class, error -> assertThat(error.code()).isEqualTo("VALIDATION_FAILED"));
    }

    @Test
    void aMissingPasswordIsTooShort() {
        assertThat(PasswordPolicy.violation(EMAIL, null)).contains(Reason.TOO_SHORT);
    }
}
