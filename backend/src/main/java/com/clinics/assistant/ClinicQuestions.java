package com.clinics.assistant;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.stream.Collectors;
import org.springframework.stereotype.Component;
import com.clinics.appointments.AppointmentLookup;
import com.clinics.appointments.AppointmentService.Appointment;
import com.clinics.appointments.AppointmentService.ArrivalStatus;
import com.clinics.assistant.AssistantDtos.Answer;
import com.clinics.assistant.AssistantDtos.AnswerAction;
import com.clinics.assistant.AssistantDtos.AnswerItem;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Fields;
import com.clinics.assistant.AssistantDtos.Question;
import com.clinics.dental.DentalVisitService.Procedure;
import com.clinics.dental.VisitLookup;
import com.clinics.finance.Currency;
import com.clinics.finance.LedgerLookup;
import com.clinics.identity.Permission;
import com.clinics.patients.MedicalCondition;
import com.clinics.patients.PatientLookup;
import com.clinics.patients.PatientService.Patient;
import com.clinics.shared.ApiException;
import com.clinics.shared.ArabicFormat;
import tools.jackson.databind.JsonNode;

/**
 * Answers clinic-data questions with read-only queries scoped to the caller's clinic. The model
 * only chose the metric and its parameters; the numbers and the wording come from here, and no
 * record ever reaches the model. Runs inside {@link DraftResolver}'s read-only transaction.
 *
 * <p>A question whose metric the caller has no permission for gets the fixed "cannot do this"
 * reply before any record is read, so a caller without FINANCE_READ never receives a balance.
 */
@Component
class ClinicQuestions {
    private static final int LISTED = 8;
    private static final DateTimeFormatter TIME = DateTimeFormatter.ofPattern("HH:mm");

    private final PatientMatcher matcher;
    private final PatientLookup patients;
    private final AppointmentLookup appointments;
    private final VisitLookup visits;
    private final LedgerLookup ledger;

    ClinicQuestions(PatientMatcher matcher, PatientLookup patients, AppointmentLookup appointments, VisitLookup visits,
                    LedgerLookup ledger) {
        this.ledger = ledger;
        this.matcher = matcher;
        this.patients = patients;
        this.appointments = appointments;
        this.visits = visits;
    }

    /** Reads the model's arguments. A question naming several patients asks the doctor to pick one. */
    Outcome answer(Resolution resolution, JsonNode arguments, List<AnswerItem> help) {
        AssistantMetric metric = Slots.enumValue(arguments, "metric", AssistantMetric.class).orElse(null);
        if (metric == null) return Outcome.answered(AssistantAnswers.notUnderstood(help));
        if (!resolution.actor().can(metric.permission())) return Outcome.answered(AssistantAnswers.notPermitted(help));
        LocalDate date = Slots.date(arguments, "date").orElse(null);
        AssistantPeriod period = date != null ? AssistantPeriod.DAY
                : Slots.enumValue(arguments, "period", AssistantPeriod.class).orElse(null);
        Question question = normalize(new Question(metric, period, date));

        String name = Slots.text(arguments, "patient_name", 160).orElse(null);
        String phone = Slots.phone(arguments, "patient_phone").orElse(null);
        Patient patient = null;
        if (name != null || phone != null) {
            switch (matcher.find(resolution.actor(), name, phone)) {
                case PatientMatcher.One(var found) -> patient = found;
                case PatientMatcher.Many(var found) -> {
                    return new Outcome.AskPatient(question, found.stream().map(Choice::patient).toList());
                }
                case PatientMatcher.None ignored -> {
                    return Outcome.answered(AssistantAnswers.patientNotFound(name != null ? name : phone));
                }
            }
        } else if (Slots.flag(arguments, "about_open_record")) {
            patient = resolution.currentPatient();
        }
        return Outcome.answered(compute(resolution, question, patient, help));
    }

    /** Answers a question the client sent back with the patient the doctor picked. */
    Answer answer(Resolution resolution, Question question, Patient patient, List<AnswerItem> help) {
        if (!resolution.actor().can(question.metric().permission())) return AssistantAnswers.notPermitted(help);
        if (question.date() != null && (question.date().getYear() < 1001 || question.date().getYear() > 9998)) {
            throw ApiException.invalid("Date is outside the supported calendar range.");
        }
        return compute(resolution, normalize(question), patient, help);
    }

    /** Fills the default period of each metric; a DAY without a date falls back to that default. */
    static Question normalize(Question question) {
        AssistantPeriod period = question.period();
        LocalDate date = question.date();
        if (date != null) period = AssistantPeriod.DAY;
        if (period == AssistantPeriod.DAY && date == null) period = null;
        if (period != AssistantPeriod.DAY) date = null;
        if (period == null) {
            period = switch (question.metric()) {
                case APPOINTMENTS -> AssistantPeriod.TODAY;
                case VISIT_COUNT, PATIENT_COUNT -> AssistantPeriod.THIS_MONTH;
                case NEXT_APPOINTMENT, LAST_VISIT, PATIENT_ALERTS, PATIENT_BALANCE -> null;
            };
        }
        return new Question(question.metric(), period, date);
    }

    private Answer compute(Resolution resolution, Question question, Patient patient, List<AnswerItem> help) {
        return switch (question.metric()) {
            case APPOINTMENTS -> appointments(resolution, question, help);
            case NEXT_APPOINTMENT -> next(resolution, patient);
            case LAST_VISIT -> lastVisit(resolution, patient);
            case VISIT_COUNT -> visitCount(resolution, question, patient);
            case PATIENT_COUNT -> patientCount(resolution, question);
            case PATIENT_ALERTS -> alerts(patient);
            case PATIENT_BALANCE -> balance(resolution, patient);
        };
    }

    /** What the account says per currency, as computed by the ledger; nothing is converted. */
    private Answer balance(Resolution resolution, Patient patient) {
        if (patient == null) {
            return AssistantAnswers.data("رصيد المريض", "اذكر اسم المريض، مثل: «كم باقي على ليلى حسن؟»", List.of(), null);
        }
        var action = new AnswerAction("فتح الملف", Draft.record(patient.id()));
        var items = new ArrayList<AnswerItem>();
        for (var balance : ledger.balance(resolution.actor(), java.util.UUID.fromString(patient.id()))) {
            var amount = new java.math.BigDecimal(balance.amount());
            if (amount.signum() == 0) continue;
            Currency currency = balance.currency();
            items.add(AnswerItem.row(currency == Currency.SYP ? "ليرة سورية" : "دولار",
                    (amount.signum() > 0 ? "عليه " : "له ") + money(amount.abs(), currency)));
        }
        String text = items.isEmpty() ? patient.name() + ": لا رصيد."
                : patient.name() + ": " + items.stream().map(item -> item.title() + " " + item.detail())
                        .collect(Collectors.joining(" · ")) + ".";
        return AssistantAnswers.data("رصيد المريض", text, items, action);
    }

    /** «50,000 ل.س», «20.5 $»: Western digits, thousands separated, decimals only when needed. */
    static String money(java.math.BigDecimal amount, Currency currency) {
        String plain = amount.stripTrailingZeros().scale() < 0 ? amount.setScale(0).toPlainString()
                : amount.stripTrailingZeros().toPlainString();
        String[] parts = plain.split("\\.");
        String whole = parts[0].replaceAll("\\B(?=(\\d{3})+(?!\\d))", ",");
        return whole + (parts.length > 1 ? "." + parts[1] : "") + " " + (currency == Currency.SYP ? "ل.س" : "$");
    }

    /** What is recorded, never advice: the alerts as the record lists them. */
    private Answer alerts(Patient patient) {
        if (patient == null) {
            return AssistantAnswers.data("التنبيهات الطبية", "اذكر اسم المريض، مثل: «هل عند ليلى حسن حساسية؟»", List.of(), null);
        }
        var action = new AnswerAction("فتح الملف", Draft.record(patient.id()));
        if (!patient.medicalHistoryRecorded()) {
            return AssistantAnswers.data("التنبيهات الطبية", patient.name() + ": لم يُسجَّل التاريخ الطبي بعد.", List.of(), action);
        }
        if (patient.alerts().isEmpty()) {
            return AssistantAnswers.data("التنبيهات الطبية", patient.name() + ": لا توجد تنبيهات طبية مسجّلة.", List.of(), action);
        }
        return AssistantAnswers.data("التنبيهات الطبية", patient.name() + ": "
                + patient.alerts().stream().map(MedicalCondition::label).collect(Collectors.joining("، ")) + ".",
                patient.alerts().stream().map(condition -> AnswerItem.row(condition.label(),
                        condition.level() == MedicalCondition.Level.HIGH ? "خطر عالٍ" : "تنبيه")).toList(), action);
    }

    /** One day is that day's list (APPOINTMENTS_READ); several days are counts, which need STATISTICS_READ. */
    private Answer appointments(Resolution resolution, Question question, List<AnswerItem> help) {
        LocalDate today = resolution.today();
        AssistantPeriod.Range range = question.period().range(today, question.date());
        if (!range.singleDay() && !resolution.actor().can(Permission.STATISTICS_READ)) {
            return AssistantAnswers.notPermitted(help);
        }
        if (range.singleDay()) {
            LocalDate day = range.from();
            List<Appointment> list = appointments.forDay(resolution.actor(), day);
            String words = ArabicFormat.day(day, today);
            String text = list.isEmpty() ? "لا مواعيد " + (isNamedDay(day, today) ? "يوم " : "") + words + "."
                    : words + ": " + ArabicFormat.count(list.size(), ArabicFormat.APPOINTMENTS) + "."
                            + breakdown(count(list, ArrivalStatus.BOOKED), count(list, ArrivalStatus.ARRIVED),
                                    count(list, ArrivalStatus.CANCELLED), count(list, ArrivalStatus.NO_SHOW));
            ZoneId zone = zone(resolution);
            var items = new ArrayList<AnswerItem>();
            list.stream().limit(LISTED).forEach(appointment -> items.add(AnswerItem.row(
                    TIME.format(appointment.arrivalAt().atZone(zone)) + " · " + appointment.patientName(),
                    status(appointment.status()))));
            if (list.size() > LISTED) items.add(AnswerItem.row("و" + (list.size() - LISTED) + " غيرها", null));
            String noun = ArabicFormat.dayAfterNoun(day, today);
            return AssistantAnswers.data("مواعيد " + noun, text, items, new AnswerAction("عرض مواعيد " + noun,
                    Draft.of(AssistantScreen.TODAY, Fields.NONE.withDate(day.toString()))));
        }
        var counts = appointments.countArrivals(resolution.actor(), utc(range.from(), resolution),
                utc(range.to().plusDays(1), resolution));
        long total = counts.booked() + counts.arrived() + counts.cancelled() + counts.noShow();
        String words = question.period().label(today, question.date());
        return AssistantAnswers.data("المواعيد " + words,
                words + ": " + ArabicFormat.count(total, ArabicFormat.APPOINTMENTS) + "."
                        + breakdown(counts.booked(), counts.arrived(), counts.cancelled(), counts.noShow()), List.of(), null);
    }

    private Answer next(Resolution resolution, Patient patient) {
        LocalDateTime now = LocalDateTime.now(ZoneOffset.UTC);
        var found = appointments.nextBooked(resolution.actor(), patient == null ? null : patient.id(), now);
        if (found.isEmpty()) {
            return AssistantAnswers.data("الموعد القادم",
                    patient == null ? "لا توجد مواعيد قادمة." : patient.name() + ": لا يوجد موعد قادم.",
                    List.of(), patient == null ? null : new AnswerAction("فتح الملف", Draft.record(patient.id())));
        }
        Appointment appointment = found.get();
        var local = appointment.arrivalAt().atZone(zone(resolution));
        String when = ArabicFormat.day(local.toLocalDate(), resolution.today()) + " الساعة " + TIME.format(local);
        String text = patient == null ? "أقرب موعد: " + when + " · " + appointment.patientName() + "."
                : patient.name() + ": الموعد القادم " + when + ".";
        String noun = ArabicFormat.dayAfterNoun(local.toLocalDate(), resolution.today());
        return AssistantAnswers.data("الموعد القادم", text, List.of(), new AnswerAction("عرض مواعيد " + noun,
                Draft.of(AssistantScreen.TODAY, Fields.NONE.withDate(local.toLocalDate().toString()))));
    }

    private Answer lastVisit(Resolution resolution, Patient patient) {
        if (patient == null) {
            return AssistantAnswers.data("آخر زيارة", "اذكر اسم المريض، مثل: «متى آخر زيارة لليلى حسن؟»", List.of(), null);
        }
        var action = new AnswerAction("فتح الملف", Draft.record(patient.id()));
        var visit = visits.latest(resolution.actor(), patient.id());
        if (visit.isEmpty()) {
            return AssistantAnswers.data("آخر زيارة", patient.name() + ": لا توجد زيارات مسجّلة.", List.of(), action);
        }
        LocalDate day = visit.get().occurredAt().atZone(zone(resolution)).toLocalDate();
        List<Procedure> done = visit.get().procedures();
        String work = done.isEmpty() ? "" : " — " + done.stream().limit(3)
                .map(procedure -> procedure.toothCode() == null ? procedure.description()
                        : procedure.description() + " " + procedure.toothCode())
                .collect(Collectors.joining("، ")) + (done.size() > 3 ? "…" : "");
        String when = ArabicFormat.date(day, resolution.today());
        String ago = ArabicFormat.relative(day, resolution.today());
        return AssistantAnswers.data("آخر زيارة", patient.name() + ": آخر زيارة " + when + " (" + ago + ")" + work + ".",
                List.of(), action);
    }

    private Answer visitCount(Resolution resolution, Question question, Patient patient) {
        AssistantPeriod.Range range = question.period().range(resolution.today(), question.date());
        long count = visits.countCompleted(resolution.actor(), patient == null ? null : patient.id(),
                utc(range.from(), resolution), utc(range.to().plusDays(1), resolution));
        String words = question.period().label(resolution.today(), question.date());
        String text = (patient == null ? "" : patient.name() + " — ") + words + ": "
                + ArabicFormat.count(count, ArabicFormat.VISITS) + ".";
        return AssistantAnswers.data("عدد الزيارات", text, List.of(),
                patient == null ? null : new AnswerAction("فتح الملف", Draft.record(patient.id())));
    }

    private Answer patientCount(Resolution resolution, Question question) {
        AssistantPeriod.Range range = question.period().range(resolution.today(), question.date());
        long total = patients.count(resolution.actor());
        long added = patients.countCreated(resolution.actor(), utc(range.from(), resolution),
                utc(range.to().plusDays(1), resolution));
        String words = question.period().label(resolution.today(), question.date());
        return AssistantAnswers.data("المرضى", "عدد المرضى المسجّلين: " + total + ".\nالمضافون " + words + ": " + added + ".",
                List.of(), null);
    }

    private static String breakdown(long booked, long arrived, long cancelled, long noShow) {
        if (arrived == 0 && cancelled == 0 && noShow == 0) return "";
        var parts = new ArrayList<String>();
        if (booked > 0) parts.add("محجوز " + booked);
        if (arrived > 0) parts.add("وصل " + arrived);
        if (noShow > 0) parts.add("لم يحضر " + noShow);
        if (cancelled > 0) parts.add("ملغى " + cancelled);
        return "\n" + String.join(" · ", parts);
    }

    private static long count(List<Appointment> list, ArrivalStatus status) {
        return list.stream().filter(appointment -> appointment.status() == status).count();
    }

    private static String status(ArrivalStatus status) {
        return switch (status) {
            case BOOKED -> "محجوز";
            case ARRIVED -> "وصل";
            case CANCELLED -> "ملغى";
            case NO_SHOW -> "لم يحضر";
        };
    }

    private static boolean isNamedDay(LocalDate day, LocalDate today) {
        return Math.abs(ChronoUnit.DAYS.between(today, day)) > 1;
    }

    private static ZoneId zone(Resolution resolution) {
        return ZoneId.of(resolution.clinic().timezone());
    }

    private static LocalDateTime utc(LocalDate day, Resolution resolution) {
        return LocalDateTime.ofInstant(day.atStartOfDay(zone(resolution)).toInstant(), ZoneOffset.UTC);
    }
}
