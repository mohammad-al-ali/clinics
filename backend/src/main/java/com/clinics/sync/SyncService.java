package com.clinics.sync;

import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;

import com.clinics.dental.ToothChartService;
import com.clinics.diagnosis.DiagnosisService;
import com.clinics.expenses.ExpenseCategories;
import com.clinics.expenses.ExpenseService;
import com.clinics.identity.Actor;
import com.clinics.identity.Permission;
import com.clinics.letterhead.LetterheadService;
import com.clinics.lists.ClinicListService;
import com.clinics.prescriptions.PrescriptionService;
import com.clinics.prices.PriceListService;
import com.clinics.patients.MedicalCondition;
import com.clinics.patients.MedicalInterview;
import com.clinics.patients.MedicalInterview.Allergy;
import com.clinics.patients.MedicalInterview.Medicine;
import com.clinics.patients.MedicalInterview.QuestionAnswer;
import com.clinics.patients.MedicalInterview.StepState;
import com.clinics.shared.ApiException;
import com.clinics.sync.SyncLog.Kind;
import com.fasterxml.jackson.annotation.JsonInclude;
import tools.jackson.databind.JsonNode;
import org.springframework.jdbc.core.RowCallbackHandler;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * What a device that keeps a local copy reads: the first copy in pages, then what changed after a
 * cursor (OFFLINE_SYNC.md). Everything is limited to the caller's clinic, and a kind of data the
 * caller may not read (D33) is never sent: not in a page, and not in the changes.
 */
@Service
public class SyncService {
    /** A change that committed late still has a lower number than one a reader has already seen; this many are read again. */
    static final int OVERLAP = 100;
    static final int MIN_LIMIT = 200;
    static final int MAX_LIMIT = 1000;
    /** Appointments a device keeps: from 30 days back to 12 months ahead (D78). */
    static final int DAYS_BACK = 30;
    static final int DAYS_AHEAD = 365;

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncPatient(String id, String name, String phone, String sex, LocalDate birthDate,
            boolean birthDateEstimated, String address, String occupation, String referralSource, String notes,
            Instant createdAt, long version) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncAppointment(String id, String patientId, Instant arrivalAt, String status, long version,
            String reason, String note, String statusNote, Instant createdAt) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncMedicalHistory(String patientId, List<MedicalCondition> conditions,
            List<MedicalCondition> alerts, Map<String, QuestionAnswer> answers, Map<String, StepState> steps,
            List<Medicine> medicines, List<Allergy> allergies, String medications, String details, Instant reviewedAt,
            long version,
            List<String> otherConditions) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncTooth(String tooth, String state, List<String> surfaces, String note, Instant updatedAt,
            long version) {}

    /** A patient's whole chart; like the medical history it is identified by the patient's id. */
    public record SyncToothChart(String patientId, List<SyncTooth> teeth) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncDiagnosisForm(String id, String visitId, String templateId, String templateCode,
            int templateVersion, JsonNode answers, Instant completedAt, long version, Instant createdAt,
            Instant updatedAt) {}

    /** All the diagnosis forms of one patient; like the chart it is identified by the patient's id. */
    public record SyncDiagnosisForms(String patientId, List<SyncDiagnosisForm> forms) {}

    /** A prescription with its lines; a cancelled one stays, with its reason. One item for each prescription. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncPrescription(String id, String patientId, String visitId, long number, Integer phoneCode,
            Integer phoneNumber, String status, Instant issuedAt, Instant cancelledAt, String cancelReason, String note, int warningCount,
            List<PrescriptionService.Line> lines) {}

    /** An estimate; present only when the caller holds FINANCE_READ (D33). */
    public record SyncEstimate(String amount, String currency) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncPlanItem(String id, String tooth, String procedure, String description, String status,
            SyncEstimate estimate, String note, int sortOrder, String visitId, long version, Instant createdAt,
            Instant updatedAt, int plannedVisits) {}

    /** All the treatment plan items of one patient; like the chart it is identified by the patient's id. */
    public record SyncTreatmentPlan(String patientId, List<SyncPlanItem> items) {}

    public record SyncProcedure(String description, String toothCode) {}

    /** {@code planItemId} is the treatment the visit was a session of (D97); a device counts the sessions from it. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncVisit(String id, String patientId, Instant occurredAt, Instant createdAt, String notes,
            List<SyncProcedure> procedures, String planItemId) {}

    /** A reversed entry is the one another entry points to through {@code reversesId}; it is not stored twice. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record SyncLedgerEntry(String id, String patientId, String kind, String amount, String currency,
            LocalDate date, String method, String visitId, String reversesId, String note, Instant createdAt) {}

    /** The clinic's pick lists the caller may use, and no other. */
    public record SyncClinicLists(Map<ClinicListService.Kind, ClinicListService.Items> lists) {}

    /**
     * The last four are whole, and absent when they did not change as well as when the caller may not read them;
     * {@code kinds} tells the two apart.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Changes(long cursor, boolean more, List<String> kinds, Instant serverTime, List<SyncPatient> patients,
            List<SyncAppointment> appointments, List<SyncMedicalHistory> medicalHistories, List<SyncVisit> visits,
            List<SyncLedgerEntry> ledgerEntries, List<SyncToothChart> toothCharts,
            List<SyncDiagnosisForms> diagnosisForms, List<SyncPrescription> prescriptions,
            List<SyncTreatmentPlan> treatmentPlans, List<ExpenseService.Expense> expenses,
            ExpenseCategories.Categories expenseCategories, SyncClinicLists clinicLists,
            PriceListService.PriceList priceList, LetterheadService.Letterhead letterhead) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Page(String kind, long cursor, List<?> items, String next) {}

    private record Row(long seq, String entity, String id) {}

    private final JdbcClient jdbc;
    private final ExpenseService expenses;
    private final ExpenseCategories categories;
    private final ClinicListService lists;
    private final PriceListService prices;
    private final LetterheadService letterheads;

    public SyncService(JdbcClient jdbc, ExpenseService expenses, ExpenseCategories categories, ClinicListService lists,
            PriceListService prices, LetterheadService letterheads) {
        this.jdbc = jdbc;
        this.expenses = expenses;
        this.categories = categories;
        this.lists = lists;
        this.prices = prices;
        this.letterheads = letterheads;
    }

    /** The kinds the caller may read, in a fixed order; a device that sees this list change takes a new snapshot. */
    public static List<Kind> kinds(Actor actor) {
        return Arrays.stream(Kind.values()).filter(kind -> kind.readableBy(actor)).toList();
    }

    @Transactional(readOnly = true)
    public Changes changes(Actor actor, long after, int limit) {
        List<Kind> allowed = kinds(actor);
        List<String> names = allowed.stream().map(Kind::name).toList();
        String clinic = actor.clinicId();
        long newest = newest(clinic);
        List<Row> rows = names.isEmpty() ? List.of() : jdbc.sql("""
                SELECT seq, entity, entity_id FROM sync_log
                WHERE clinic_id = :clinic AND seq > :from AND seq <= :newest AND entity IN (:kinds)
                ORDER BY seq LIMIT :limit
                """)
                .param("clinic", clinic).param("from", Math.max(0, after - OVERLAP)).param("newest", newest)
                .param("kinds", names).param("limit", limit + 1)
                .query((rs, row) -> new Row(rs.getLong("seq"), rs.getString("entity"), rs.getString("entity_id"))).list();
        boolean more = rows.size() > limit;
        if (more) rows = rows.subList(0, limit);
        // Without more to come the cursor is the newest number: rows of kinds this caller cannot read are passed.
        long cursor = more ? rows.get(rows.size() - 1).seq() : Math.max(after, newest);

        var ids = new HashMap<Kind, Set<String>>();
        for (Row row : rows) ids.computeIfAbsent(Kind.valueOf(row.entity()), k -> new LinkedHashSet<>()).add(row.id());
        return new Changes(cursor, more, names, Instant.now(),
                fetch(actor, Kind.PATIENT, ids, SyncPatient.class),
                fetch(actor, Kind.APPOINTMENT, ids, SyncAppointment.class),
                fetch(actor, Kind.MEDICAL_HISTORY, ids, SyncMedicalHistory.class),
                fetch(actor, Kind.VISIT, ids, SyncVisit.class),
                fetch(actor, Kind.LEDGER_ENTRY, ids, SyncLedgerEntry.class),
                fetch(actor, Kind.TOOTH_CHART, ids, SyncToothChart.class),
                fetch(actor, Kind.DIAGNOSIS_FORM, ids, SyncDiagnosisForms.class),
                fetch(actor, Kind.PRESCRIPTION, ids, SyncPrescription.class),
                fetch(actor, Kind.TREATMENT_PLAN, ids, SyncTreatmentPlan.class),
                fetch(actor, Kind.EXPENSE, ids, ExpenseService.Expense.class),
                whole(actor, Kind.EXPENSE_CATEGORY, ids, ExpenseCategories.Categories.class),
                whole(actor, Kind.CLINIC_LIST, ids, SyncClinicLists.class),
                whole(actor, Kind.PRICE_LIST, ids, PriceListService.PriceList.class),
                whole(actor, Kind.LETTERHEAD, ids, LetterheadService.Letterhead.class));
    }

    /**
     * One page of a kind, by id. The cursor is read before the first row, so what changes while the pages
     * are being read is found again in the changes after it.
     */
    @Transactional(readOnly = true)
    public Page snapshot(Actor actor, Kind kind, String after, int limit) {
        if (!kind.readableBy(actor)) throw ApiException.denied();
        long cursor = newest(actor.clinicId());
        List<?> items = query(actor, kind, null, after == null ? "" : after, limit + 1);
        String next = null;
        if (items.size() > limit) {
            items = items.subList(0, limit);
            next = idOf(items.get(limit - 1));
        }
        return new Page(kind.name(), cursor, items, next);
    }

    private long newest(String clinic) {
        return jdbc.sql("SELECT COALESCE(MAX(seq), 0) FROM sync_log WHERE clinic_id = :clinic")
                .param("clinic", clinic).query(Long.class).single();
    }

    /** Null, so it is left out of the answer, for a kind the caller may not read. */
    private <T> List<T> fetch(Actor actor, Kind kind, Map<Kind, Set<String>> ids, Class<T> type) {
        if (!kind.readableBy(actor)) return null;
        Set<String> wanted = ids.get(kind);
        if (wanted == null) return List.of();
        return query(actor, kind, List.copyOf(wanted), null, Integer.MAX_VALUE).stream().map(type::cast).toList();
    }

    /** The one item of a kind that is a single item for the clinic, or null when it did not change or may not be read. */
    private <T> T whole(Actor actor, Kind kind, Map<Kind, Set<String>> ids, Class<T> type) {
        List<T> item = fetch(actor, kind, ids, type);
        return item == null || item.isEmpty() ? null : item.get(0);
    }

    private static String idOf(Object item) {
        return switch (item) {
            case SyncPatient value -> value.id();
            case SyncAppointment value -> value.id();
            case SyncMedicalHistory value -> value.patientId();
            case SyncVisit value -> value.id();
            case SyncLedgerEntry value -> value.id();
            case SyncToothChart value -> value.patientId();
            case SyncDiagnosisForms value -> value.patientId();
            case SyncPrescription value -> value.id();
            case SyncTreatmentPlan value -> value.patientId();
            case ExpenseService.Expense value -> value.id();
            default -> throw new IllegalStateException("Not a synced item.");
        };
    }

    /**
     * Rows of one kind, either the given ids or the ones after an id, always in id order. A sensitive medical
     * condition is named only when the clinic's doctor is reading (D80), and an estimate of the treatment plan is read
     * from the database only when FINANCE_READ is held (D33). A kind that is one item for the clinic is a page of one.
     */
    private List<?> query(Actor actor, Kind kind, List<String> ids, String after, int limit) {
        String clinic = actor.clinicId();
        boolean doctor = actor.clinicDoctor();
        boolean finance = actor.can(Permission.FINANCE_READ);
        String key = kind == Kind.MEDICAL_HISTORY ? "patient_id" : "id";
        String where = "WHERE clinic_id = :clinic AND " + (ids != null ? key + " IN (:ids)" : key + " > :after")
                + (ids == null ? scope(kind) : "") + " ORDER BY " + key + " LIMIT :limit";
        return switch (kind) {
            case PATIENT -> run("SELECT id, name, phone, sex, birth_date, birth_date_estimated, address, occupation, "
                    + "referral_source, notes, created_at, version FROM patients " + where, clinic, ids, after, limit,
                    (rs, row) -> new SyncPatient(rs.getString("id"), rs.getString("name"), rs.getString("phone"),
                            rs.getString("sex"), rs.getObject("birth_date", LocalDate.class),
                            rs.getBoolean("birth_date_estimated"), rs.getString("address"), rs.getString("occupation"),
                            rs.getString("referral_source"), rs.getString("notes"), utc(rs.getObject("created_at", LocalDateTime.class)),
                            rs.getLong("version")));
            case APPOINTMENT -> run("SELECT id, patient_id, arrival_at, status, version, reason, note, status_note, "
                    + "created_at FROM appointments " + where, clinic, ids, after, limit,
                    (rs, row) -> new SyncAppointment(rs.getString("id"), rs.getString("patient_id"),
                            utc(rs.getObject("arrival_at", LocalDateTime.class)), rs.getString("status"), rs.getLong("version"),
                            rs.getString("reason"), rs.getString("note"), rs.getString("status_note"),
                            utc(rs.getObject("created_at", LocalDateTime.class))));
            case MEDICAL_HISTORY -> run("SELECT patient_id, conditions, answers, steps, medicines, allergies, "
                    + "COALESCE(alert_codes, conditions) AS alert_codes, medications, details, reviewed_at, version, "
                    + "other_conditions FROM patient_medical_histories " + where, clinic, ids, after, limit,
                    (rs, row) -> {
                        var data = MedicalInterview.read(rs.getString("answers"), rs.getString("steps"),
                                rs.getString("medicines"), rs.getString("allergies"));
                        return new SyncMedicalHistory(rs.getString("patient_id"),
                                MedicalCondition.forReader(MedicalCondition.parse(rs.getString("conditions")), doctor),
                                MedicalCondition.alerts(MedicalCondition.forReader(
                                        MedicalCondition.parse(rs.getString("alert_codes")), doctor)),
                                data.answers(), data.steps(), data.medicines(), data.allergies(),
                                rs.getString("medications"), rs.getString("details"),
                                utc(rs.getObject("reviewed_at", LocalDateTime.class)), rs.getLong("version"), MedicalInterview.names(rs.getString("other_conditions")));
                    });
            case VISIT -> visits(clinic, where, ids, after, limit);
            case TOOTH_CHART -> toothCharts(clinic, ids, after, limit);
            case DIAGNOSIS_FORM -> diagnosisForms(clinic, ids, after, limit);
            case PRESCRIPTION -> prescriptions(clinic, where, ids, after, limit);
            case TREATMENT_PLAN -> treatmentPlans(clinic, finance, ids, after, limit);
            case EXPENSE -> expenses.page(actor, ids, after, limit);
            case EXPENSE_CATEGORY -> single(after, categories.list(actor));
            case CLINIC_LIST -> single(after, new SyncClinicLists(lists.usable(actor)));
            case PRICE_LIST -> single(after, prices.get(actor));
            case LETTERHEAD -> single(after, letterheads.get(actor));
            case LEDGER_ENTRY -> run("SELECT id, patient_id, kind, amount, currency, entry_date, method, visit_id, "
                    + "reverses_id, note, created_at FROM ledger_entries " + where, clinic, ids, after, limit,
                    (rs, row) -> new SyncLedgerEntry(rs.getString("id"), rs.getString("patient_id"), rs.getString("kind"),
                            rs.getBigDecimal("amount").toPlainString(), rs.getString("currency"),
                            rs.getObject("entry_date", LocalDate.class), rs.getString("method"), rs.getString("visit_id"),
                            rs.getString("reverses_id"), rs.getString("note"), utc(rs.getObject("created_at", LocalDateTime.class))));
        };
    }

    /** The page after the first, which a device has no reason to ask for, is empty. */
    private static List<?> single(String after, Object item) {
        return after == null || after.isEmpty() ? List.of(item) : List.of();
    }

    /** A page of appointments holds only the ones a device keeps; the changes carry any appointment that moved. */
    private static String scope(Kind kind) {
        return kind != Kind.APPOINTMENT ? "" : " AND arrival_at >= UTC_TIMESTAMP() - INTERVAL " + DAYS_BACK
                + " DAY AND arrival_at < UTC_TIMESTAMP() + INTERVAL " + DAYS_AHEAD + " DAY";
    }

    private List<SyncToothChart> toothCharts(String clinic, List<String> ids, String after, int limit) {
        String patients = ids != null ? "patient_id IN (:ids)" : "patient_id > :after";
        List<String> wanted = run("SELECT DISTINCT patient_id FROM tooth_states WHERE clinic_id = :clinic AND " + patients
                + " ORDER BY patient_id LIMIT :limit", clinic, ids, after, limit, (rs, row) -> rs.getString("patient_id"));
        if (wanted.isEmpty()) return List.of();
        var teeth = new LinkedHashMap<String, List<SyncTooth>>();
        wanted.forEach(patient -> teeth.put(patient, new ArrayList<>()));
        jdbc.sql("SELECT patient_id, tooth, state, surfaces, note, updated_at, version FROM tooth_states "
                        + "WHERE clinic_id = :clinic AND patient_id IN (:ids) ORDER BY patient_id, tooth")
                .param("clinic", clinic).param("ids", wanted)
                .query((RowCallbackHandler) rs -> teeth.get(rs.getString("patient_id")).add(new SyncTooth(rs.getString("tooth"),
                        rs.getString("state"), ToothChartService.parseSurfaces(rs.getString("surfaces")).stream()
                                .map(Enum::name).toList(), rs.getString("note"),
                        utc(rs.getObject("updated_at", LocalDateTime.class)), rs.getLong("version"))));
        return teeth.entrySet().stream().map(chart -> new SyncToothChart(chart.getKey(), List.copyOf(chart.getValue()))).toList();
    }

    private List<SyncDiagnosisForms> diagnosisForms(String clinic, List<String> ids, String after, int limit) {
        String patients = ids != null ? "patient_id IN (:ids)" : "patient_id > :after";
        List<String> wanted = run("SELECT DISTINCT patient_id FROM diagnosis_forms WHERE clinic_id = :clinic AND "
                + patients + " ORDER BY patient_id LIMIT :limit", clinic, ids, after, limit,
                (rs, row) -> rs.getString("patient_id"));
        if (wanted.isEmpty()) return List.of();
        var forms = new LinkedHashMap<String, List<SyncDiagnosisForm>>();
        wanted.forEach(patient -> forms.put(patient, new ArrayList<>()));
        jdbc.sql("SELECT id, patient_id, visit_id, template_id, template_code, template_version, answers, completed_at, "
                        + "version, created_at, updated_at FROM diagnosis_forms "
                        + "WHERE clinic_id = :clinic AND patient_id IN (:ids) ORDER BY patient_id, created_at, id")
                .param("clinic", clinic).param("ids", wanted)
                .query((RowCallbackHandler) rs -> forms.get(rs.getString("patient_id")).add(new SyncDiagnosisForm(
                        rs.getString("id"), rs.getString("visit_id"), rs.getString("template_id"),
                        rs.getString("template_code"), rs.getInt("template_version"),
                        DiagnosisService.parseAnswers(rs.getString("answers")),
                        utc(rs.getObject("completed_at", LocalDateTime.class)), rs.getLong("version"),
                        utc(rs.getObject("created_at", LocalDateTime.class)),
                        utc(rs.getObject("updated_at", LocalDateTime.class)))));
        return forms.entrySet().stream().map(entry -> new SyncDiagnosisForms(entry.getKey(), List.copyOf(entry.getValue())))
                .toList();
    }

    private List<SyncTreatmentPlan> treatmentPlans(String clinic, boolean finance, List<String> ids, String after, int limit) {
        String patients = ids != null ? "patient_id IN (:ids)" : "patient_id > :after";
        List<String> wanted = run("SELECT DISTINCT patient_id FROM treatment_plan_items WHERE clinic_id = :clinic AND "
                + patients + " ORDER BY patient_id LIMIT :limit", clinic, ids, after, limit,
                (rs, row) -> rs.getString("patient_id"));
        if (wanted.isEmpty()) return List.of();
        var items = new LinkedHashMap<String, List<SyncPlanItem>>();
        wanted.forEach(patient -> items.put(patient, new ArrayList<>()));
        // Without FINANCE_READ the estimate is not even selected, so it cannot reach the answer by a slip.
        String estimate = finance ? "estimate_amount, estimate_currency"
                : "NULL AS estimate_amount, NULL AS estimate_currency";
        jdbc.sql("SELECT id, patient_id, tooth, procedure_code, description, status, " + estimate + ", note, sort_order, "
                        + "visit_id, version, created_at, updated_at, planned_visits FROM treatment_plan_items "
                        + "WHERE clinic_id = :clinic AND patient_id IN (:ids) ORDER BY patient_id, sort_order, created_at, id")
                .param("clinic", clinic).param("ids", wanted)
                .query((RowCallbackHandler) rs -> items.get(rs.getString("patient_id")).add(new SyncPlanItem(
                        rs.getString("id"), rs.getString("tooth"), rs.getString("procedure_code"),
                        rs.getString("description"), rs.getString("status"),
                        finance && rs.getBigDecimal("estimate_amount") != null
                                ? new SyncEstimate(rs.getBigDecimal("estimate_amount").toPlainString(),
                                        rs.getString("estimate_currency")) : null,
                        rs.getString("note"), rs.getInt("sort_order"), rs.getString("visit_id"), rs.getLong("version"),
                        utc(rs.getObject("created_at", LocalDateTime.class)),
                        utc(rs.getObject("updated_at", LocalDateTime.class)), rs.getInt("planned_visits"))));
        return items.entrySet().stream().map(entry -> new SyncTreatmentPlan(entry.getKey(), List.copyOf(entry.getValue())))
                .toList();
    }

    private List<SyncPrescription> prescriptions(String clinic, String where, List<String> ids, String after, int limit) {
        List<SyncPrescription> heads = run("SELECT id, patient_id, visit_id, number, phone_code, phone_number, status, issued_at, cancelled_at, "
                + "cancel_reason, note, warning_count FROM prescriptions " + where, clinic, ids, after, limit,
                (rs, row) -> new SyncPrescription(rs.getString("id"), rs.getString("patient_id"), rs.getString("visit_id"),
                        rs.getLong("number"),
                        rs.getObject("phone_code", Integer.class), rs.getObject("phone_number", Integer.class),
                        rs.getString("status"), utc(rs.getObject("issued_at", LocalDateTime.class)),
                        utc(rs.getObject("cancelled_at", LocalDateTime.class)), rs.getString("cancel_reason"),
                        rs.getString("note"), rs.getInt("warning_count"), List.of()));
        if (heads.isEmpty()) return heads;
        var lines = new HashMap<String, List<PrescriptionService.Line>>();
        jdbc.sql("SELECT prescription_id, medicine, dose, frequency, duration, note FROM prescription_lines "
                        + "WHERE prescription_id IN (:ids) ORDER BY prescription_id, line_number")
                .param("ids", heads.stream().map(SyncPrescription::id).toList())
                .query((RowCallbackHandler) rs -> lines.computeIfAbsent(rs.getString("prescription_id"), k -> new ArrayList<>())
                        .add(new PrescriptionService.Line(rs.getString("medicine"), rs.getString("dose"),
                                rs.getString("frequency"), rs.getString("duration"), rs.getString("note"))));
        return heads.stream().map(item -> new SyncPrescription(item.id(), item.patientId(), item.visitId(), item.number(),
                item.phoneCode(), item.phoneNumber(), item.status(), item.issuedAt(), item.cancelledAt(), item.cancelReason(), item.note(),
                item.warningCount(), List.copyOf(lines.getOrDefault(item.id(), List.of())))).toList();
    }

    private List<SyncVisit> visits(String clinic, String where, List<String> ids, String after, int limit) {
        List<SyncVisit> heads = run("SELECT id, patient_id, occurred_at, created_at, notes, plan_item_id FROM dental_visits " + where,
                clinic, ids, after, limit,
                (rs, row) -> new SyncVisit(rs.getString("id"), rs.getString("patient_id"),
                        utc(rs.getObject("occurred_at", LocalDateTime.class)), utc(rs.getObject("created_at", LocalDateTime.class)),
                        rs.getString("notes"), List.of(), rs.getString("plan_item_id")));
        if (heads.isEmpty()) return heads;
        var procedures = new HashMap<String, List<SyncProcedure>>();
        jdbc.sql("SELECT visit_id, description, tooth_code FROM dental_visit_procedures WHERE visit_id IN (:ids) "
                        + "ORDER BY visit_id, line_number")
                .param("ids", heads.stream().map(SyncVisit::id).toList())
                .query((RowCallbackHandler) rs -> procedures.computeIfAbsent(rs.getString("visit_id"), k -> new ArrayList<>())
                        .add(new SyncProcedure(rs.getString("description"), rs.getString("tooth_code"))));
        return heads.stream().map(visit -> new SyncVisit(visit.id(), visit.patientId(), visit.occurredAt(),
                visit.createdAt(), visit.notes(), List.copyOf(procedures.getOrDefault(visit.id(), List.of())),
                visit.planItemId())).toList();
    }

    private <T> List<T> run(String sql, String clinic, List<String> ids, String after, int limit,
            org.springframework.jdbc.core.RowMapper<T> mapper) {
        var statement = jdbc.sql(sql).param("clinic", clinic).param("limit", limit);
        statement = ids != null ? statement.param("ids", ids) : statement.param("after", after);
        return statement.query(mapper).list();
    }

    private static Instant utc(LocalDateTime time) {
        return time == null ? null : time.toInstant(ZoneOffset.UTC);
    }

    public static ApiException unknownKind() {
        return ApiException.invalid("Unknown kind of data.");
    }
}
