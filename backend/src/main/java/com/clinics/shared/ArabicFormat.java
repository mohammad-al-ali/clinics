package com.clinics.shared;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.temporal.ChronoUnit;
import java.util.Map;

/**
 * Arabic wording for dates and counts in text the server writes, such as assistant answers.
 * Months use the names common in Syria and Iraq. Digits stay Western, as in the app.
 */
public final class ArabicFormat {
    private static final String[] MONTHS = {"كانون الثاني", "شباط", "آذار", "نيسان", "أيار", "حزيران", "تموز",
            "آب", "أيلول", "تشرين الأول", "تشرين الثاني", "كانون الأول"};
    private static final Map<DayOfWeek, String> DAYS = Map.of(
            DayOfWeek.MONDAY, "الاثنين", DayOfWeek.TUESDAY, "الثلاثاء", DayOfWeek.WEDNESDAY, "الأربعاء",
            DayOfWeek.THURSDAY, "الخميس", DayOfWeek.FRIDAY, "الجمعة", DayOfWeek.SATURDAY, "السبت",
            DayOfWeek.SUNDAY, "الأحد");

    /** Forms of a counted noun: 1, 2, 3 to 10, 11 to 99, and round hundreds. */
    public record Noun(String one, String two, String few, String many, String hundred) {}

    public static final Noun APPOINTMENTS = new Noun("موعد واحد", "موعدان", "مواعيد", "موعدًا", "موعد");
    public static final Noun VISITS = new Noun("مراجعة واحدة", "مراجعتان", "مراجعات", "مراجعة", "مراجعة");
    public static final Noun PATIENTS = new Noun("مريض واحد", "مريضان", "مرضى", "مريضًا", "مريض");
    public static final Noun DAYS_NOUN = new Noun("يوم واحد", "يومان", "أيام", "يومًا", "يوم");

    private ArabicFormat() {}

    public static String weekday(DayOfWeek day) {
        return DAYS.get(day);
    }

    /** «الخميس 21 تشرين الثاني», with the year when it differs from today's. */
    public static String date(LocalDate date, LocalDate today) {
        String text = weekday(date.getDayOfWeek()) + " " + date.getDayOfMonth() + " " + MONTHS[date.getMonthValue() - 1];
        return date.getYear() == today.getYear() ? text : text + " " + date.getYear();
    }

    /** «1:30 مساءً»: a twelve-hour clock, as everywhere in the app (D76). */
    public static String time(LocalTime time) {
        int hour = time.getHour() % 12 == 0 ? 12 : time.getHour() % 12;
        String minute = (time.getMinute() < 10 ? "0" : "") + time.getMinute();
        return hour + ":" + minute + (time.getHour() < 12 ? " صباحًا" : " مساءً");
    }

    /** «اليوم», «غدًا», «أمس», or the date, for use inside a sentence. */
    public static String day(LocalDate date, LocalDate today) {
        long offset = ChronoUnit.DAYS.between(today, date);
        if (offset == 0) return "اليوم";
        if (offset == 1) return "غدًا";
        if (offset == -1) return "أمس";
        return date(date, today);
    }

    /** «اليوم», «الغد», «الأمس», or the date, after a noun such as «مواعيد». */
    public static String dayAfterNoun(LocalDate date, LocalDate today) {
        long offset = ChronoUnit.DAYS.between(today, date);
        if (offset == 0) return "اليوم";
        if (offset == 1) return "الغد";
        if (offset == -1) return "الأمس";
        return date(date, today);
    }

    /** «اليوم», «أمس», «قبل يومين», «قبل 17 يومًا», and the same for future days. */
    public static String relative(LocalDate date, LocalDate today) {
        long offset = ChronoUnit.DAYS.between(today, date);
        if (offset == 0) return "اليوم";
        if (offset == -1) return "أمس";
        if (offset == 1) return "غدًا";
        long days = Math.abs(offset);
        String amount = days == 2 ? "يومين" : count(days, DAYS_NOUN);
        return (offset < 0 ? "قبل " : "بعد ") + amount;
    }

    /** «لا مواعيد», «موعد واحد», «موعدان», «5 مواعيد», «12 موعدًا», «100 موعد». */
    public static String count(long number, Noun noun) {
        if (number <= 0) return "لا " + noun.few();
        if (number == 1) return noun.one();
        if (number == 2) return noun.two();
        long lastTwo = number % 100;
        if (lastTwo >= 3 && lastTwo <= 10) return number + " " + noun.few();
        if (lastTwo >= 11) return number + " " + noun.many();
        return number + " " + (number < 100 ? noun.few() : noun.hundred());
    }
}
