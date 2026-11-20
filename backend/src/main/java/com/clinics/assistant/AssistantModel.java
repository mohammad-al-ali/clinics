package com.clinics.assistant;

import java.util.List;
import com.fasterxml.jackson.databind.JsonNode;

/**
 * Port to a language model. An implementation chooses one function for one request. It never
 * receives clinic records and throws only ApiException with an ASSISTANT_* code.
 */
public interface AssistantModel {
    boolean available();

    boolean acceptsAudio();

    Decision decide(Request request);

    /** A function the model may call. {@code parameters} is a JSON Schema object. */
    record Tool(String name, String description, JsonNode parameters) {}

    /** Exactly one of {@code transcript} and {@code wav} is set. */
    record Request(String system, List<Tool> tools, String transcript, byte[] wav) {}

    /** The chosen function and its arguments, or no function when the model did not call one. */
    record Decision(String function, JsonNode arguments, boolean multiple) {
        public static Decision none() {
            return new Decision(null, null, false);
        }
    }
}
