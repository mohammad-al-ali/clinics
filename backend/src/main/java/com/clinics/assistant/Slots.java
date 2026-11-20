package com.clinics.assistant;

import java.time.LocalDate;
import java.time.LocalTime;
import java.time.format.DateTimeParseException;
import java.util.Locale;
import java.util.Optional;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import com.clinics.shared.ArabicText;
import tools.jackson.databind.JsonNode;

/**
 * Reads model arguments defensively. A value of the wrong type or format counts as not said,
 * so the field opens empty for the doctor instead of failing the request.
 */
public final class Slots {
    private static final Pattern TIME = Pattern.compile("(\\d{1,2}):(\\d{2})(?::\\d{2})?");

    private Slots() {}

    public static boolean present(JsonNode arguments, String name) {
        JsonNode value = arguments.get(name);
        return value != null && !value.isNull() && !(value.isString() && value.stringValue().isBlank());
    }

    public static Optional<String> text(JsonNode arguments, String name, int maxCodePoints) {
        JsonNode value = arguments.get(name);
        if (value == null || !value.isString()) return Optional.empty();
        String text = ArabicText.clean(value.stringValue());
        if (text.isEmpty() || text.codePointCount(0, text.length()) > maxCodePoints) return Optional.empty();
        return Optional.of(text);
    }

    /** Text for display: whitespace collapsed, diacritics kept, cut to the limit. */
    public static String display(JsonNode arguments, String name, int maxCodePoints) {
        JsonNode value = arguments == null ? null : arguments.get(name);
        if (value == null || !value.isString()) return "";
        String text = value.stringValue().strip().replaceAll("\\s+", " ");
        return text.codePointCount(0, text.length()) <= maxCodePoints ? text
                : text.substring(0, text.offsetByCodePoints(0, maxCodePoints));
    }

    /** Free text as said (diacritics kept, spaces collapsed), or empty when blank or longer than the limit. */
    public static Optional<String> freeText(JsonNode arguments, String name, int maxCodePoints) {
        JsonNode value = arguments == null ? null : arguments.get(name);
        if (value == null || !value.isString()) return Optional.empty();
        String text = value.stringValue().strip().replaceAll("\\s+", " ");
        if (text.isEmpty() || text.codePointCount(0, text.length()) > maxCodePoints) return Optional.empty();
        return Optional.of(text);
    }

    /**
     * A positive amount of at most 12 digits and 2 decimals, as text («50000.00»), from a string or a
     * number the model wrote. Arabic-Indic digits and thousands separators are accepted. Never rounds.
     */
    public static Optional<String> amount(JsonNode arguments, String name) {
        JsonNode value = arguments == null ? null : arguments.get(name);
        if (value == null || !(value.isString() || value.isNumber())) return Optional.empty();
        var text = new StringBuilder();
        for (char character : value.asString("").strip().toCharArray()) {
            int digit = Character.digit(character, 10);
            if (digit >= 0) text.append((char) ('0' + digit));
            else if (character == '.' || character == '\u066B') text.append('.');
            else if (character != ',' && character != '\u066C' && character != ' ') return Optional.empty();
        }
        var match = java.util.regex.Pattern.compile("^(\\d{1,12})(?:\\.(\\d{1,2}))?$").matcher(text);
        if (!match.matches()) return Optional.empty();
        var amount = new java.math.BigDecimal(match.group(1) + (match.group(2) == null ? "" : "." + match.group(2)));
        if (amount.signum() <= 0) return Optional.empty();
        return Optional.of(amount.setScale(2).toPlainString());
    }

    /** Digits only, with a leading + when it was said; 7 to 15 digits. */
    public static Optional<String> phone(JsonNode arguments, String name) {
        return text(arguments, name, 40).flatMap(value -> {
            String digits = ArabicText.digits(value);
            if (digits.length() < 7 || digits.length() > 15) return Optional.empty();
            return Optional.of(value.startsWith("+") ? "+" + digits : digits);
        });
    }

    public static Optional<LocalDate> date(JsonNode arguments, String name) {
        return text(arguments, name, 10).flatMap(value -> {
            try {
                LocalDate date = LocalDate.parse(value);
                return date.getYear() < 1001 || date.getYear() > 9998 ? Optional.empty() : Optional.of(date);
            } catch (DateTimeParseException error) {
                return Optional.empty();
            }
        });
    }

    public static Optional<LocalTime> time(JsonNode arguments, String name) {
        return text(arguments, name, 8).flatMap(value -> {
            Matcher matcher = TIME.matcher(value);
            if (!matcher.matches()) return Optional.empty();
            int hour = Integer.parseInt(matcher.group(1));
            int minute = Integer.parseInt(matcher.group(2));
            return hour > 23 || minute > 59 ? Optional.empty() : Optional.of(LocalTime.of(hour, minute));
        });
    }

    /** A whole number in {@code [min, max]}, given as a number or as digits in either script. */
    public static Optional<Integer> integer(JsonNode arguments, String name, int min, int max) {
        JsonNode value = arguments == null ? null : arguments.get(name);
        if (value == null || value.isNull()) return Optional.empty();
        Integer number = null;
        if (value.isIntegralNumber()) {
            number = value.intValue();
        } else if (value.isString()) {
            String digits = ArabicText.digits(value.stringValue());
            if (!digits.isEmpty() && digits.length() <= 4 && digits.length() == value.stringValue().strip().length()) {
                number = Integer.parseInt(digits);
            }
        }
        return number == null || number < min || number > max ? Optional.empty() : Optional.of(number);
    }

    /** The strings of an array argument, trimmed, at most {@code limit}; anything else counts as not said. */
    public static java.util.List<String> list(JsonNode arguments, String name, int limit) {
        JsonNode value = arguments == null ? null : arguments.get(name);
        if (value == null || !value.isArray()) return java.util.List.of();
        var items = new java.util.ArrayList<String>();
        for (JsonNode item : value) {
            if (items.size() == limit) break;
            if (item.isString() && !item.stringValue().isBlank()) items.add(item.stringValue().strip());
        }
        return items;
    }

    /** An enum constant named exactly, ignoring case and surrounding spaces. */
    public static <E extends Enum<E>> Optional<E> enumValue(JsonNode arguments, String name, Class<E> type) {
        JsonNode value = arguments == null ? null : arguments.get(name);
        if (value == null || !value.isString()) return Optional.empty();
        try {
            return Optional.of(Enum.valueOf(type, value.stringValue().strip().toUpperCase(Locale.ROOT)));
        } catch (IllegalArgumentException error) {
            return Optional.empty();
        }
    }

    public static boolean flag(JsonNode arguments, String name) {
        JsonNode value = arguments.get(name);
        return value != null && value.isBoolean() && value.booleanValue();
    }

    /**
     * Proposed clinic default for an hour said without a part of day: 1 to 6 means afternoon,
     * other hours are kept. The draft marks the time as assumed so the doctor checks it.
     */
    public static LocalTime assumePeriod(LocalTime time) {
        int hour = time.getHour();
        return hour >= 1 && hour <= 6 ? time.plusHours(12) : time;
    }
}
