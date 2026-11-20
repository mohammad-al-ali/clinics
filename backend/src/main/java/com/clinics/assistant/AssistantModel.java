package com.clinics.assistant;

import java.util.List;
import tools.jackson.databind.JsonNode;

/**
 * Port to a language model. An implementation chooses functions for one request. It never
 * receives clinic records and throws only ApiException with an ASSISTANT_* code.
 */
public interface AssistantModel {
    /** At most this many requests are taken from one utterance. */
    int MAX_CALLS = 3;

    boolean available();

    boolean acceptsAudio();

    Decision decide(Request request);

    /** A function the model may call. {@code parameters} is a JSON Schema object. */
    record Tool(String name, String description, JsonNode parameters) {}

    /** Exactly one of {@code transcript} and {@code wav} is set. */
    record Request(String system, List<Tool> tools, String transcript, byte[] wav) {}

    /** One function call: a name and an arguments object. */
    record Call(String function, JsonNode arguments) {}

    /** The calls in spoken order, at most {@link #MAX_CALLS}; empty when the model called none. */
    record Decision(List<Call> calls) {
        public Decision {
            calls = List.copyOf(calls.size() > MAX_CALLS ? calls.subList(0, MAX_CALLS) : calls);
        }

        public static Decision none() {
            return new Decision(List.of());
        }

        public static Decision of(String function, JsonNode arguments) {
            return new Decision(List.of(new Call(function, arguments)));
        }

        /** The first call's function, or null. */
        public String function() {
            return calls.isEmpty() ? null : calls.get(0).function();
        }

        /** The first call's arguments, or null. */
        public JsonNode arguments() {
            return calls.isEmpty() ? null : calls.get(0).arguments();
        }
    }
}
