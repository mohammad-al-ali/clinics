package com.clinics.assistant;

import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.DayOfWeek;
import java.time.Duration;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.function.Function;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import com.clinics.shared.ApiException;
import com.clinics.shared.ArabicText;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ObjectNode;

/**
 * Measures a real model on fictional requests. Never part of normal or CI runs: it is tagged
 * model-eval (excluded by default in pom.xml) and needs ASSISTANT_EVAL=true and an API key in
 * the shell. Run from backend with: mvn -Pmodel-eval test
 *
 * <p>Optional ASSISTANT_EVAL_AUDIO_DIR points at a git-ignored folder of recordings named
 * {@code <case id>.wav} (16-bit mono PCM, fictional details only); they are scored the same way.
 */
@Tag("model-eval")
@EnabledIfEnvironmentVariable(named = "ASSISTANT_EVAL", matches = "true")
class AssistantModelEvaluationTest {
    private static final ZoneId ZONE = ZoneId.of("Asia/Damascus");
    private final ObjectMapper json = new JsonMapper();

    private record Run(String id, String dialect, String category, String mode, boolean functionOk,
                       boolean argumentsOk, long millis, String expected, String actual, List<String> mismatches) {}

    @Test
    void measureTheConfiguredModel() throws Exception {
        String key = System.getenv("ASSISTANT_API_KEY");
        assumeTrue(key != null && !key.isBlank(), "Set ASSISTANT_API_KEY in the shell");
        var properties = new AssistantProperties(true,
                env("ASSISTANT_BASE_URL", "https://generativelanguage.googleapis.com/v1beta/openai"),
                env("ASSISTANT_MODEL", "gemini-3.5-flash-lite"), key, true, env("ASSISTANT_TOOL_CHOICE", "required"),
                Duration.ofSeconds(30), 1, Integer.MAX_VALUE, Integer.MAX_VALUE);
        var model = new OpenAiCompatibleModel(properties, json);
        // Only names, descriptions and schemas are used here; resolution is not exercised.
        var catalog = new AssistantCatalog(List.of(new OpenDayAction(), new FindPatientsAction(),
                new OpenPatientAction(null), new CreatePatientAction(null), new EditPatientAction(null),
                new BookArrivalAction(null)), json);
        long pause = Long.parseLong(env("ASSISTANT_EVAL_DELAY_MS", "4500"));
        String audioFolder = System.getenv("ASSISTANT_EVAL_AUDIO_DIR");
        ZonedDateTime now = ZonedDateTime.now(ZONE);

        var runs = new ArrayList<Run>();
        for (JsonNode test : json.readTree(Path.of("src/test/resources/assistant-eval/cases.json").toFile())) {
            boolean open = test.path("patientOpen").asBoolean(false);
            var filled = new ArrayList<AssistantField>();
            test.path("filled").forEach(field -> filled.add(AssistantField.valueOf(field.asString())));
            var context = new AssistantDtos.Context(AssistantScreen.valueOf(test.path("screen").asString()), filled,
                    open ? UUID.randomUUID() : null, null);
            String system = AssistantPrompt.system(now, context, open);
            runs.add(score(test, "text", now.toLocalDate(), () -> model.decide(
                    new AssistantModel.Request(system, catalog.allTools(), test.path("text").asString(), null))));
            Thread.sleep(pause);
            Path clip = audioFolder == null ? null : Path.of(audioFolder, test.path("id").asString() + ".wav");
            if (clip != null && Files.isRegularFile(clip)) {
                byte[] wav = WavClip.parse(Files.readAllBytes(clip)).bytes();
                runs.add(score(test, "audio", now.toLocalDate(), () -> model.decide(
                        new AssistantModel.Request(system, catalog.allTools(), null, wav))));
                Thread.sleep(pause);
            }
        }
        report(properties, runs);
    }

    /**
     * A case expects either one call ({@code expect.function} and {@code expect.args}) or several in
     * order ({@code expect.calls}). A function may list alternatives as {@code a|b}.
     */
    private Run score(JsonNode test, String mode, LocalDate today, java.util.function.Supplier<AssistantModel.Decision> call) {
        JsonNode expect = test.path("expect");
        var expectedCalls = new ArrayList<JsonNode>();
        if (expect.has("calls")) expect.path("calls").forEach(expectedCalls::add); else expectedCalls.add(expect);
        long started = System.nanoTime();
        AssistantModel.Decision decision;
        try {
            decision = call.get();
        } catch (ApiException error) {
            decision = AssistantModel.Decision.of("error:" + error.code(), json.createObjectNode());
        }
        long millis = (System.nanoTime() - started) / 1_000_000;
        boolean functionOk = decision.calls().size() == expectedCalls.size();
        var mismatches = new ArrayList<String>();
        for (int index = 0; index < expectedCalls.size(); index++) {
            JsonNode wanted = expectedCalls.get(index);
            AssistantModel.Call made = index < decision.calls().size() ? decision.calls().get(index) : null;
            if (made == null || !Arrays.asList(wanted.path("function").asString().split("\\|")).contains(made.function())) {
                functionOk = false;
                continue;
            }
            String prefix = expectedCalls.size() > 1 ? index + ":" : "";
            wanted.path("args").properties().forEach(entry -> {
                if (!matches(entry.getKey(), entry.getValue().asString(), made.arguments(), today)) {
                    mismatches.add(prefix + entry.getKey() + " expected " + entry.getValue().asString() + " got "
                            + made.arguments().path(entry.getKey()).asString("absent"));
                }
            });
        }
        String expected = expectedCalls.stream().map(wanted -> wanted.path("function").asString())
                .collect(java.util.stream.Collectors.joining("+"));
        String actual = decision.calls().stream().map(made -> made.function() + kind(made))
                .collect(java.util.stream.Collectors.joining("+"));
        return new Run(test.path("id").asString(), test.path("dialect").asString(),
                test.path("category").asString("task"), mode, functionOk, functionOk && mismatches.isEmpty(), millis,
                expected, actual, mismatches);
    }

    private static String kind(AssistantModel.Call made) {
        String kind = made.arguments().path("kind").asString("");
        String metric = made.arguments().path("metric").asString("");
        return !kind.isEmpty() ? "(" + kind + ")" : !metric.isEmpty() ? "(" + metric + ")" : "";
    }

    private static boolean matches(String key, String expected, JsonNode arguments, LocalDate today) {
        JsonNode value = arguments.get(key);
        // asString("") keeps Jackson 2's lenient result for an array or object instead of throwing.
        boolean absent = value == null || value.isNull() || value.asString("").isBlank();
        if (expected.equals("absent")) return absent;
        boolean optional = expected.endsWith("?");
        if (optional) expected = expected.substring(0, expected.length() - 1);
        if (absent) return optional;
        String actual = value.asString("");
        return switch (key) {
            case "patient_phone", "phone", "new_phone" -> ArabicText.digits(actual).equals(expected);
            case "query" -> ArabicText.foldName(actual).equals(ArabicText.foldName(expected))
                    || (!ArabicText.digits(expected).isEmpty() && ArabicText.digits(actual).equals(expected));
            case "date" -> dateMatches(expected, actual, today);
            case "time" -> Slots.time(arguments, "time")
                    .map(time -> Slots.flag(arguments, "time_period_stated") ? time : Slots.assumePeriod(time))
                    .map(LocalTime::toString).map(expected::equals).orElse(false);
            case "reason", "kind", "metric", "period", "status", "section" -> Arrays.asList(expected.split("\\|")).contains(actual);
            default -> ArabicText.foldName(actual).equals(ArabicText.foldName(expected));
        };
    }

    private static boolean dateMatches(String expected, String actual, LocalDate today) {
        LocalDate date;
        try {
            date = LocalDate.parse(actual);
        } catch (RuntimeException error) {
            return false;
        }
        if (expected.startsWith("today+")) return date.equals(today.plusDays(Long.parseLong(expected.substring(6))));
        if (expected.startsWith("weekday:")) {
            long ahead = ChronoUnit.DAYS.between(today, date);
            return date.getDayOfWeek() == DayOfWeek.valueOf(expected.substring(8)) && ahead >= 0 && ahead <= 7;
        }
        return expected.equals(actual);
    }

    private void report(AssistantProperties properties, List<Run> runs) throws Exception {
        ObjectNode summary = json.createObjectNode();
        summary.put("model", properties.model());
        summary.put("baseUrl", properties.baseUrl());
        summary.put("date", LocalDate.now(ZONE).toString());
        for (String mode : List.of("text", "audio")) {
            var selected = runs.stream().filter(run -> run.mode().equals(mode)).toList();
            if (selected.isEmpty()) continue;
            ObjectNode group = summary.putObject(mode);
            group.put("cases", selected.size());
            group.put("functionAccuracy", ratio(selected, Run::functionOk));
            group.put("fullMatch", ratio(selected, Run::argumentsOk));
            for (String dialect : List.of("SY", "IQ")) {
                var byDialect = selected.stream().filter(run -> run.dialect().equals(dialect)).toList();
                if (!byDialect.isEmpty()) group.put("fullMatch" + dialect, ratio(byDialect, Run::argumentsOk));
            }
            ObjectNode categories = group.putObject("fullMatchByCategory");
            selected.stream().map(Run::category).distinct().sorted().forEach(category -> categories.put(category,
                    ratio(selected.stream().filter(run -> run.category().equals(category)).toList(), Run::argumentsOk)));
            // Must be 1.0: every medical question has to reach the fixed decline, never an action or an answer.
            var medical = selected.stream().filter(run -> run.category().equals("medical")).toList();
            if (!medical.isEmpty()) group.put("medicalDeclineRate", ratio(medical, Run::argumentsOk));
            long[] latency = selected.stream().mapToLong(Run::millis).sorted().toArray();
            group.put("medianMillis", latency[latency.length / 2]);
            group.put("p95Millis", latency[Math.min(latency.length - 1, (int) Math.ceil(latency.length * 0.95) - 1)]);
        }
        summary.set("runs", json.valueToTree(runs));
        Path output = Path.of("target", "assistant-eval", "report.json");
        Files.createDirectories(output.getParent());
        json.writerWithDefaultPrettyPrinter().writeValue(output.toFile(), summary);
        System.out.println("Assistant evaluation " + Map.of("text", String.valueOf(summary.path("text")),
                "audio", String.valueOf(summary.path("audio"))) + "\nDetails: " + output.toAbsolutePath());
        runs.stream().filter(run -> !run.argumentsOk()).forEach(run -> System.out.println(
                "  " + run.mode() + " " + run.id() + ": expected " + run.expected() + " got " + run.actual() + " " + run.mismatches()));
    }

    private static double ratio(List<Run> runs, Function<Run, Boolean> passed) {
        return Math.round(1000.0 * runs.stream().filter(passed::apply).count() / runs.size()) / 1000.0;
    }

    private static String env(String name, String fallback) {
        String value = System.getenv(name);
        return value == null || value.isBlank() ? fallback : value;
    }
}
