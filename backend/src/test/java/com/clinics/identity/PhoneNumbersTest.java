package com.clinics.identity;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.Optional;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.NullAndEmptySource;
import org.junit.jupiter.params.provider.ValueSource;

/** The table of phone spellings D60 accepts and refuses. No database. */
class PhoneNumbersTest {
    @ParameterizedTest(name = "{0} is read as +963944000101")
    @ValueSource(strings = {
            "0944000101", "944000101", "+963944000101", "00963944000101",
            "  0944000101  ", "0944 000 101", "0944-000-101", "+963 944 000 101", "+963-944-000-101",
            "00963 944 000 101", "094.400.0101",
            "٠٩٤٤٠٠٠١٠١", "٩٤٤٠٠٠١٠١", "+٩٦٣٩٤٤٠٠٠١٠١", "٠٠٩٦٣٩٤٤٠٠٠١٠١",
            "۰۹۴۴۰۰۰۱۰۱", "۹۴۴۰۰۰۱۰۱", "+۹۶۳۹۴۴۰۰۰۱۰۱",
            "٠٩٤٤ ٠٠٠ ١٠١", "0٩44٠00101", "‎+963 944 000 101"})
    void everySpellingOfTheSameMobileNumberNormalisesToOneForm(String raw) {
        assertThat(PhoneNumbers.normalise(raw)).contains("+963944000101");
    }

    @ParameterizedTest(name = "{0} is read as {1}")
    @CsvSource({"0933123456,+963933123456", "955123456,+963955123456", "+963999999999,+963999999999",
            "00963911000000,+963911000000"})
    void otherMobileNumbersKeepTheirDigits(String raw, String expected) {
        assertThat(PhoneNumbers.normalise(raw)).contains(expected);
    }

    @ParameterizedTest(name = "Iraqi {0} is read as {1}")
    @CsvSource({"07701234567,+9647701234567", "7501234567,+9647501234567", "+9647801234567,+9647801234567",
            "009647901234567,+9647901234567"})
    void iraqiMobileNumbersAreRead(String raw, String expected) {
        assertThat(PhoneNumbers.normalise(raw)).contains(expected);
    }

    @ParameterizedTest(name = "another country's mobile {0} is read as {1}")
    @CsvSource({"+966512345678,+966512345678", "+90 532 123 45 67,+905321234567", "00905321234567,+905321234567",
            "+12025550123,+12025550123", "+44 7911 123456,+447911123456", "٠٠٢٠١٠٠١٢٣٤٥٦٧,+201001234567"})
    void mobileNumbersOfOtherCountriesAreRead(String raw, String expected) {
        assertThat(PhoneNumbers.normalise(raw)).contains(expected);
    }

    @ParameterizedTest(name = "[{0}] is refused")
    @NullAndEmptySource
    @ValueSource(strings = {
            " ", "abc", "09440001", "09440001011", "94400010", "9440001011",
            // A landline (Damascus 011), and numbers that do not start with a 9 after the country code.
            "0112345678", "112345678", "+963112345678", "00963112345678",
            // Another country without its code, another country's landline, and a number too short for its country.
            "5321234567", "+33142685300", "+966112345678", "0033142685300", "+94400010",
            // The country code without a plus, or with the national zero kept after it.
            "963944000101", "+9630944000101", "0963944000101",
            // Extra text, a second number, and an email.
            "0944000101x", "0944000101 0944000102", "a@b.c", "+963+944000101", "++963944000101", "0094400010"})
    void anythingElseIsRefused(String raw) {
        assertThat(PhoneNumbers.normalise(raw)).isEqualTo(Optional.empty());
    }

    @ParameterizedTest(name = "[{0}] is an email or a phone as typed")
    @CsvSource(delimiter = '|', value = {
            "  Doctor@Example.TEST |EMAIL|doctor@example.test",
            "0944 000 101|PHONE|+963944000101",
            "٠٩٤٤٠٠٠١٠١|PHONE|+963944000101",
            "+963 944 000 101|PHONE|+963944000101",
            "not a phone|UNKNOWN|not a phone",
            "0112345678|UNKNOWN|0112345678"})
    void theSignInIdentifierIsAnEmailAnUnreadableTextOrANormalisedPhone(String raw, String kind, String value) {
        SignInIdentifier.Parsed parsed = SignInIdentifier.parse(raw);
        assertThat(parsed.kind().name()).isEqualTo(kind);
        assertThat(parsed.value()).isEqualTo(value);
        assertThat(SignInIdentifier.key(raw)).isEqualTo(value);
    }
}
