package com.clinics.identity;

import java.util.Locale;
import java.util.Optional;

/**
 * What a person typed to sign in: an email (it contains an at sign: trimmed and lower-cased) or a
 * Syrian mobile number (normalised by {@link PhoneNumbers}). Text that is neither is {@link Kind#UNKNOWN}
 * and matches no account, exactly like a wrong credential. {@link #key} is what the sign-in counters
 * use, so the same person typing a phone in two spellings is counted once.
 */
final class SignInIdentifier {
    enum Kind { EMAIL, PHONE, UNKNOWN }

    record Parsed(Kind kind, String value) {}

    private SignInIdentifier() {}

    static Parsed parse(String raw) {
        String text = raw == null ? "" : raw.strip();
        if (text.indexOf('@') >= 0) return new Parsed(Kind.EMAIL, text.toLowerCase(Locale.ROOT));
        Optional<String> phone = PhoneNumbers.normalise(text);
        return phone.map(number -> new Parsed(Kind.PHONE, number)).orElseGet(() -> new Parsed(Kind.UNKNOWN, text));
    }

    /** The normalised identifier the sign-in counters are keyed by; unreadable text is keyed as typed. */
    static String key(String raw) {
        Parsed parsed = parse(raw);
        return parsed.kind() == Kind.UNKNOWN ? parsed.value().toLowerCase(Locale.ROOT) : parsed.value();
    }
}
