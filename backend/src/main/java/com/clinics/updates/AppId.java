package com.clinics.updates;

import java.util.Locale;
import java.util.Optional;

/** The apps whose builds the owner controls. The doctors' app is the only one that asks today; the admin app may later. */
public enum AppId {
    DOCTOR, ADMIN;

    /** Case-insensitive; empty for anything else. */
    public static Optional<AppId> parse(String text) {
        if (text == null) return Optional.empty();
        try {
            return Optional.of(valueOf(text.strip().toUpperCase(Locale.ROOT)));
        } catch (IllegalArgumentException unknown) {
            return Optional.empty();
        }
    }
}
