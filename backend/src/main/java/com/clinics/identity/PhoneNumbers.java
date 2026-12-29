package com.clinics.identity;

import com.google.i18n.phonenumbers.NumberParseException;
import com.google.i18n.phonenumbers.PhoneNumberUtil;
import com.google.i18n.phonenumbers.PhoneNumberUtil.PhoneNumberFormat;
import com.google.i18n.phonenumbers.PhoneNumberUtil.PhoneNumberType;
import java.util.Optional;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The one place a phone number is read (D60, D101). Mobile numbers of any country are accepted; landlines are
 * refused. A Syrian number (a 9 and eight digits) may be written {@code 0944000101}, {@code 944000101},
 * {@code +963944000101}, or {@code 00963944000101}, and an Iraqi one (a 7, one of 3 to 9, and eight more digits)
 * the same four ways with 964. Every other country needs its code, after a plus or a double zero, and is checked
 * by libphonenumber. Spaces, dashes, or dots may sit between the digits, in Western, Arabic-Indic, or Persian
 * digits. The result is the E.164 form, for example {@code +9639XXXXXXXX}.
 */
public final class PhoneNumbers {
    private static final Pattern SYRIAN = Pattern.compile("(?:[+]963|00963|0)?(9[0-9]{8})");
    private static final Pattern IRAQI = Pattern.compile("(?:[+]964|00964|0)?(7[3-9][0-9]{8})");
    /** Another country's number: its code and the rest, 7 to 15 digits in all. */
    private static final Pattern INTERNATIONAL = Pattern.compile("(?:[+]|00)([1-9][0-9]{6,14})");
    /** What people type between digits; the directional marks come with text pasted from right-to-left apps. */
    private static final Pattern SEPARATORS = Pattern.compile("[\\s\\-.\\u00A0\\u200E\\u200F\\u202A-\\u202C]");

    private PhoneNumbers() {}

    /** The normalised number, or empty when the text is not a mobile number. */
    public static Optional<String> normalise(String raw) {
        if (raw == null) return Optional.empty();
        String compact = SEPARATORS.matcher(Digits.western(raw)).replaceAll("");
        Matcher syrian = SYRIAN.matcher(compact);
        if (syrian.matches()) return Optional.of("+963" + syrian.group(1));
        Matcher iraqi = IRAQI.matcher(compact);
        if (iraqi.matches()) return Optional.of("+964" + iraqi.group(1));
        Matcher international = INTERNATIONAL.matcher(compact);
        if (!international.matches()) return Optional.empty();
        String digits = international.group(1);
        // The two countries above keep their own, stricter rule.
        if (digits.startsWith("963") || digits.startsWith("964")) return Optional.empty();
        PhoneNumberUtil numbers = PhoneNumberUtil.getInstance();
        try {
            var number = numbers.parse("+" + digits, null);
            if (!numbers.isValidNumber(number)) return Optional.empty();
            PhoneNumberType type = numbers.getNumberType(number);
            // Some countries, the United States among them, do not tell a mobile from a landline.
            if (type != PhoneNumberType.MOBILE && type != PhoneNumberType.FIXED_LINE_OR_MOBILE) return Optional.empty();
            return Optional.of(numbers.format(number, PhoneNumberFormat.E164));
        } catch (NumberParseException invalid) {
            return Optional.empty();
        }
    }
}
