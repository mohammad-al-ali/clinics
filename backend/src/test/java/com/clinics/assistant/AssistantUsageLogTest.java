package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.UUID;
import java.util.function.Function;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import com.clinics.assistant.AssistantModel.Call;
import com.clinics.assistant.AssistantModel.Decision;
import com.clinics.assistant.AssistantModel.Usage;
import com.clinics.identity.Actor;
import com.clinics.identity.ClinicContext;
import com.clinics.identity.Role;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * The request log line carries the token counts and still none of the request. A greeting needs
 * no clinic data, so this runs without a database; the collaborators that read records are null.
 * The model's greeting is one the rules do not read; a request a rule answers logs mode rule and
 * no counts at all.
 */
@ExtendWith(OutputCaptureExtension.class)
class AssistantUsageLogTest {
    private static final String SAID = "مرحبا دكتور، شو الأخبار";
    private static final String RULE = "مرحبا دكتور";
    private static final Actor CLINIC = new Actor(new ClinicContext.Clinic("clinic", "doctor", "عيادة تجريبية",
            "Asia/Damascus"), "doctor", Role.DOCTOR, null, java.util.Set.of());
    private static final AssistantDtos.Context CONTEXT = new AssistantDtos.Context(AssistantScreen.TODAY, List.of(),
            null, null);
    private final ObjectMapper json = new JsonMapper();

    @Test
    void logsTokenCountsAndNeverTheRequest(CapturedOutput output) {
        ask(new Usage(4321, 37, 4400, 4096));
        // A greeting holds no trigger word, so every function was offered. The log has the count only.
        assertThat(output.getAll()).contains("mode=text tools=15 function=reply status=ANSWER kind=GREETING")
                .contains("promptTokens=4321 completionTokens=37 cachedTokens=4096")
                .doesNotContain("مرحبا", "دكتور");
    }

    @Test
    void aRequestARuleAnswersLogsModeRuleAndNoCountsThatLookMeasured(CapturedOutput output) {
        var result = service(request -> {
            throw new AssertionError("A rule-matched request must not reach the model");
        }).fromText(CLINIC, new AssistantDtos.TextRequest(UUID.randomUUID(), RULE, CONTEXT, null));
        assertThat(result.answer().kind()).isEqualTo(AssistantDtos.AnswerKind.GREETING);
        assertThat(result.heard()).isEqualTo(RULE);
        assertThat(output.getAll()).contains("mode=rule tools=none function=reply status=ANSWER kind=GREETING")
                .contains("promptTokens=unknown completionTokens=unknown cachedTokens=unknown")
                .doesNotContain("mode=text", "tools=0", "Tokens=0", "Tokens=-1", "مرحبا", "دكتور");
    }

    @Test
    void logsUnknownRatherThanZeroWhenTheProviderReportedNoUsage(CapturedOutput output) {
        ask(Usage.UNKNOWN);
        assertThat(output.getAll()).contains("promptTokens=unknown completionTokens=unknown cachedTokens=unknown")
                .doesNotContain("Tokens=0", "Tokens=-1", "مرحبا");
    }

    private void ask(Usage usage) {
        var arguments = json.createObjectNode().put("kind", "GREETING").put("heard", SAID);
        var result = service(request -> new Decision(List.of(new Call(AssistantCatalog.REPLY, arguments)), usage))
                .fromText(CLINIC, new AssistantDtos.TextRequest(UUID.randomUUID(), SAID, CONTEXT, null));
        assertThat(result.answer().kind()).isEqualTo(AssistantDtos.AnswerKind.GREETING);
    }

    private AssistantService service(Function<AssistantModel.Request, Decision> decide) {
        var model = new AssistantModel() {
            @Override public boolean available() { return true; }
            @Override public boolean acceptsAudio() { return false; }
            @Override public Decision decide(Request request) { return decide.apply(request); }
        };
        var properties = new AssistantProperties(true, "http://127.0.0.1:9/v1", "test-model", "unused", false,
                "required", Duration.ofSeconds(2), 600, 3, 10, 300);
        var catalog = ProductionCatalog.build(json);
        return new AssistantService(catalog, new ToolSelector(catalog), model, new AssistantLimits(properties),
                null, null, null);
    }
}
