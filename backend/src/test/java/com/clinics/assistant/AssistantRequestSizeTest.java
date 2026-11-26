package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * Measures the size of a model request, serialised as the adapter sends it: first one request
 * with the full production catalogue, then every evaluation case with the functions the selector
 * offers for it, beside the same case with every function. No database, network, or API key. It
 * writes target/assistant-eval/request-size.json and deliberately asserts no sizes, so changing
 * the prompt, a function or a trigger word does not need a change here.
 */
class AssistantRequestSizeTest {
    private static final List<String> ACTIONS = List.of("book_arrival", "change_appointment_status", "create_patient",
            "edit_patient", "fill_medical_history", "find_patients", "open_day", "open_patient", "open_statistics",
            "record_payment", "record_visit", "reschedule_appointment");
    private static final String TRANSCRIPT = "احجز لليلى حسن بكرا الساعة عشرة ونص الصبح";
    private final ObjectMapper json = new JsonMapper();

    private record ToolSize(String name, int jsonChars) {}

    @Test
    void writesTheSizeOfAFullTextRequestAndOfEveryEvaluationCase() throws Exception {
        // The production defaults for the model, tool choice and reply cap; the endpoint and key are never used.
        var properties = new AssistantProperties(true, "http://127.0.0.1:9/v1", "gemini-3.5-flash-lite", "unused", true,
                "required", Duration.ofSeconds(15), 600, 3, 10, 300);
        ZonedDateTime now = ZonedDateTime.of(2026, 11, 21, 10, 0, 0, 0, ZoneId.of("Asia/Damascus"));
        var context = new AssistantDtos.Context(AssistantScreen.TODAY, List.of(), null, null);
        AssistantCatalog catalog = ProductionCatalog.build(json);
        var selector = new ToolSelector(catalog);
        var adapter = new OpenAiCompatibleModel(properties, json);
        AssistantModel.Request full = AssistantService.modelRequest(catalog.allTools(), now, context, false, TRANSCRIPT, null);

        ObjectNode body = adapter.body(full);
        String sent = json.writeValueAsString(body);
        var sizes = new ArrayList<ToolSize>();
        for (JsonNode tool : body.path("tools")) {
            sizes.add(new ToolSize(tool.path("function").path("name").asString(), json.writeValueAsString(tool).length()));
        }
        sizes.sort(Comparator.comparingInt(ToolSize::jsonChars).reversed().thenComparing(ToolSize::name));

        ObjectNode report = json.createObjectNode();
        report.put("model", properties.model());
        report.put("clinicNow", now.toString());
        report.put("screen", context.screen().name());
        report.put("transcriptChars", TRANSCRIPT.length());
        report.put("systemPromptChars", full.system().length());
        report.put("contextChars", full.context().length());
        report.put("toolsJsonChars", json.writeValueAsString(body.path("tools")).length());
        report.put("bodyChars", sent.length());
        report.put("bodyUtf8Bytes", sent.getBytes(StandardCharsets.UTF_8).length);
        report.put("toolCount", sizes.size());
        report.set("tools", json.valueToTree(sizes));

        // Each evaluation case as production would send it, with every function and with the selector.
        var all = new ArrayList<Integer>();
        var selected = new ArrayList<Integer>();
        var offeredCounts = new ArrayList<Integer>();
        ArrayNode cases = json.createArrayNode();
        for (JsonNode test : json.readTree(Path.of("src/test/resources/assistant-eval/cases.json").toFile())) {
            boolean open = test.path("patientOpen").asBoolean(false);
            var filled = new ArrayList<AssistantField>();
            test.path("filled").forEach(field -> filled.add(AssistantField.valueOf(field.asString())));
            var screen = new AssistantDtos.Context(AssistantScreen.valueOf(test.path("screen").asString()), filled,
                    open ? UUID.randomUUID() : null, null);
            String text = test.path("text").asString();
            List<AssistantModel.Tool> offered = selector.select(text, screen.screen());
            int allChars = chars(adapter, AssistantService.modelRequest(catalog.allTools(), now, screen, open, text, null));
            int selectedChars = chars(adapter, AssistantService.modelRequest(offered, now, screen, open, text, null));
            all.add(allChars);
            selected.add(selectedChars);
            offeredCounts.add(offered.size());
            cases.addObject().put("id", test.path("id").asString()).put("toolsOffered", offered.size())
                    .put("bodyCharsAllTools", allChars).put("bodyCharsSelected", selectedChars);
        }
        ObjectNode selection = report.putObject("selection");
        selection.put("caseCount", cases.size());
        selection.put("medianToolsOffered", median(offeredCounts));
        selection.putObject("bodyCharsAllTools").put("median", median(all)).put("total", total(all));
        selection.putObject("bodyCharsSelected").put("median", median(selected)).put("total", total(selected));
        selection.set("cases", cases);

        Path output = Path.of("target", "assistant-eval", "request-size.json");
        Files.createDirectories(output.getParent());
        json.writerWithDefaultPrettyPrinter().writeValue(output.toFile(), report);

        JsonNode written = json.readTree(output.toFile());
        assertThat(written.path("bodyChars").asInt()).isPositive();
        assertThat(written.path("tools").valueStream().map(tool -> tool.path("name").asString()).toList())
                .containsAll(ACTIONS)
                .contains(AssistantCatalog.QUESTION, AssistantCatalog.ASK_CLARIFICATION, AssistantCatalog.REPLY);
        assertThat(written.path("selection").path("cases")).isNotEmpty();
        assertThat(written.path("selection").path("bodyCharsSelected").path("total").asInt())
                .isBetween(1, written.path("selection").path("bodyCharsAllTools").path("total").asInt());
    }

    private int chars(OpenAiCompatibleModel adapter, AssistantModel.Request request) {
        return json.writeValueAsString(adapter.body(request)).length();
    }

    private static int median(List<Integer> values) {
        return values.stream().sorted().toList().get(values.size() / 2);
    }

    private static int total(List<Integer> values) {
        return values.stream().mapToInt(Integer::intValue).sum();
    }
}
