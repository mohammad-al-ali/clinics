package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.MethodSource;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ObjectNode;

/**
 * The selector may only leave functions out when the wanted one stays in. Every evaluation case
 * and every request the integration tests script must still be offered the function it expects;
 * this is the safety net for changing a trigger word. No database, network, or API key.
 */
class ToolSelectorTest {
    private static final ObjectMapper JSON = new JsonMapper();
    private static final AssistantCatalog CATALOG = ProductionCatalog.build(JSON);
    private static final ToolSelector SELECTOR = new ToolSelector(CATALOG);
    private static final List<String> BUILT_IN = List.of(AssistantCatalog.QUESTION, AssistantCatalog.ASK_CLARIFICATION,
            AssistantCatalog.REPLY);

    static Stream<Arguments> evaluationCases() throws Exception {
        var cases = new ArrayList<Arguments>();
        for (JsonNode test : JSON.readTree(Path.of("src/test/resources/assistant-eval/cases.json").toFile())) {
            JsonNode expect = test.path("expect");
            var functions = new ArrayList<String>();
            if (expect.has("calls")) {
                expect.path("calls").forEach(call -> functions.add(call.path("function").asString()));
            } else {
                functions.add(expect.path("function").asString());
            }
            cases.add(Arguments.of(test.path("id").asString(), test.path("screen").asString(), test.path("text").asString(),
                    functions));
        }
        return cases.stream();
    }

    @ParameterizedTest(name = "{0}")
    @MethodSource("evaluationCases")
    void everyEvaluationCaseIsOfferedTheFunctionsItExpects(String id, String screen, String text, List<String> functions) {
        List<String> offered = offered(text, screen);
        assertThat(offered).as(id).containsAll(BUILT_IN);
        // "a|b" means either is right, so both must be there for the model to choose from.
        for (String function : functions) assertThat(offered).as(id).containsAll(Arrays.asList(function.split("\\|")));
    }

    /**
     * The requests AssistantIntegrationTest scripts, with the function its model returns. That
     * test needs MySQL; this keeps its requests reachable when a trigger word changes.
     */
    @ParameterizedTest(name = "{1} on {0}")
    @CsvSource(delimiter = '|', textBlock = """
            TODAY          | احجز لنور سالم الساعة ٤ | book_arrival
            TODAY          | احجز لسامر جديد | book_arrival
            TODAY          | افتح ملف فاطمة على | open_patient
            TODAY          | افتح ملف صاحب الرقم ٠٩٤٤١٢٣٤٥٦ | open_patient
            TODAY          | سجل مريضة جديدة اسمها لينا حسن عمرها 34 من المزة معلمة عرفتنا من فيسبوك | create_patient
            PATIENT_RECORD | مواليدها 1988 شهر 3 يوم 12 وصارت ساكنة بالمنصور | edit_patient
            PATIENT_RECORD | عندها سكري وبتاخد مميع | fill_medical_history
            PATIENT_RECORD | هل عندها حساسية؟ | answer_clinic_question
            TODAY          | سامي يوسف ما إجا | change_appointment_status
            TODAY          | أجّل موعد ليلى حسن للساعة خمسة المسا | reschedule_appointment
            TODAY          | سجّل زيارة لليلى حسن: حشوة على ستة وأربعين | record_visit
            TODAY          | فرجيني زيارات ليلى حسن | open_patient
            TODAY          | سجّل دفعة لليلى حسن | record_payment
            TODAY          | كم باقي على ليلى حسن | answer_clinic_question
            TODAY          | فرجيني إحصاءات الشهر الماضي | open_statistics
            TODAY          | افتح الإحصاءات | open_statistics
            PATIENT_RECORD | غيّر رقمها لـ 0933000000 | edit_patient
            TODAY          | غير رقم وفاء | edit_patient
            TODAY          | اطبع فاتورة | reply
            TODAY          | ليلى | ask_clarification
            TODAY          | مواعيد اليوم | open_day
            TODAY          | سجل مريض جديد وفاء ناصر | create_patient
            TODAY          | متى آخر زيارة لوفاء ناصر | answer_clinic_question
            TODAY          | قلي شو الأشياء اللي بتعرف تساعدني فيها بالعيادة | reply
            TODAY          | مرحبا، احجز لسامر بكرا الساعة عشرة وافتحلي ملف ليلى | reply+book_arrival+open_patient
            TODAY          | كم زيارة صار مبارح؟ | answer_clinic_question
            PATIENT_RECORD | إيمتى آخر مرة إجت؟ | answer_clinic_question
            """)
    void everyScriptedIntegrationRequestIsOfferedItsFunction(String screen, String text, String functions) {
        assertThat(offered(text, screen)).as(text).containsAll(Arrays.asList(functions.split("\\+")));
    }

    /** Phrasings outside the evaluation set whose function sits in a different group than their loudest word. */
    @ParameterizedTest(name = "{1} on {0}")
    @CsvSource(delimiter = '|', textBlock = """
            TODAY          | فرجيني مواعيد ليلى حسن | open_patient
            TODAY          | ليلى حسن بكرا الساعة عشرة تنظيف | book_arrival
            BOOKING_CREATE | لتنظيف | book_arrival
            VISIT_CREATE   | وخمسين ألف ليرة | record_visit
            TODAY          | غيّر وقت ليلى للخميس | reschedule_appointment
            TODAY          | ليلى دفعت ووصلت | change_appointment_status
            TODAY          | افتح ملف جديد لمريض اسمه سامر | create_patient
            TODAY          | عطيه دور بكرا الساعة خمسة | book_arrival
            TODAY          | سجّل إنه علي كاظم بياخد وارفارين | fill_medical_history
            TODAY          | كنسل ليلى حسن بكرا | change_appointment_status
            """)
    void aWordSharedByTwoTasksKeepsBoth(String screen, String text, String function) {
        assertThat(offered(text, screen)).as(text).contains(function);
    }

    /** Words that only look like a trigger must not narrow the request. */
    @ParameterizedTest(name = "{0}")
    @CsvSource(delimiter = '|', textBlock = """
            عمره أربعين وساكن بالموصل
            محتاج مساعدة
            المريض الصغير خايف
            ساكنة بالربوة
            ليلى حسن
            الرقم صفر تسعة أربعة أربعة
            شو عندي بكرا
            إجا مريض اسمه سامر خليل رقمه صفر تسعة أربعة أربعة
            شو باقي عندي اليوم
            المراجع علي كاظم خلّص
            حضّر كل شي لبكرا
            """)
    void lookAlikeWordsAndGeneralWordsOfferEverything(String text) {
        assertThat(ToolSelector.groupsHeard(text)).as(text).isEmpty();
        assertThat(offered(text, "PATIENT_RECORD")).hasSameSizeAs(CATALOG.allTools());
    }

    @Test
    void audioAndRequestsThatTouchMostGroupsOfferEverything() {
        assertThat(SELECTOR.select(null, AssistantScreen.TODAY)).isEqualTo(CATALOG.allTools());
        assertThat(SELECTOR.select("", AssistantScreen.TODAY)).isEqualTo(CATALOG.allTools());
        String everything = "احجز موعد وافتح ملف وغيّر الرقم وسجّل زيارة ودفعة وعندها سكري";
        assertThat(ToolSelector.groupsHeard(everything).size() * 2).isGreaterThan(ToolSelector.groupCount());
        assertThat(SELECTOR.select(everything, AssistantScreen.TODAY)).isEqualTo(CATALOG.allTools());
    }

    @Test
    void aNarrowedRequestKeepsCatalogueOrderAndLimitsTheClarificationOptions() {
        List<AssistantModel.Tool> offered = SELECTOR.select("ليلى حسن وصلت", AssistantScreen.TODAY);
        // The arrival, plus the action that fills the open screen, plus the three built-in functions.
        assertThat(offered).extracting(AssistantModel.Tool::name).containsExactly("change_appointment_status", "open_day",
                AssistantCatalog.QUESTION, AssistantCatalog.ASK_CLARIFICATION, AssistantCatalog.REPLY);
        JsonNode options = offered.get(3).parameters().path("properties").path("options").path("items").path("enum");
        assertThat(options.valueStream().map(JsonNode::asString).toList())
                .containsExactly("change_appointment_status", "open_day");
        // The functions themselves are the catalogue's own, unchanged.
        assertThat(CATALOG.allTools()).containsAll(offered.stream()
                .filter(tool -> !tool.name().equals(AssistantCatalog.ASK_CLARIFICATION)).toList());
        JsonNode all = CATALOG.allTools().stream().filter(tool -> tool.name().equals(AssistantCatalog.ASK_CLARIFICATION))
                .findFirst().orElseThrow().parameters().path("properties").path("options").path("items").path("enum");
        assertThat(all).hasSize(CATALOG.actions().size());
    }

    @Test
    void anActionNoGroupNamesIsAlwaysOffered() {
        var actions = new ArrayList<>(CATALOG.actions());
        actions.add(new UngroupedAction());
        var catalog = new AssistantCatalog(actions, JSON);
        assertThat(new ToolSelector(catalog).select("ليلى حسن وصلت", AssistantScreen.MORE))
                .extracting(AssistantModel.Tool::name).containsExactly("change_appointment_status", "send_reminder",
                        AssistantCatalog.QUESTION, AssistantCatalog.ASK_CLARIFICATION, AssistantCatalog.REPLY);
    }

    /** Every production action belongs to a group; otherwise it would ride along with every request. */
    @Test
    void everyProductionActionCanBeLeftOut() {
        assertThat(SELECTOR.select("فرجيني إحصاءات الشهر الماضي", AssistantScreen.MORE))
                .extracting(AssistantModel.Tool::name).containsExactly("open_statistics", AssistantCatalog.QUESTION,
                        AssistantCatalog.ASK_CLARIFICATION, AssistantCatalog.REPLY);
    }

    /** Writes how far the selector narrows the evaluation cases; asserts only that it does narrow. */
    @Test
    void narrowsMostEvaluationCasesAndReportsTheMedian() throws Exception {
        int all = CATALOG.allTools().size();
        ObjectNode report = JSON.createObjectNode();
        var counts = new ArrayList<Integer>();
        var notNarrowed = report.putArray("notNarrowed");
        var perCase = report.putArray("cases");
        for (JsonNode test : JSON.readTree(Path.of("src/test/resources/assistant-eval/cases.json").toFile())) {
            String text = test.path("text").asString();
            int offered = offered(text, test.path("screen").asString()).size();
            List<String> heard = ToolSelector.groupsHeard(text);
            counts.add(offered);
            perCase.addObject().put("id", test.path("id").asString()).put("toolsOffered", offered)
                    .put("groupsHeard", String.join("+", heard));
            if (offered == all) {
                notNarrowed.addObject().put("id", test.path("id").asString())
                        .put("why", heard.isEmpty() ? "no trigger word" : "more than half of the groups");
            }
        }
        counts.sort(null);
        int median = counts.get(counts.size() / 2);
        report.put("allTools", all);
        report.put("caseCount", counts.size());
        report.put("medianToolsOffered", median);
        report.put("narrowedCases", counts.size() - notNarrowed.size());
        Path output = Path.of("target", "assistant-eval", "tool-selection.json");
        Files.createDirectories(output.getParent());
        JSON.writerWithDefaultPrettyPrinter().writeValue(output.toFile(), report);
        System.out.println("Tool selection: median " + median + " of " + all + " functions over " + counts.size()
                + " cases; " + notNarrowed.size() + " not narrowed. Details: " + output.toAbsolutePath());

        assertThat(counts).hasSize(66);
        assertThat(median).isLessThan(all);
        assertThat(notNarrowed.size() * 2).as("cases offered every function").isLessThan(counts.size());
    }

    private static List<String> offered(String text, String screen) {
        return SELECTOR.select(text, AssistantScreen.valueOf(screen.strip())).stream().map(AssistantModel.Tool::name).toList();
    }

    /** A feature registered without trigger words. */
    private static final class UngroupedAction implements AssistantAction {
        @Override public String name() { return "send_reminder"; }
        @Override public String label() { return "تذكير"; }
        @Override public String description() { return "Remind a patient."; }
        @Override public String parameters() { return "{\"type\": \"object\", \"properties\": {}}"; }
        @Override public AssistantScreen target() { return AssistantScreen.PATIENT_SEARCH; }
        @Override public java.util.Set<com.clinics.identity.Permission> permissions() {
            return java.util.Set.of(com.clinics.identity.Permission.PATIENTS_READ);
        }
        @Override public Help help() { return new Help(99, "تذكير", "تذكير", List.of("ذكّر ليلى")); }
        @Override public Outcome resolve(Resolution resolution, JsonNode arguments) { throw new UnsupportedOperationException(); }
    }
}
