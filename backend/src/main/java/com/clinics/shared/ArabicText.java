package com.clinics.shared;

import java.util.List;
import java.util.regex.Pattern;

/**
 * Comparison helpers for names and phone numbers that were typed by hand or produced by
 * speech recognition. They only compare values; stored records are never rewritten.
 */
public final class ArabicText {
    // Harakat, superscript alef, Quranic annotation marks, and tatweel.
    private static final Pattern MARKS = Pattern.compile("[\\u0610-\\u061A\\u064B-\\u065F\\u0670\\u06D6-\\u06ED\\u0640]");
    private static final Pattern SPACES = Pattern.compile("\\s+");
    private static final Pattern NOT_WORDS = Pattern.compile("[^\\p{L}\\p{N}]+");

    private ArabicText() {}

    /** Removes diacritics and tatweel and collapses whitespace. */
    public static String clean(String value) {
        if (value == null) return "";
        return SPACES.matcher(MARKS.matcher(value).replaceAll("")).replaceAll(" ").strip();
    }

    /**
     * Maps letters that are written interchangeably (hamza carriers, taa marbuta, alef maksura)
     * to one form, so "فاطمة على" and "فاطمه علي" compare equal.
     */
    public static String foldName(String value) {
        String text = clean(value);
        StringBuilder folded = new StringBuilder(text.length());
        for (int index = 0; index < text.length(); index++) {
            char letter = text.charAt(index);
            folded.append(switch (letter) {
                case 'أ', 'إ', 'آ', 'ٱ' -> 'ا';
                case 'ة' -> 'ه';
                case 'ى', 'ئ' -> 'ي';
                case 'ؤ' -> 'و';
                default -> Character.toLowerCase(letter);
            });
        }
        return folded.toString();
    }

    /**
     * The folded words of a sentence, separated by single spaces: {@link #foldName} with every
     * run of punctuation or symbols turned into one space. For finding words in what was said.
     */
    public static String foldWords(String value) {
        return NOT_WORDS.matcher(foldName(value)).replaceAll(" ").strip();
    }

    /**
     * The words of a sentence as written, without diacritics, split where {@link #foldWords}
     * splits. Word {@code i} folds ({@link #foldName}) to word {@code i} of {@link #foldWords}, so
     * a caller can match on the folded words and still quote the spelling that was used.
     */
    public static List<String> words(String value) {
        String text = NOT_WORDS.matcher(clean(value)).replaceAll(" ").strip();
        return text.isEmpty() ? List.of() : List.of(text.split(" "));
    }

    /** ASCII digits only. Arabic-Indic and Extended Arabic-Indic digits are converted. */
    public static String digits(String value) {
        if (value == null) return "";
        StringBuilder digits = new StringBuilder();
        value.codePoints().forEach(point -> {
            int digit = Character.digit(point, 10);
            if (digit >= 0) digits.append((char) ('0' + digit));
        });
        return digits.toString();
    }

    /** Arabic-Indic form of ASCII digits, for matching numbers stored in either script. */
    public static String arabicIndic(String asciiDigits) {
        StringBuilder converted = new StringBuilder(asciiDigits.length());
        for (char digit : asciiDigits.toCharArray()) {
            converted.append(digit >= '0' && digit <= '9' ? (char) ('٠' + digit - '0') : digit);
        }
        return converted.toString();
    }

    /**
     * Compares phone numbers by digits. Numbers of seven or more digits compare by their last
     * nine digits, so a local 09.. number matches the same number written with +963.
     */
    public static boolean samePhone(String first, String second) {
        String a = digits(first);
        String b = digits(second);
        if (a.isEmpty() || b.isEmpty()) return false;
        if (a.length() < 7 || b.length() < 7) return a.equals(b);
        return tail(a, 9).equals(tail(b, 9));
    }

    private static String tail(String value, int length) {
        return value.length() <= length ? value : value.substring(value.length() - length);
    }
}
