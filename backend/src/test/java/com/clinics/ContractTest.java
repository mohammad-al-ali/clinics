package com.clinics;

import static org.assertj.core.api.Assertions.assertThat;
import java.io.InputStream;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.junit.jupiter.api.Test;
import com.clinics.appointments.AppointmentReason;
import com.clinics.appointments.AppointmentService;
import com.clinics.assistant.AssistantDtos;
import com.clinics.assistant.AssistantField;
import com.clinics.assistant.AssistantMetric;
import com.clinics.assistant.AssistantPeriod;
import com.clinics.assistant.AssistantScreen;
import com.clinics.identity.RegistrationService;
import com.clinics.patients.MedicalCondition;
import com.clinics.patients.MedicalInterview;
import com.clinics.patients.ReferralSource;
import com.clinics.patients.Sex;
import org.yaml.snakeyaml.LoaderOptions;
import org.yaml.snakeyaml.Yaml;
import org.yaml.snakeyaml.constructor.SafeConstructor;

class ContractTest {
    @Test
    @SuppressWarnings("unchecked")
    void contractParsesHasUniqueOperationsAndResolvesItsLocalReferences() throws Exception {
        var options = new LoaderOptions();
        options.setAllowDuplicateKeys(false);
        Map<String, Object> specification;
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            specification = new Yaml(new SafeConstructor(options)).load(input);
        }
        assertThat(specification.get("openapi")).isEqualTo("3.0.3");
        var paths = (Map<String, Map<String, Object>>) specification.get("paths");
        Set<String> operationIds = new HashSet<>();
        paths.forEach((path, operations) -> operations.forEach((method, value) -> {
            if (Set.of("get", "post", "put", "patch", "delete").contains(method)) {
                var operation = (Map<String, Object>) value;
                assertThat(operationIds.add((String) operation.get("operationId"))).isTrue();
                assertThat((Map<?, ?>) operation.get("responses")).isNotEmpty();
            }
        }));
        assertThat(operationIds).isNotEmpty();
        resolveReferences(specification, specification);
    }

    @Test
    @SuppressWarnings("unchecked")
    void enumsMatchTheJavaTypes() throws Exception {
        Map<String, Object> specification;
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            specification = new Yaml(new SafeConstructor(new LoaderOptions())).load(input);
        }
        var schemas = (Map<String, Map<String, Object>>) ((Map<String, Object>) specification.get("components")).get("schemas");
        Map<String, Class<? extends Enum<?>>> enums = Map.ofEntries(
                Map.entry("AssistantScreen", AssistantScreen.class),
                Map.entry("AssistantField", AssistantField.class),
                Map.entry("AssistantAnswerKind", AssistantDtos.AnswerKind.class),
                Map.entry("AssistantMetric", AssistantMetric.class),
                Map.entry("AssistantPeriod", AssistantPeriod.class),
                Map.entry("Sex", Sex.class),
                Map.entry("ReferralSource", ReferralSource.class),
                Map.entry("MedicalCondition", MedicalCondition.class),
                Map.entry("AdminAuditAction", com.clinics.admin.AdminAuditLog.Action.class),
                Map.entry("AppId", com.clinics.updates.AppId.class),
                Map.entry("ReleaseStatus", com.clinics.updates.ReleaseStatus.class),
                Map.entry("ReleaseRequirement", com.clinics.updates.ReleaseRequirement.class),
                Map.entry("UpdateState", com.clinics.updates.UpdatePolicy.State.class),
                Map.entry("UpdateReason", com.clinics.updates.UpdatePolicy.Reason.class),
                Map.entry("MedicalAnswer", MedicalInterview.Answer.class),
                Map.entry("ToothState", com.clinics.dental.ToothState.class),
                Map.entry("ToothSurface", com.clinics.dental.ToothSurface.class),
                Map.entry("SyncKind", com.clinics.sync.SyncLog.Kind.class),
                Map.entry("PlanStatus", com.clinics.plan.PlanStatus.class),
                Map.entry("MedicalQuestion", MedicalInterview.Question.class),
                Map.entry("MedicalStep", MedicalInterview.Step.class),
                Map.entry("MedicalStepState", MedicalInterview.StepState.class),
                Map.entry("MedicineClass", MedicalInterview.MedicineClass.class),
                Map.entry("AllergyClass", MedicalInterview.AllergyClass.class),
                Map.entry("AllergyReaction", MedicalInterview.Reaction.class),
                Map.entry("AllergySeverity", MedicalInterview.Severity.class),
                Map.entry("AppointmentReason", AppointmentReason.class),
                Map.entry("VisitProcedure", com.clinics.dental.VisitProcedure.class),
                Map.entry("Permission", com.clinics.identity.Permission.class),
                Map.entry("Role", com.clinics.identity.Role.class),
                Map.entry("LicenseStatus", com.clinics.licensing.LicenseStatus.class),
                Map.entry("Enforcement", com.clinics.licensing.Enforcement.class),
                Map.entry("Currency", com.clinics.finance.Currency.class),
                Map.entry("PaymentMethod", com.clinics.finance.PaymentMethod.class),
                Map.entry("AuditAction", com.clinics.audit.AuditService.Action.class),
                Map.entry("PermissionTemplateId", com.clinics.identity.PermissionTemplate.class),
                Map.entry("WeakPasswordReason", com.clinics.identity.PasswordPolicy.Reason.class));
        enums.forEach((schema, type) -> assertThat((List<String>) schemas.get(schema).get("enum")).as(schema)
                .containsExactly(names(type)));
        var levels = (Map<String, String>) schemas.get("MedicalCondition").get("x-alert-levels");
        for (MedicalCondition condition : MedicalCondition.values()) {
            assertThat(levels.get(condition.name())).as(condition.name()).isEqualTo(condition.level().name());
        }
        assertThat(levels).hasSize(MedicalCondition.values().length);
        // The interview rework (D80): which codes are only raised, which are sensitive, and what each question,
        // medicine class, and step is in the contract.
        assertThat((List<String>) schemas.get("ToothState").get("x-needs-treatment")).containsExactlyElementsOf(
                Arrays.stream(com.clinics.dental.ToothState.values()).filter(com.clinics.dental.ToothState::needsTreatment)
                        .map(Enum::name).toList());
        // Treatment plan (D90): the statuses whose estimates make up the remaining total.
        assertThat((List<String>) schemas.get("PlanStatus").get("x-pending")).containsExactlyElementsOf(
                Arrays.stream(com.clinics.plan.PlanStatus.values()).filter(com.clinics.plan.PlanStatus::pending)
                        .map(Enum::name).toList());
        // Diagnosis templates (D87): the field types are written in lower case in the template's JSON.
        assertThat((List<String>) schemas.get("DiagnosisFieldType").get("enum")).containsExactlyElementsOf(
                Arrays.stream(com.clinics.diagnosis.DiagnosisFieldType.values())
                        .map(com.clinics.diagnosis.DiagnosisFieldType::code).toList());
        var condition = schemas.get("MedicalCondition");
        assertThat((List<String>) condition.get("x-derived-only")).containsExactlyElementsOf(
                Arrays.stream(MedicalCondition.values()).filter(code -> !code.tickable()).map(Enum::name).toList());
        assertThat((List<String>) condition.get("x-sensitive")).containsExactlyInAnyOrderElementsOf(
                Arrays.stream(MedicalCondition.values()).filter(MedicalCondition::sensitive).map(Enum::name).toList());
        var question = schemas.get("MedicalQuestion");
        assertThat((Map<String, String>) question.get("x-raises")).isEqualTo(Arrays.stream(MedicalInterview.Question.values())
                .filter(value -> value.raises() != null)
                .collect(java.util.stream.Collectors.toMap(Enum::name, value -> value.raises().name())));
        assertThat((List<String>) question.get("x-detail")).containsExactlyElementsOf(Arrays.stream(MedicalInterview.Question.values())
                .filter(MedicalInterview.Question::detailAllowed).map(Enum::name).toList());
        assertThat((List<String>) question.get("x-female-only")).containsExactlyElementsOf(Arrays.stream(MedicalInterview.Question.values())
                .filter(MedicalInterview.Question::femaleOnly).map(Enum::name).toList());
        assertThat((Map<String, String>) schemas.get("MedicineClass").get("x-raises")).isEqualTo(
                Arrays.stream(MedicalInterview.MedicineClass.values()).filter(value -> value.raises() != null)
                        .collect(java.util.stream.Collectors.toMap(Enum::name, value -> value.raises().name())));
        assertThat(((Map<String, Object>) schemas.get("MedicalAnswers").get("properties")).keySet())
                .containsExactly(names(MedicalInterview.Question.class));
        assertThat(((Map<String, Object>) schemas.get("MedicalSteps").get("properties")).keySet())
                .containsExactly(names(MedicalInterview.Step.class));
        assertThat(((Map<String, Object>) schemas.get("MedicalAllergy").get("properties")).keySet())
                .containsExactly("class", "reaction", "severity", "note");
        assertThat(((Map<String, Object>) schemas.get("MedicalMedicine").get("properties")).keySet())
                .containsExactly("class", "name", "dose", "frequency");
        var appointment = (Map<String, Map<String, Object>>) schemas.get("Appointment").get("properties");
        assertThat((List<String>) appointment.get("status").get("enum"))
                .containsExactly(names(AppointmentService.ArrivalStatus.class));
        var draftFields = (Map<String, Map<String, Object>>) schemas.get("AssistantDraftFields").get("properties");
        assertThat((List<String>) draftFields.get("section").get("enum"))
                .containsExactly(names(com.clinics.assistant.RecordSection.class));
        var result = (Map<String, Map<String, Object>>) schemas.get("AssistantResult").get("properties");
        assertThat((List<String>) result.get("status").get("enum")).containsExactly(names(AssistantDtos.Status.class));
        assertThat((List<String>) result.get("reason").get("enum")).containsExactly(names(AssistantDtos.Reason.class));
    }

    /** D61: an email or a phone, and a PIN whose shape the PIN policy answers, not the schema's length limits. */
    @Test
    @SuppressWarnings("unchecked")
    void registrationMatchesTheJavaRecordsAndLeavesThePinToThePinPolicy() throws Exception {
        Map<String, Object> specification;
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            specification = new Yaml(new SafeConstructor(new LoaderOptions())).load(input);
        }
        var operation = (Map<String, Object>) ((Map<String, Map<String, Object>>) specification.get("paths"))
                .get("/api/auth/register").get("post");
        Map<String, Object> request = jsonSchema((Map<String, Object>) operation.get("requestBody"));
        var properties = (Map<String, Map<String, Object>>) request.get("properties");
        assertThat(properties.keySet()).containsExactlyInAnyOrder(components(RegistrationService.Registration.class));
        assertThat((List<String>) request.get("required")).as("an email or a phone, so neither is required by the schema")
                .containsExactlyInAnyOrder("name", "password", "clinicName", "timezone");
        assertThat(properties.get("password")).doesNotContainKey("minLength").containsEntry("maxLength", 72);
        assertThat(properties.get("name")).as("D63: required, 1 to 80 characters").containsEntry("minLength", 1)
                .containsEntry("maxLength", 80);
        var created = (Map<String, Object>) ((Map<String, Object>) operation.get("responses")).get("201");
        Map<String, Object> response = jsonSchema(created);
        assertThat(((Map<String, Object>) response.get("properties")).keySet())
                .containsExactlyInAnyOrder(components(RegistrationService.RegisteredDoctor.class));

        var change = (Map<String, Map<String, Object>>) jsonSchema((Map<String, Object>) ((Map<String, Object>)
                ((Map<String, Map<String, Object>>) specification.get("paths")).get("/api/auth/password").get("post"))
                .get("requestBody")).get("properties");
        assertThat(change.get("newPassword")).doesNotContainKey("minLength");
    }

    /** D92: the administrators and trusted phones the admin app reads are exactly the records the server sends. */
    @Test
    @SuppressWarnings("unchecked")
    void administratorAndDeviceSchemasMatchTheJavaRecords() throws Exception {
        Map<String, Object> specification;
        try (InputStream input = Files.newInputStream(Path.of("openapi.yaml"))) {
            specification = new Yaml(new SafeConstructor(new LoaderOptions())).load(input);
        }
        var schemas = (Map<String, Map<String, Object>>) ((Map<String, Object>) specification.get("components")).get("schemas");
        assertThat(((Map<String, Object>) schemas.get("AdminSummary").get("properties")).keySet())
                .containsExactlyInAnyOrder(components(com.clinics.admin.AdminUsers.Summary.class));
        assertThat(((Map<String, Map<String, Object>>) schemas.get("AdminSummary").get("properties")).get("status").get("enum"))
                .isEqualTo(List.of("ACTIVE", "DISABLED"));
        assertThat(((Map<String, Object>) schemas.get("AdminDevice").get("properties")).keySet())
                .containsExactlyInAnyOrder(components(com.clinics.admin.AdminDevices.Device.class));
        assertThat(((Map<String, Object>) schemas.get("AdminDeviceChallenge").get("properties")).keySet())
                .containsExactlyInAnyOrder(components(com.clinics.admin.AdminDevices.Challenge.class));
        var paths = (Map<String, Map<String, Object>>) specification.get("paths");
        assertThat(paths.keySet()).contains("/admin/api/admins", "/admin/api/admins/{id}/disable", "/admin/api/admins/{id}/enable",
                "/admin/api/devices", "/admin/api/devices/{id}", "/admin/api/auth/device/challenge", "/admin/api/auth/device/login",
                "/admin/api/auth/device/step-up", "/admin/api/auth/password/initial");
        // The two routes that take no token are the only new ones that say so.
        for (String open : List.of("/admin/api/auth/device/challenge", "/admin/api/auth/device/login")) {
            assertThat((List<?>) ((Map<String, Object>) paths.get(open).get("post")).get("security")).as(open).isEmpty();
        }
    }

    @SuppressWarnings("unchecked")
    private static Map<String, Object> jsonSchema(Map<String, Object> body) {
        var content = (Map<String, Map<String, Object>>) body.get("content");
        return (Map<String, Object>) content.get("application/json").get("schema");
    }

    private static String[] components(Class<? extends Record> type) {
        return Arrays.stream(type.getRecordComponents()).map(java.lang.reflect.RecordComponent::getName).toArray(String[]::new);
    }

    private static String[] names(Class<? extends Enum<?>> type) {
        return Arrays.stream(type.getEnumConstants()).map(Enum::name).toArray(String[]::new);
    }

    private void resolveReferences(Object node, Map<String, Object> root) {
        if (node instanceof Map<?, ?> map) {
            if (map.get("$ref") instanceof String reference) {
                assertThat(reference).startsWith("#/");
                Object target = root;
                for (String part : reference.substring(2).split("/")) {
                    assertThat(target).isInstanceOf(Map.class);
                    target = ((Map<?, ?>) target).get(part);
                    assertThat(target).as("Reference %s", reference).isNotNull();
                }
            }
            map.values().forEach(child -> resolveReferences(child, root));
        } else if (node instanceof Iterable<?> children) {
            children.forEach(child -> resolveReferences(child, root));
        }
    }
}
