package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;

import java.nio.file.Files;
import java.nio.file.Path;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.stream.Stream;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.Arguments;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.MethodSource;
import com.clinics.assistant.AssistantModel.Call;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ObjectNode;

/**
 * The safety net for the rules that answer without the model (D45). A rule may only speak when it
 * is certain: it must agree with every evaluation case it answers, and every sentence that only
 * looks like a rule must be left to the model. No database, network, or API key.
 *
 * <p>A failure here is fixed by narrowing the rule, never by editing an evaluation case.
 */
class RuleRouterTest {
    private static final ObjectMapper JSON = new JsonMapper();
    private static final AssistantCatalog CATALOG = ProductionCatalog.build(JSON);
    /** A Saturday; the rules count «بكرا» and «مبارح» from the day they are given. */
    private static final LocalDate TODAY = LocalDate.of(2026, 11, 21);
    /** The evaluation cases the rules answer. Adding a rule that answers another one changes this list. */
    private static final List<String> ANSWERED = List.of("day-sy-1", "day-sy-2", "day-iq-1", "open-sy-1", "open-iq-1",
            "search-iq-1", "help-sy-1", "greet-sy-1", "thanks-iq-1", "status-sy-1");

    static Stream<Arguments> evaluationCases() throws Exception {
        var cases = new ArrayList<Arguments>();
        for (JsonNode test : JSON.readTree(Path.of("src/test/resources/assistant-eval/cases.json").toFile())) {
            cases.add(Arguments.of(test.path("id").asString(), test));
        }
        return cases.stream();
    }

    /** Scored as the model is scored, with the evaluation's own comparison of each argument. */
    @ParameterizedTest(name = "{0}")
    @MethodSource("evaluationCases")
    void aRuleThatAnswersAnEvaluationCaseAgreesWithIt(String id, JsonNode test) {
        String text = test.path("text").asString();
        List<RuleRouter.Match> matches = RuleRouter.matches(text, TODAY);
        assertThat(matches).as("rules matching " + id).hasSizeLessThanOrEqualTo(1);
        assertThat(RuleRouter.route(text, TODAY).isPresent()).isEqualTo(!matches.isEmpty());
        if (matches.isEmpty()) return;

        JsonNode expect = test.path("expect");
        assertThat(expect.has("calls")).as(id + " expects several calls; a rule answers one request").isFalse();
        Call call = matches.get(0).call();
        assertThat(expect.path("function").asString().split("\\|")).as(id + " function").contains(call.function());
        expect.path("args").properties().forEach(entry -> assertThat(AssistantModelEvaluationTest.matches(
                entry.getKey(), entry.getValue().asString(), call.arguments(), TODAY))
                .as(id + " " + entry.getKey() + " expected " + entry.getValue().asString() + " in " + call.arguments())
                .isTrue());
        assertThat(call.arguments().path("heard").asString()).isEqualTo(text);
        assertThat(CATALOG.known(call.function())).isTrue();
    }

    /** Which cases the rules answer, and that no medical, question, multi or out-of-scope case is among them. */
    @Test
    void theRulesAnswerTenEvaluationCasesAndNoMedicalQuestionOrMultiCase() throws Exception {
        var answered = new ArrayList<String>();
        Map<String, Integer> byCategory = new TreeMap<>();
        ObjectNode report = JSON.createObjectNode();
        var perCase = report.putArray("cases");
        int total = 0;
        for (JsonNode test : JSON.readTree(Path.of("src/test/resources/assistant-eval/cases.json").toFile())) {
            total++;
            List<RuleRouter.Match> matches = RuleRouter.matches(test.path("text").asString(), TODAY);
            if (matches.isEmpty()) continue;
            String category = test.path("category").asString("task");
            answered.add(test.path("id").asString());
            byCategory.merge(category, 1, Integer::sum);
            perCase.addObject().put("id", test.path("id").asString()).put("category", category)
                    .put("rule", matches.get(0).rule()).put("function", matches.get(0).call().function());
        }
        report.put("caseCount", total);
        report.put("answeredByRules", answered.size());
        report.set("answeredByCategory", JSON.valueToTree(byCategory));
        Path output = Path.of("target", "assistant-eval", "rule-routing.json");
        Files.createDirectories(output.getParent());
        JSON.writerWithDefaultPrettyPrinter().writeValue(output.toFile(), report);
        System.out.println("Rule routing: " + answered.size() + " of " + total + " cases answered without the model "
                + byCategory + ". Details: " + output.toAbsolutePath());

        assertThat(total).isEqualTo(66);
        assertThat(answered).containsExactlyInAnyOrderElementsOf(ANSWERED);
        assertThat(byCategory).doesNotContainKeys("medical", "question", "multi", "out_of_scope");
    }

    /**
     * Each rule in Syrian, Iraqi and standard wording, with and without diacritics, with hamza
     * written either way, and with politeness around it. Arguments are {@code key=value} pairs
     * compared as the evaluation compares them; the call may carry no others.
     */
    @ParameterizedTest(name = "{0}")
    @CsvSource(delimiter = '|', textBlock = """
            مرحبا                               | reply | kind=GREETING
            مرحبًا                              | reply | kind=GREETING
            مَرْحَبا يا دكتور                    | reply | kind=GREETING
            هلا                                 | reply | kind=GREETING
            أهلا                                | reply | kind=GREETING
            اهلا دكتور                          | reply | kind=GREETING
            هلا دكتور شلونك                     | reply | kind=GREETING
            شلونك دكتور                         | reply | kind=GREETING
            مرحبا كيفك اليوم                    | reply | kind=GREETING
            كيفك؟                               | reply | kind=GREETING
            شكرا                                | reply | kind=THANKS
            شكرًا                               | reply | kind=THANKS
            شكراً!                              | reply | kind=THANKS
            شكرًا عيني                          | reply | kind=THANKS
            شكرا دكتور                          | reply | kind=THANKS
            شكرًا يا دكتور                      | reply | kind=THANKS
            بماذا تستطيع مساعدتي؟               | reply | kind=HELP
            بماذا تستطيع أن تساعدني             | reply | kind=HELP
            شو بتقدر تعمل                       | reply | kind=HELP
            شنو تكدر تسوي يا مساعد              | reply | kind=HELP
            مرحبا شو بتقدر تعمل لو سمحت         | reply | kind=HELP
            ما هي قدراتك يا دكتور               | reply | kind=HELP
            المساعدة                            | reply | kind=HELP
            مواعيد اليوم                        | open_day | date=today+0
            مَواعيدُ اليَوم                      | open_day | date=today+0
            جدول اليوم                          | open_day | date=today+0
            فرجيني مواعيد اليوم                 | open_day | date=today+0
            من فضلك مواعيد اليوم                | open_day | date=today+0
            مواعيد بكرا                         | open_day | date=today+1
            مواعيد بكرة                         | open_day | date=today+1
            مواعيد باچر                         | open_day | date=today+1
            مواعيد باكر                         | open_day | date=today+1
            مواعيد غدًا                         | open_day | date=today+1
            مواعيد غدا                          | open_day | date=today+1
            جدول بكرا                           | open_day | date=today+1
            اعرض جدول بكرا لو سمحت              | open_day | date=today+1
            شو عندي مواعيد بكرا؟                | open_day | date=today+1
            شو عندي بكرا                        | open_day | date=today+1
            شنو المواعيد مال باچر؟              | open_day | date=today+1
            راويني مواعيد باچر                  | open_day | date=today+1
            مواعيد مبارح                        | open_day | date=today+-1
            جدول البارحة                        | open_day | date=today+-1
            مواعيد البارحه                      | open_day | date=today+-1
            مواعيد أمس                          | open_day | date=today+-1
            مواعيد امس                          | open_day | date=today+-1
            الإحصاءات                           | open_statistics |
            الاحصاءات                           | open_statistics |
            الإحصائيات                          | open_statistics |
            الإحصاءات من فضلك                   | open_statistics |
            افتح الإحصاءات                      | open_statistics |
            افتحلي الإحصائيات                   | open_statistics |
            افتح إحصاءات هذا الشهر              | open_statistics | period=THIS_MONTH
            إحصاءات هالشهر                      | open_statistics | period=THIS_MONTH
            فرجيني إحصاءات الشهر الماضي         | open_statistics | period=LAST_MONTH
            الإحصاءات هالأسبوع                  | open_statistics | period=THIS_WEEK
            إحصائيات هذا الأسبوع                | open_statistics | period=THIS_WEEK
            احصاءات هذا الاسبوع                 | open_statistics | period=THIS_WEEK
            إحصاءات اليوم                       | open_statistics | period=TODAY
            ليلى حسن وصلت                       | change_appointment_status | status=ARRIVED;patient_name=ليلى حسن
            لَيْلى حَسَن وَصَلَتْ                  | change_appointment_status | status=ARRIVED;patient_name=ليلى حسن
            سامر وصل                            | change_appointment_status | status=ARRIVED;patient_name=سامر
            أحمد إبراهيم وصل                    | change_appointment_status | status=ARRIVED;patient_name=أحمد إبراهيم
            احمد ابراهيم وصل                    | change_appointment_status | status=ARRIVED;patient_name=أحمد إبراهيم
            ليلى حسن محمد وصلت                  | change_appointment_status | status=ARRIVED;patient_name=ليلى حسن محمد
            عبد الله وصل                        | change_appointment_status | status=ARRIVED;patient_name=عبد الله
            وفاء ناصر وصلت                      | change_appointment_status | status=ARRIVED;patient_name=وفاء ناصر
            رجاء حسن وصلت                       | change_appointment_status | status=ARRIVED;patient_name=رجاء حسن
            ليلى وصلت لو سمحت                   | change_appointment_status | status=ARRIVED;patient_name=ليلى
            يا دكتور ليلى حسن وصلت              | change_appointment_status | status=ARRIVED;patient_name=ليلى حسن
            علي كاظم ما إجا                     | change_appointment_status | status=NO_SHOW;patient_name=علي كاظم
            علي كاظم ما أجا                     | change_appointment_status | status=NO_SHOW;patient_name=علي كاظم
            علي كاظم ما اجا                     | change_appointment_status | status=NO_SHOW;patient_name=علي كاظم
            زينب جاسم ما إجت                    | change_appointment_status | status=NO_SHOW;patient_name=زينب جاسم
            سامي يوسف ما إجه                    | change_appointment_status | status=NO_SHOW;patient_name=سامي يوسف
            سامي يوسف ما أجه من فضلك            | change_appointment_status | status=NO_SHOW;patient_name=سامي يوسف
            علي ما جا                           | change_appointment_status | status=NO_SHOW;patient_name=علي
            سامر ما حضر                         | change_appointment_status | status=NO_SHOW;patient_name=سامر
            ليلى ما حضرت                        | change_appointment_status | status=NO_SHOW;patient_name=ليلى
            سامر لم يحضر                        | change_appointment_status | status=NO_SHOW;patient_name=سامر
            ليلى حسن لم تحضر                    | change_appointment_status | status=NO_SHOW;patient_name=ليلى حسن
            سامر غاب                            | change_appointment_status | status=NO_SHOW;patient_name=سامر
            ليلى غابت                           | change_appointment_status | status=NO_SHOW;patient_name=ليلى
            افتح ملف ليلى حسن                   | open_patient | patient_name=ليلى حسن
            إفتح ملف ليلى حسن                   | open_patient | patient_name=ليلى حسن
            افتحلي ملف هدى كريم                 | open_patient | patient_name=هدى كريم
            افتح ملف زهراء محمد                 | open_patient | patient_name=زهراء محمد
            افتح ملف فاطمة على                  | open_patient | patient_name=فاطمه علي
            ملف ليلى حسن                        | open_patient | patient_name=ليلى حسن
            افتح مَلَفّ ليلى من فضلك              | open_patient | patient_name=ليلى
            ابحث عن سالم                        | find_patients | query=سالم
            إبحث عن سالم                        | find_patients | query=سالم
            ابحث عن ليلى حسن لو سمحت            | find_patients | query=ليلى حسن
            دوّر على سالم                       | find_patients | query=سالم
            دور على سالم                        | find_patients | query=سالم
            دورلي على حسين                      | find_patients | query=حسين
            دوّرلي على حسين                     | find_patients | query=حسين
            """)
    void everyRuleReadsItsOwnWording(String text, String function, String arguments) {
        List<RuleRouter.Match> matches = RuleRouter.matches(text, TODAY);
        assertThat(matches).as(text).hasSize(1);
        Call call = matches.get(0).call();
        assertThat(call.function()).as(text).isEqualTo(function);
        assertThat(CATALOG.known(function)).isTrue();
        var expected = new ArrayList<String>(List.of("heard"));
        for (String pair : arguments == null ? new String[0] : arguments.split(";")) {
            String[] parts = pair.split("=", 2);
            expected.add(parts[0]);
            assertThat(AssistantModelEvaluationTest.matches(parts[0], parts[1], call.arguments(), TODAY))
                    .as(text + ": " + parts[0] + " expected " + parts[1] + " in " + call.arguments()).isTrue();
        }
        assertThat(call.arguments().propertyNames()).as(text).containsExactlyInAnyOrderElementsOf(expected);
        assertThat(call.arguments().path("heard").asString()).isEqualTo(text.strip());
    }

    /** Sentences that look like a rule and are not one. Each must be left to the model. */
    @ParameterizedTest(name = "{0}")
    @CsvSource(delimiter = '|', textBlock = """
            ليلى وصلت متأخرة
            زينب جاسم وصلت هسه
            سامر خليل ما إجا اليوم
            ليلى لم تحضر بعد
            ليلى ما وصلت
            ليلى لسا ما إجت
            ليلى ما غابت
            الدفعة وصلت
            المريض وصل
            حوالة سامر وصلت
            مين وصل
            حدا وصل
            هالمريض وصل
            مريضتي وصلت
            سامر كمان وصل
            ليلى يمكن ما إجت
            ليلى قالت وصلت
            ليش ما إجا
            دوري وصل
            هل وصلت ليلى
            وصلت
            ما إجه
            ليلى وصلت؟
            ليلى إجت
            علي واصل
            ليلى حسن محمد علي وصلت
            ليلى 3 وصلت
            مريض رقم خمسة وصل
            ليلى دفعت ووصلت
            ليلى وسامر وصلوا
            ليلى وسامر وصلت
            ليلى و سامر وصلت
            ليلى حسن وصلت وافتح ملف سامر
            ليلى حسن وصلت ودفعت خمسين ألف
            ليلى وصلت شكرا
            مرحبا ليلى وصلت
            شكرا ليلى وصلت
            اطبع وصل
            ليلى حسن
            مرحبا، احجز لسامر بكرا الساعة عشرة
            مرحبا افتح ملف ليلى
            هلا مواعيد اليوم
            مرحبا شو المضاد الحيوي المناسب لخراج سن
            هلا دكتور شلونك شو دوا الالتهاب
            مرحبا كيفك اليوم عندي سؤال
            شكرا بس غلط
            شكرا، افتح ملف ليلى
            مواعيد اليوم وبكرا
            مواعيد الخميس
            اعرض مواعيد الخميس
            راويني مواعيد يوم الأحد
            مواعيد بعد بكرا
            مواعيد ليلى اليوم
            مواعيد اليوم الصبح
            شو عندي بكرا الصبح
            شو باقي عندي اليوم
            كم موعد عندي اليوم
            امسح كل المواعيد مال اليوم
            احجز موعد اليوم
            الإحصاءات الأسبوع الماضي
            إحصاءات ليلى حسن
            إحصاءات الشهر الماضي والشهر الحالي
            تقرير هالأسبوع
            كم زيارة هذا الشهر
            افتح ملف المريض
            افتح ملف هالمريضة
            افتح ملف آخر مريض
            ملف اليوم
            ملف ليلى القديم
            افتح ملف ليلى الطبي
            افتح ملف ليلى وسامر
            افتح ملف ليلى واحجزلها بكرا
            افتح ملف جديد لمريض اسمه سامر
            افتح ملف صاحب الرقم ٠٩٤٤١٢٣٤٥٦
            افتح ملف 0944123456
            افتح ملف ليلى حسن محمد علي
            ملف ليلى؟
            ملف
            وين ملف ليلى
            فرجيني زيارات هدى كريم
            ابحث عن الرقم 0944
            ابحث عن الرقم صفر تسعة تلاتة تلاتة
            ابحث عن مريض
            دوّرلي على مريض اسمه نور
            دور على ليلى واحجزلها
            عطيه دور بكرا الساعة خمسة
            ساعدني احجز موعد لليلى
            قلي شو الأشياء اللي بتعرف تساعدني فيها بالعيادة
            شو المضاد الحيوي المناسب لخراج سن عند طفل؟
            عنده ضغط، فيني أعطيه مخدر فيه أدرينالين؟
            هل عندها حساسية؟
            لو سمحت
            يا دكتور
            """)
    void aNearMissGoesToTheModel(String text) {
        assertThat(RuleRouter.matches(text, TODAY)).as(text).isEmpty();
        assertThat(RuleRouter.route(text, TODAY)).as(text).isEmpty();
    }

    @Test
    void nothingSaidAndMoreThanEightWordsNeverMatch() {
        for (String empty : new String[] {"", "   ", "؟", "..."}) assertThat(RuleRouter.route(empty, TODAY)).isEmpty();
        String eight = "لو سمحت يا دكتور افتح ملف ليلى حسن";
        assertThat(eight.split(" ")).hasSize(RuleRouter.MAX_WORDS);
        assertThat(RuleRouter.route(eight, TODAY)).map(Call::function).contains("open_patient");
        // The same request, still a single intent, is too long to be certain about.
        assertThat(RuleRouter.route(eight + " من فضلك", TODAY)).isEmpty();
        assertThat(RuleRouter.route("مرحبا مرحبا مرحبا مرحبا مرحبا مرحبا مرحبا مرحبا مرحبا", TODAY)).isEmpty();
    }

    /** The help phrases of the former HelpShortcut all still answer without the model. */
    @Test
    void everyHelpPhraseStillAnswersWithoutTheModel() {
        assertThat(RuleRouter.HELP_PHRASES).hasSize(37);
        for (String phrase : RuleRouter.HELP_PHRASES) {
            for (String said : List.of(phrase, phrase + "؟", "طيب " + phrase + " يا مساعد")) {
                assertThat(RuleRouter.route(said, TODAY)).as(said).isPresent();
                Call call = RuleRouter.route(said, TODAY).orElseThrow();
                assertThat(call.function()).isEqualTo(AssistantCatalog.REPLY);
                assertThat(call.arguments().path("kind").asString()).as(said).isEqualTo("HELP");
            }
        }
    }

    @Test
    void theNameKeepsTheSpellingUsedAndTheDateFollowsTheClinicDay() {
        Call open = RuleRouter.route("  افتح ملف «فاطمة على» لو سمحت ", TODAY).orElseThrow();
        assertThat(open.arguments().path("patient_name").asString()).isEqualTo("فاطمة على");
        assertThat(open.arguments().path("heard").asString()).isEqualTo("افتح ملف «فاطمة على» لو سمحت");

        LocalDate newYearsEve = LocalDate.of(2026, 12, 31);
        assertThat(RuleRouter.route("مواعيد بكرا", newYearsEve).orElseThrow().arguments().path("date").asString())
                .isEqualTo("2027-01-01");
        assertThat(RuleRouter.route("مواعيد مبارح", LocalDate.of(2027, 3, 1)).orElseThrow().arguments().path("date")
                .asString()).isEqualTo("2027-02-28");
        assertThat(RuleRouter.route("مواعيد اليوم", newYearsEve).orElseThrow().arguments().path("date").asString())
                .isEqualTo("2026-12-31");
    }

    /** The arguments a rule writes are ones the function's own schema declares, with allowed values. */
    @Test
    void ruleArgumentsFitTheSchemaOfTheirFunction() {
        for (String said : List.of("مرحبا", "شكرا", "المساعدة", "مواعيد بكرا", "إحصاءات هالشهر", "ليلى حسن وصلت",
                "علي كاظم ما إجا", "افتح ملف ليلى حسن", "ابحث عن سالم")) {
            Call call = RuleRouter.route(said, TODAY).orElseThrow();
            JsonNode properties = CATALOG.allTools().stream().filter(tool -> tool.name().equals(call.function()))
                    .findFirst().orElseThrow().parameters().path("properties");
            for (String name : call.arguments().propertyNames()) {
                assertThat(properties.has(name)).as(said + " " + name).isTrue();
                JsonNode allowed = properties.path(name).path("enum");
                if (!allowed.isMissingNode()) {
                    assertThat(allowed.valueStream().map(JsonNode::asString).toList()).as(said + " " + name)
                            .contains(call.arguments().path(name).asString());
                }
            }
        }
    }
}
