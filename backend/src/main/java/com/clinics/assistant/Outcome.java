package com.clinics.assistant;

import java.util.List;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Reason;

/** What an action prepared. */
public sealed interface Outcome {
    /** A draft to open, with an optional informational note. */
    record Ready(Draft draft, Reason note) implements Outcome {}

    /** The doctor must pick one choice; the partial draft is completed by the client. */
    record Choose(Reason reason, Draft partial, List<Choice> choices) implements Outcome {}

    record Refused(Reason reason) implements Outcome {}

    static Outcome ready(Draft draft) {
        return new Ready(draft, null);
    }

    static Outcome ready(Draft draft, Reason note) {
        return new Ready(draft, note);
    }

    static Outcome choose(Reason reason, Draft partial, List<Choice> choices) {
        return new Choose(reason, partial, List.copyOf(choices));
    }
}
