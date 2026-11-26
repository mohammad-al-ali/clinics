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

    /**
     * Exactly one of {@code transcript} and {@code wav} is set. {@code system} is the same text
     * for every request, so a provider can cache it. {@code context} is what changes with each
     * request (the date and the screen); it opens the user message, before the dentist's words or
     * the audio, and may be null.
     */
    record Request(String system, List<Tool> tools, String context, String transcript, byte[] wav) {
        /** A request without a context block. */
        public Request(String system, List<Tool> tools, String transcript, byte[] wav) {
            this(system, tools, null, transcript, wav);
        }
    }

    /** One function call: a name and an arguments object. */
    record Call(String function, JsonNode arguments) {}

    /**
     * Tokens the provider counted for one call, for cost measurement only. {@code promptTokens}
     * is everything sent (instructions, functions, and the request); {@code cachedTokens} is the
     * part of it the provider served from its cache. {@link #UNKNOWN} means the provider reported
     * no counts: it is not a measurement of zero.
     */
    record Usage(int promptTokens, int completionTokens, int totalTokens, int cachedTokens) {
        public static final Usage UNKNOWN = new Usage(-1, -1, -1, -1);

        public boolean known() {
            return promptTokens >= 0;
        }
    }

    /**
     * The calls in spoken order, at most {@link #MAX_CALLS}; empty when the model called none.
     * {@code usage} is what the call cost, or {@link Usage#UNKNOWN}.
     */
    record Decision(List<Call> calls, Usage usage) {
        public Decision {
            calls = List.copyOf(calls.size() > MAX_CALLS ? calls.subList(0, MAX_CALLS) : calls);
            usage = usage == null ? Usage.UNKNOWN : usage;
        }

        public Decision(List<Call> calls) {
            this(calls, Usage.UNKNOWN);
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
