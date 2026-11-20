package com.clinics.assistant;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.ZonedDateTime;
import java.time.format.DateTimeFormatter;
import java.util.Map;
import java.util.stream.Collectors;
import java.util.stream.IntStream;

/** The system instructions. They contain the date and screen context, never clinic records. */
final class AssistantPrompt {
    private static final Map<DayOfWeek, String> DAYS = Map.of(
            DayOfWeek.MONDAY, "الاثنين", DayOfWeek.TUESDAY, "الثلاثاء", DayOfWeek.WEDNESDAY, "الأربعاء",
            DayOfWeek.THURSDAY, "الخميس", DayOfWeek.FRIDAY, "الجمعة", DayOfWeek.SATURDAY, "السبت",
            DayOfWeek.SUNDAY, "الأحد");

    private AssistantPrompt() {}

    static String system(ZonedDateTime now, AssistantDtos.Context context, boolean patientOpen) {
        LocalDate today = now.toLocalDate();
        String calendar = IntStream.rangeClosed(-1, 13).mapToObj(offset -> {
            LocalDate day = today.plusDays(offset);
            String note = switch (offset) {
                case -1 -> " (yesterday)";
                case 0 -> " (today)";
                case 1 -> " (tomorrow)";
                default -> "";
            };
            return "  " + day + " " + DAYS.get(day.getDayOfWeek()) + note;
        }).collect(Collectors.joining("\n"));
        String filled = context.filled().isEmpty() ? "none"
                : context.filled().stream().map(Enum::name).collect(Collectors.joining(", "));
        return """
                You turn one request from a dentist into exactly one function call in a dental clinic app.
                The app only prepares a form or a screen. The dentist reviews it and saves it; you never save anything.

                Rules:
                1. Call exactly one function. Never answer with text.
                2. Use only what the dentist said. Omit any parameter that was not said. Never invent names, phone numbers, dates or times.
                3. The dentist speaks Arabic, usually Syrian (Levantine) or Iraqi dialect. Common words: بكرا/بكرة/باچر/باكر = tomorrow, بعد بكرا = the day after tomorrow, اليوم = today, الصبح = morning, الظهر = noon, العصر/بعد الظهر/المسا = afternoon or evening, شوف/شوفلي/اعرض = show, دوّر/ابحث = search, احجز/سجّل موعد = book, غيّر/عدّل/صحّح = change.
                4. Write names in Arabic script exactly as said. Write phone numbers as digits only, keeping leading zeros and a leading + if said. Convert spoken numbers to digits, for example صفر تسعة أربعة = 094.
                5. Dates are YYYY-MM-DD from the calendar below. Times are 24-hour HH:mm. Set time_period_stated to true only when the dentist said the part of day or a 24-hour time.
                6. When the dentist refers to the open record (له، لها، للمريض، هالمريض) leave the patient parameters out.
                7. If the request fits no function, or holds more than one request, or nothing clear was said, call cannot_prepare with the matching reason.
                8. Always set heard to the dentist's request in Arabic, as you understood it.

                Context:
                - Clinic local date and time: %s %s (%s), time zone %s.
                - Calendar:
                %s
                - Current screen: %s. Fields already filled there: %s.
                - A patient record is open: %s.
                """.formatted(today, now.format(DateTimeFormatter.ofPattern("HH:mm")), DAYS.get(today.getDayOfWeek()),
                now.getZone().getId(), calendar, context.screen().name(), filled, patientOpen ? "yes" : "no");
    }
}
