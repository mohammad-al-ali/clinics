package com.clinics.assistant;

import java.util.List;
import tools.jackson.databind.JsonNode;

/**
 * One feature the assistant can prepare. Every Spring bean implementing this interface is
 * offered to the model automatically and listed when the doctor asks what the assistant can
 * do. To add a feature: register a bean here, add its target to {@link AssistantScreen} and
 * openapi.yaml, and give the Flutter client a destination for it.
 *
 * <p>{@link #resolve} runs in a read-only transaction and must only read clinic data, through
 * read-only ports such as {@code PatientLookup}. It returns a draft; it never saves anything.
 */
public interface AssistantAction {
    /** Function name for the model, lower snake case. */
    String name();

    /** Short Arabic label shown when the doctor must choose between actions. */
    String label();

    /** Description for the model, with Arabic examples. */
    String description();

    /** JSON Schema object of the arguments. The shared {@code heard} argument is added automatically. */
    String parameters();

    AssistantScreen target();

    /** How the feature is presented when the doctor asks what the assistant can do. */
    Help help();

    Outcome resolve(Resolution resolution, JsonNode arguments);

    /**
     * Arabic help entry. {@code examples} are phrases the doctor can tap to run as written.
     * Lower {@code order} comes first.
     */
    record Help(int order, String title, String summary, List<String> examples) {
        public Help {
            examples = List.copyOf(examples);
        }
    }
}
