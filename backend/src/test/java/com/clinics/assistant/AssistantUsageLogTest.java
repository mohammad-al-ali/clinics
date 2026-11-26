package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import com.clinics.assistant.AssistantModel.Call;
import com.clinics.assistant.AssistantModel.Decision;
import com.clinics.assistant.AssistantModel.Usage;
import com.clinics.identity.ClinicContext;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/**
 * The request log line carries the token counts and still none of the request. A greeting needs
 * no clinic data, so this runs without a database; the collaborators that read records are null.
 */
@ExtendWith(OutputCaptureExtension.class)
class AssistantUsageLogTest {
    private static final String SAID = "مرحبا دكتور";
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
    void logsUnknownRatherThanZeroWhenTheProviderReportedNoUsage(CapturedOutput output) {
        ask(Usage.UNKNOWN);
        assertThat(output.getAll()).contains("promptTokens=unknown completionTokens=unknown cachedTokens=unknown")
                .doesNotContain("Tokens=0", "Tokens=-1", "مرحبا");
    }

    private void ask(Usage usage) {
        var arguments = json.createObjectNode().put("kind", "GREETING").put("heard", SAID);
        var model = new AssistantModel() {
            @Override public boolean available() { return true; }
            @Override public boolean acceptsAudio() { return false; }
            @Override public Decision decide(Request request) {
                return new Decision(List.of(new Call(AssistantCatalog.REPLY, arguments)), usage);
            }
        };
        var properties = new AssistantProperties(true, "http://127.0.0.1:9/v1", "test-model", "unused", false,
                "required", Duration.ofSeconds(2), 600, 3, 10, 300);
        var catalog = ProductionCatalog.build(json);
        var service = new AssistantService(catalog, new ToolSelector(catalog), model, new AssistantLimits(properties),
                null, null, null);
        var clinic = new ClinicContext.Clinic("clinic", "doctor", "عيادة تجريبية", "Asia/Damascus");
        var context = new AssistantDtos.Context(AssistantScreen.TODAY, List.of(), null, null);
        var result = service.fromText(clinic, new AssistantDtos.TextRequest(UUID.randomUUID(), SAID, context, null));
        assertThat(result.answer().kind()).isEqualTo(AssistantDtos.AnswerKind.GREETING);
    }
}
