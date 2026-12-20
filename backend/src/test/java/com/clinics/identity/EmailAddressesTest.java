package com.clinics.identity;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

/** The identity rule behind "one person, one trial". Migration V26 backfills with the same rules in SQL. */
class EmailAddressesTest {
    @ParameterizedTest(name = "{0} is {1}")
    @CsvSource({
            "Dr.Sam@Gmail.com,                 drsam@gmail.com",
            "dr.sam+trial@gmail.com,           drsam@gmail.com",
            "d.r.s.a.m+a+b@googlemail.com,     drsam@gmail.com",
            "owner+clinic@example.test,        owner@example.test",
            "own.er+x@Example.Test,            own.er@example.test",
            "plain@example.test,               plain@example.test",
            "+tag@example.test,                +tag@example.test",
            "a.b@yahoo.com,                    a.b@yahoo.com",
            "'  Spaced@Gmail.com  ',           spaced@gmail.com"})
    void canonicalFormOfAnAddress(String typed, String canonical) {
        assertThat(EmailAddresses.canonical(typed)).isEqualTo(canonical);
    }

    @ParameterizedTest
    @CsvSource({"nobody", "@gmail.com"})
    void textThatIsNotAnAddressIsOnlyLowerCased(String text) {
        assertThat(EmailAddresses.canonical(text)).isEqualTo(text);
    }
}
