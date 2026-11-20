package com.clinics.assistant;

import java.util.List;
import com.clinics.assistant.AssistantDtos.Answer;
import com.clinics.assistant.AssistantDtos.Choice;
import com.clinics.assistant.AssistantDtos.Draft;
import com.clinics.assistant.AssistantDtos.Question;
import com.clinics.assistant.AssistantDtos.Reason;

/** What an action or a question prepared. */
public sealed interface Outcome {
    /** A draft to open, with an optional informational note. */
    record Ready(Draft draft, Reason note) implements Outcome {}

    /** The doctor must pick one choice; the partial draft is completed by the client. */
    record Choose(Reason reason, Draft partial, List<Choice> choices) implements Outcome {}

    /** A question names several patients; the client sends the question back with the chosen one. */
    record AskPatient(Question question, List<Choice> choices) implements Outcome {}

    /** Text for the doctor, written by the server. */
    record Answered(Answer answer) implements Outcome {}

    static Outcome ready(Draft draft) {
        return new Ready(draft, null);
    }

    static Outcome ready(Draft draft, Reason note) {
        return new Ready(draft, note);
    }

    static Outcome choose(Reason reason, Draft partial, List<Choice> choices) {
        return new Choose(reason, partial, List.copyOf(choices));
    }

    static Outcome answered(Answer answer) {
        return new Answered(answer);
    }
}
