package com.clinics.identity;

import java.util.Optional;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The one place a phone number is read (D60). Only Syrian mobile numbers are accepted: a 9 followed
 * by eight digits, written as {@code 0944000101}, {@code 944000101}, {@code +963944000101}, or
 * {@code 00963944000101}, with spaces, dashes, or dots between the digits and in Western, Arabic-Indic,
 * or Persian digits. The result is {@code +9639XXXXXXXX}. Landlines and other countries are refused.
 */
public final class PhoneNumbers {
    /** A Syrian mobile number: a 9 and eight more digits. */
    private static final String MOBILE = "(9[0-9]{8})";
    private static final Pattern FORMS = Pattern.compile(
            "[+]963" + MOBILE + "|00963" + MOBILE + "|0" + MOBILE + "|" + MOBILE);
    /** What people type between digits; the directional marks come with text pasted from right-to-left apps. */
    private static final Pattern SEPARATORS = Pattern.compile("[\\s\\-.\\u00A0\\u200E\\u200F\\u202A-\\u202C]");

    private PhoneNumbers() {}

    /** The normalised number, or empty when the text is not a Syrian mobile number. */
    public static Optional<String> normalise(String raw) {
        if (raw == null) return Optional.empty();
        String compact = SEPARATORS.matcher(Digits.western(raw)).replaceAll("");
        Matcher match = FORMS.matcher(compact);
        if (!match.matches()) return Optional.empty();
        for (int group = 1; group <= match.groupCount(); group++) {
            if (match.group(group) != null) return Optional.of("+963" + match.group(group));
        }
        return Optional.empty();
    }
}
