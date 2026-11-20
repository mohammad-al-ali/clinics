package com.clinics.assistant;

import java.time.LocalDate;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import com.clinics.patients.PatientService;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonValue;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/** HTTP request and response types of the assistant API. See openapi.yaml. */
public final class AssistantDtos {
    private AssistantDtos() {}

    /** What the doctor is looking at when the request starts. Never contains field values. */
    public record Context(@NotNull AssistantScreen screen,
                          @Size(max = 30) List<@NotNull AssistantField> filledFields,
                          UUID patientId,
                          LocalDate viewedDate) {
        public List<AssistantField> filled() {
            return filledFields == null ? List.of() : filledFields;
        }
    }

    public record TextRequest(@NotNull UUID requestId,
                              @NotBlank @Size(max = 500) String transcript,
                              @NotNull @Valid Context context,
                              @Size(max = 40) @Pattern(regexp = "[a-z_]+") String action) {}

    public record AudioRequest(@NotNull UUID requestId,
                               @NotNull @Valid Context context,
                               @Size(max = 40) @Pattern(regexp = "[a-z_]+") String action) {}

    /** A clinic-data question sent back after the doctor picked the patient it is about. */
    public record AnswerRequest(@NotNull UUID requestId, @NotNull @Valid Question question, @NotNull UUID patientId) {}

    public enum Status { DRAFT, NEEDS_CLARIFICATION, ANSWER }

    /** Why a draft carries a note, or why the doctor must choose. */
    public enum Reason { INTENT_AMBIGUOUS, PATIENT_AMBIGUOUS, PATIENT_NOT_FOUND, SIMILAR_PATIENT_EXISTS }

    public enum AnswerKind {
        HELP, DATA, GREETING, THANKS, MEDICAL_DECLINED, OUT_OF_SCOPE, NOT_UNDERSTOOD, NO_SPEECH, PATIENT_NOT_FOUND
    }

    public enum PatientMatch { EXISTING, NEW }

    public enum ChoiceKind { PATIENT, NEW_PATIENT, ACTION }

    /** Suggested values by field key, such as {@code date} or {@code birthDate}. Absent means not said. */
    public record Fields(@JsonValue Map<String, String> values) {
        public static final Fields NONE = new Fields(Map.of());

        public Fields {
            values = Collections.unmodifiableMap(new LinkedHashMap<>(values));
        }

        /** A copy with the value set; a null value leaves the field absent. */
        public Fields with(AssistantField field, String value) {
            if (value == null) return this;
            var copy = new LinkedHashMap<>(values);
            copy.put(field.key(), value);
            return new Fields(copy);
        }

        public String get(AssistantField field) { return values.get(field.key()); }
        public Fields withDate(String value) { return with(AssistantField.DATE, value); }
        public Fields withTime(String value) { return with(AssistantField.TIME, value); }
        public Fields withQuery(String value) { return with(AssistantField.QUERY, value); }
        public Fields withName(String value) { return with(AssistantField.NAME, value); }
        public Fields withPhone(String value) { return with(AssistantField.PHONE, value); }
    }

    /** {@code appointmentId} names the arrival a reschedule draft is about. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Draft(AssistantScreen target, String patientId, PatientMatch patientMatch, Fields fields,
                        List<AssistantField> missingFields, List<AssistantField> assumedFields, String appointmentId) {
        public Draft {
            fields = fields == null ? Fields.NONE : fields;
            missingFields = missingFields == null ? List.of() : List.copyOf(missingFields);
            assumedFields = assumedFields == null ? List.of() : List.copyOf(assumedFields);
        }

        public Draft(AssistantScreen target, String patientId, PatientMatch patientMatch, Fields fields,
                     List<AssistantField> missingFields, List<AssistantField> assumedFields) {
            this(target, patientId, patientMatch, fields, missingFields, assumedFields, null);
        }

        public static Draft of(AssistantScreen target, Fields fields) {
            return new Draft(target, null, null, fields, List.of(), List.of());
        }

        public static Draft missing(AssistantScreen target, AssistantField field) {
            return new Draft(target, null, null, Fields.NONE, List.of(field), List.of());
        }

        public static Draft record(String patientId) {
            return new Draft(AssistantScreen.PATIENT_RECORD, patientId, PatientMatch.EXISTING, Fields.NONE, null, null);
        }
    }

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Choice(ChoiceKind kind, String patientId, String name, String phone, String action, String label) {
        public static Choice patient(PatientService.Patient patient) {
            return new Choice(ChoiceKind.PATIENT, patient.id(), patient.name(), patient.phone(), null, null);
        }

        public static Choice newPatient(String name, String phone) {
            return new Choice(ChoiceKind.NEW_PATIENT, null, name, phone, null, null);
        }

        public static Choice action(String action, String label) {
            return new Choice(ChoiceKind.ACTION, null, null, null, action, label);
        }
    }

    /** One line of an answer: a capability with examples, or a row of data. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record AnswerItem(String title, String detail, List<String> examples) {
        public AnswerItem {
            examples = examples == null || examples.isEmpty() ? null : List.copyOf(examples);
        }

        public static AnswerItem row(String title, String detail) {
            return new AnswerItem(title, detail, null);
        }
    }

    /** A button under an answer that opens a screen. */
    public record AnswerAction(String label, Draft draft) {}

    /** Text written by the server, never by the model. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Answer(AnswerKind kind, String title, String text, List<AnswerItem> items, AnswerAction action) {
        public Answer {
            items = items == null ? List.of() : List.copyOf(items);
        }
    }

    /** A normalized clinic-data question. {@code date} is set only with period DAY. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Question(@NotNull AssistantMetric metric, AssistantPeriod period, LocalDate date) {}

    /** Another request heard in the same utterance; send {@code heard} again with {@code action}. */
    public record FollowUp(String action, String label, String heard) {}

    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Result(UUID requestId, Status status, String heard, Reason reason, Draft draft,
                         List<Choice> choices, Answer answer, Question question, List<FollowUp> followUps) {
        public static Result answered(UUID requestId, String heard, Answer answer) {
            return new Result(requestId, Status.ANSWER, heard, null, null, null, answer, null, null);
        }
    }

    public record Capabilities(boolean enabled, boolean audioInput, int maxAudioSeconds, int maxAudioBytes,
                               int maxTranscriptLength, List<AnswerItem> help) {}
}
