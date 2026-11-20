package com.clinics.assistant;

import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.TreeMap;
import java.util.regex.Pattern;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.Reason;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;

/** Turns the registered actions into the functions offered to the model. */
@Component
public class AssistantCatalog {
    static final String CANNOT_PREPARE = "cannot_prepare";
    static final String ASK_CLARIFICATION = "ask_clarification";
    static final List<Reason> REFUSALS =
            List.of(Reason.NOT_SUPPORTED, Reason.MULTIPLE_REQUESTS, Reason.NO_SPEECH, Reason.NOT_UNDERSTOOD);
    private static final Pattern NAME = Pattern.compile("[a-z][a-z_]{2,39}");

    private final ObjectMapper json;
    private final Map<String, AssistantAction> actions = new TreeMap<>();
    private final Map<String, AssistantModel.Tool> tools = new TreeMap<>();
    private final AssistantModel.Tool cannotPrepare;
    private final AssistantModel.Tool clarification;

    public AssistantCatalog(List<AssistantAction> registered, ObjectMapper json) {
        this.json = json;
        for (AssistantAction action : registered) {
            String name = action.name();
            if (!NAME.matcher(name).matches() || name.equals(CANNOT_PREPARE) || name.equals(ASK_CLARIFICATION)
                    || actions.putIfAbsent(name, action) != null) {
                throw new IllegalStateException("Invalid or duplicate assistant action name: " + name);
            }
            tools.put(name, new AssistantModel.Tool(name, action.description(), withHeard(parse(action.parameters()))));
        }
        ObjectNode refusal = json.createObjectNode().put("type", "object");
        ObjectNode reason = refusal.putObject("properties").putObject("reason").put("type", "string");
        REFUSALS.forEach(value -> reason.withArray("enum").add(value.name()));
        refusal.putArray("required").add("reason");
        cannotPrepare = new AssistantModel.Tool(CANNOT_PREPARE,
                "Use when no other function can prepare the request: NOT_SUPPORTED for something the app cannot do, "
                        + "MULTIPLE_REQUESTS for two or more separate requests, NO_SPEECH when nothing clear was said, "
                        + "NOT_UNDERSTOOD otherwise.", withHeard(refusal));
        ObjectNode options = json.createObjectNode().put("type", "object");
        ObjectNode list = options.putObject("properties").putObject("options").put("type", "array");
        list.put("description", "The two or three function names the request could mean.");
        ObjectNode item = list.putObject("items").put("type", "string");
        actions.keySet().forEach(name -> item.withArray("enum").add(name));
        options.putArray("required").add("options");
        clarification = new AssistantModel.Tool(ASK_CLARIFICATION,
                "Use only when the request clearly fits two or three different functions and the words do not decide.",
                withHeard(options));
    }

    public Collection<AssistantAction> actions() {
        return Collections.unmodifiableCollection(actions.values());
    }

    public Optional<AssistantAction> action(String name) {
        return Optional.ofNullable(name == null ? null : actions.get(name));
    }

    /** Every registered action plus the clarification and refusal functions. */
    public List<AssistantModel.Tool> allTools() {
        var all = new ArrayList<>(tools.values());
        all.add(clarification);
        all.add(cannotPrepare);
        return List.copyOf(all);
    }

    /** One action chosen by the doctor, plus the refusal function. */
    public List<AssistantModel.Tool> toolsFor(AssistantAction action) {
        return List.of(tools.get(action.name()), cannotPrepare);
    }

    public boolean known(String function) {
        return function != null && (actions.containsKey(function) || function.equals(CANNOT_PREPARE)
                || function.equals(ASK_CLARIFICATION));
    }

    private ObjectNode parse(String schema) {
        try {
            JsonNode node = json.readTree(schema);
            if (!(node instanceof ObjectNode object) || !"object".equals(object.path("type").asText())) {
                throw new IllegalStateException("Assistant parameters must be a JSON Schema object.");
            }
            return object;
        } catch (JsonProcessingException error) {
            throw new IllegalStateException("Invalid assistant parameter schema.", error);
        }
    }

    private ObjectNode withHeard(ObjectNode schema) {
        ObjectNode copy = schema.deepCopy();
        copy.withObject("/properties").putObject("heard").put("type", "string")
                .put("description", "The dentist's request in Arabic, as you understood it.");
        ArrayNode required = copy.withArray("required");
        required.add("heard");
        return copy;
    }
}
