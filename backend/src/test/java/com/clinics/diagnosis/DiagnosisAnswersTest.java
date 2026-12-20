package com.clinics.diagnosis;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.junit.jupiter.api.Test;
import com.clinics.shared.ApiException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * The checks of diagnosis answers (D87) for the field types the built-in dental template does not use (number, date,
 * tooth) and for the rules every type shares. No database: the answers are checked against a definition made here.
 */
class DiagnosisAnswersTest {
    private static final JsonMapper JSON = JsonMapper.builder().build();
    private static final DiagnosisDefinition DEFINITION = DiagnosisDefinition.parse(JSON.readTree("""
            {"sections": [{"id": "s", "title": "t", "fields": [
              {"id": "size", "type": "number", "label": "n", "min": 0, "max": 10, "required": true},
              {"id": "seen", "type": "date", "label": "d"},
              {"id": "tooth", "type": "tooth", "label": "t"},
              {"id": "kind", "type": "multi_choice", "label": "k",
               "options": [{"value": "A", "label": "a"}, {"value": "B", "label": "b"}]},
              {"id": "note", "type": "text", "label": "x", "maxLength": 5}]}]}
            """));

    private static JsonNode check(String answers, boolean complete) {
        return DiagnosisAnswers.check(DEFINITION, JSON.readTree(answers), complete);
    }

    private static void refused(String answers, boolean complete) {
        assertThatThrownBy(() -> check(answers, complete)).as(answers)
                .isInstanceOfSatisfying(ApiException.class, error -> assertThat(error.status().value()).isEqualTo(400));
    }

    @Test
    void aNumberMustBeANumberInsideItsRangeAndIsStoredTheSameWhateverWayItWasWritten() {
        assertThat(check("{\"size\": 3}", true).get("size").asString()).isEqualTo("3");
        assertThat(check("{\"size\": 3.0}", true)).as("3 and 3.0 are one answer").isEqualTo(check("{\"size\": 3}", true));
        assertThat(check("{\"size\": 2.50}", true).get("size").decimalValue().toPlainString()).isEqualTo("2.5");
        refused("{\"size\": 11}", false);
        refused("{\"size\": -1}", false);
        refused("{\"size\": \"3\"}", false);
        refused("{\"size\": true}", false);
    }

    @Test
    void aDateIsAnIsoDateAndAToothAnFdiCode() {
        assertThat(check("{\"seen\": \"2026-12-20\", \"tooth\": \"36\"}", false)).hasSize(2);
        assertThat(check("{\"tooth\": \"85\"}", false).get("tooth").asString()).isEqualTo("85");
        refused("{\"seen\": \"2026-13-01\"}", false);
        refused("{\"seen\": \"20/12/2026\"}", false);
        refused("{\"seen\": \"1800-01-01\"}", false);
        refused("{\"seen\": 20261220}", false);
        refused("{\"tooth\": \"19\"}", false);
        refused("{\"tooth\": \"56\"}", false);
        refused("{\"tooth\": 36}", false);
    }

    @Test
    void aMultiChoiceIsAListOfOptionsKeptInTheOrderOfTheOptionsWithoutRepeats() {
        assertThat(check("{\"kind\": [\"B\", \"A\", \"B\"]}", false).get("kind")).isEqualTo(JSON.readTree("[\"A\", \"B\"]"));
        assertThat(check("{\"kind\": []}", false).has("kind")).as("an empty list is not an answer").isFalse();
        refused("{\"kind\": [\"C\"]}", false);
        refused("{\"kind\": \"A\"}", false);
        refused("{\"kind\": [1]}", false);
    }

    @Test
    void textIsStrippedLimitedAndBlankTextIsNotAnAnswer() {
        assertThat(check("{\"note\": \"  ab  \"}", false).get("note").asString()).isEqualTo("ab");
        assertThat(check("{\"note\": \"   \"}", false).has("note")).isFalse();
        assertThat(check("{\"note\": \"ابجدة\"}", false).get("note").asString()).as("characters, not bytes").isEqualTo("ابجدة");
        refused("{\"note\": \"abcdef\"}", false);
        refused("{\"note\": 5}", false);
    }

    @Test
    void aRequiredFieldIsEnforcedOnlyWhenTheFormIsCompleted() {
        assertThat(check("{}", false)).isEmpty();
        assertThat(check("{\"size\": null}", false)).isEmpty();
        refused("{}", true);
        refused("{\"size\": null}", true);
        assertThat(check("{\"size\": 0}", true).get("size").asString()).as("zero is an answer").isEqualTo("0");
    }

    @Test
    void anUnknownFieldAndAnAnswersValueThatIsNotAnObjectAreRefused() {
        refused("{\"size\": 1, \"other\": 1}", false);
        refused("[]", false);
        assertThatThrownBy(() -> DiagnosisAnswers.check(DEFINITION, null, false)).isInstanceOf(ApiException.class);
    }
}
