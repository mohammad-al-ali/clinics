package com.clinics.identity;

/** Turns Arabic-Indic and Persian digits into Western ones, so a phone or a PIN is read the same in any script. */
final class Digits {
    private static final int ARABIC_INDIC_ZERO = 0x0660;
    private static final int PERSIAN_ZERO = 0x06F0;

    private Digits() {}

    /** Every Arabic-Indic (U+0660 to U+0669) and Persian (U+06F0 to U+06F9) digit becomes 0 to 9; nothing else changes. */
    static String western(String text) {
        if (text == null) return "";
        var out = new StringBuilder(text.length());
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (c >= ARABIC_INDIC_ZERO && c < ARABIC_INDIC_ZERO + 10) out.append((char) ('0' + (c - ARABIC_INDIC_ZERO)));
            else if (c >= PERSIAN_ZERO && c < PERSIAN_ZERO + 10) out.append((char) ('0' + (c - PERSIAN_ZERO)));
            else out.append(c);
        }
        return out.toString();
    }
}
