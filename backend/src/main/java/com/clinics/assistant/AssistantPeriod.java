package com.clinics.assistant;

import java.time.DayOfWeek;
import java.time.LocalDate;
import java.time.temporal.TemporalAdjusters;
import com.clinics.shared.ArabicFormat;

/** A clinic-local date range named in a question. Weeks start on Saturday. Mirrors openapi.yaml. */
public enum AssistantPeriod {
    TODAY, TOMORROW, YESTERDAY, THIS_WEEK, NEXT_WEEK, LAST_WEEK, THIS_MONTH, LAST_MONTH,
    /** One day given by a date. */
    DAY;

    /** Inclusive clinic-local days. */
    public record Range(LocalDate from, LocalDate to) {
        public boolean singleDay() {
            return from.equals(to);
        }
    }

    /** {@code date} is used only by {@link #DAY}. */
    public Range range(LocalDate today, LocalDate date) {
        LocalDate week = today.with(TemporalAdjusters.previousOrSame(DayOfWeek.SATURDAY));
        LocalDate month = today.withDayOfMonth(1);
        return switch (this) {
            case TODAY -> new Range(today, today);
            case TOMORROW -> new Range(today.plusDays(1), today.plusDays(1));
            case YESTERDAY -> new Range(today.minusDays(1), today.minusDays(1));
            case THIS_WEEK -> new Range(week, week.plusDays(6));
            case NEXT_WEEK -> new Range(week.plusWeeks(1), week.plusWeeks(1).plusDays(6));
            case LAST_WEEK -> new Range(week.minusWeeks(1), week.minusDays(1));
            case THIS_MONTH -> new Range(month, month.plusMonths(1).minusDays(1));
            case LAST_MONTH -> new Range(month.minusMonths(1), month.minusDays(1));
            case DAY -> new Range(date, date);
        };
    }

    /** Arabic words for the period inside a sentence, such as «هذا الأسبوع». */
    public String label(LocalDate today, LocalDate date) {
        return switch (this) {
            case TODAY -> "اليوم";
            case TOMORROW -> "غدًا";
            case YESTERDAY -> "أمس";
            case THIS_WEEK -> "هذا الأسبوع";
            case NEXT_WEEK -> "الأسبوع القادم";
            case LAST_WEEK -> "الأسبوع الماضي";
            case THIS_MONTH -> "هذا الشهر";
            case LAST_MONTH -> "الشهر الماضي";
            case DAY -> ArabicFormat.day(date, today);
        };
    }
}
