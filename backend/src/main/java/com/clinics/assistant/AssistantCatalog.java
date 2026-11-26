package com.clinics.assistant;

import java.util.ArrayList;
import java.util.Collection;
import java.util.Collections;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.TreeMap;
import java.util.regex.Pattern;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.AnswerItem;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * Turns the registered actions into the functions offered to the model, and into the list of
 * capabilities shown when the doctor asks what the assistant can do.
 */
@Component
public class AssistantCatalog {
    static final String REPLY = "reply";
    static final String QUESTION = "answer_clinic_question";
    static final String ASK_CLARIFICATION = "ask_clarification";
    static final String QUESTION_LABEL = "سؤال عن العيادة";
    /** Providers advise fewer than 20 functions; more also slows every request down. */
    static final int MAX_TOOLS = 20;
    private static final Pattern NAME = Pattern.compile("[a-z][a-z_]{2,39}");
    private static final AssistantAction.Help QUESTION_HELP = new AssistantAction.Help(90, "أسئلة عن العيادة",
            "يجيب عن عدد المواعيد، والموعد القادم، وآخر زيارة لمريض، وتنبيهاته الطبية، وعدد الزيارات والمرضى، من بيانات عيادتك.",
            List.of("كم موعد عندي بكرا؟", "كم زيارة هذا الشهر؟", "كم مريض عندي؟"));

    /** What the {@code reply} function can say. The server writes every reply's text. */
    enum ReplyKind { HELP, GREETING, THANKS, MEDICAL_QUESTION, OUT_OF_SCOPE, NOT_UNDERSTOOD, NO_SPEECH }

    private final ObjectMapper json;
    private final Map<String, AssistantAction> actions = new TreeMap<>();
    private final Map<String, AssistantModel.Tool> tools = new TreeMap<>();
    private final AssistantModel.Tool reply;
    private final AssistantModel.Tool question;
    private final AssistantModel.Tool clarification;
    private final List<AnswerItem> help;

    public AssistantCatalog(List<AssistantAction> registered, ObjectMapper json) {
        this.json = json;
        for (AssistantAction action : registered) {
            String name = action.name();
            if (!NAME.matcher(name).matches() || name.equals(REPLY) || name.equals(QUESTION)
                    || name.equals(ASK_CLARIFICATION) || actions.putIfAbsent(name, action) != null) {
                throw new IllegalStateException("Invalid or duplicate assistant action name: " + name);
            }
            tools.put(name, new AssistantModel.Tool(name, action.description(), withHeard(parse(action.parameters()))));
        }
        reply = new AssistantModel.Tool(REPLY, """
                Use for anything that is neither an app task nor a question about the clinic's data. \
                HELP: the dentist asks what you can do or how you can help. GREETING: a greeting. THANKS: thanks. \
                MEDICAL_QUESTION: any question about health, symptoms, drugs, doses, antibiotics, anaesthesia, \
                diagnosis or treatment; never answer it. OUT_OF_SCOPE: something the app cannot do, such as sending \
                messages, printing, invoices, deleting data, or general questions. NOT_UNDERSTOOD: unclear words. \
                NO_SPEECH: nothing was said.""", withHeard(replySchema()));
        question = new AssistantModel.Tool(QUESTION, """
                Answer a question about this clinic's own records. The app computes the answer; you only choose \
                the metric and its parameters. APPOINTMENTS: how many appointments on a day or in a period. \
                NEXT_APPOINTMENT: when the next appointment is, for a named patient or for the clinic. \
                LAST_VISIT: when a patient last visited and what was done. VISIT_COUNT: how many visits in a period, \
                for the clinic or one patient. PATIENT_COUNT: how many patients, and how many are new. \
                PATIENT_ALERTS: what the record lists for a patient's diseases, allergies and medicines. \
                PATIENT_BALANCE: what a patient still owes or has paid ahead (كم باقي عليه، شقد ذمته). Examples: \
                «كم موعد عندي بكرا؟» APPOINTMENTS TOMORROW; «متى موعد ليلى حسن الجاي؟» NEXT_APPOINTMENT; \
                «إيمتى آخر مرة إجا علي كاظم؟» LAST_VISIT; «كم زيارة صار هالشهر؟» VISIT_COUNT THIS_MONTH; \
                «قديش مريض عندي؟» PATIENT_COUNT; «هل عند ليلى حسن حساسية؟» PATIENT_ALERTS; \
                «كم باقي على زينب جاسم؟» PATIENT_BALANCE.""", withHeard(questionSchema()));
        clarification = clarification(actions.keySet());
        if (tools.size() + 3 > MAX_TOOLS) {
            throw new IllegalStateException("Too many assistant functions: " + (tools.size() + 3) + " > " + MAX_TOOLS);
        }
        var entries = new ArrayList<AssistantAction.Help>();
        actions.values().forEach(action -> entries.add(action.help()));
        entries.add(QUESTION_HELP);
        entries.sort(Comparator.comparingInt(AssistantAction.Help::order));
        help = entries.stream().map(entry -> new AnswerItem(entry.title(), entry.summary(), entry.examples())).toList();
    }

    public Collection<AssistantAction> actions() {
        return Collections.unmodifiableCollection(actions.values());
    }

    public Optional<AssistantAction> action(String name) {
        return Optional.ofNullable(name == null ? null : actions.get(name));
    }

    /** Every registered action plus the question, clarification and reply functions. */
    public List<AssistantModel.Tool> allTools() {
        var all = new ArrayList<>(tools.values());
        all.add(question);
        all.add(clarification);
        all.add(reply);
        return List.copyOf(all);
    }

    /**
     * Only the named actions, in the catalogue's order, plus the question, clarification and reply
     * functions. The clarification function lists only these actions as its options. Names that
     * are not registered are ignored.
     */
    public List<AssistantModel.Tool> toolsWith(Collection<String> actionNames) {
        var offered = new ArrayList<AssistantModel.Tool>();
        var names = new ArrayList<String>();
        tools.forEach((name, tool) -> {
            if (actionNames.contains(name)) {
                names.add(name);
                offered.add(tool);
            }
        });
        if (names.size() == tools.size()) return allTools();
        offered.add(question);
        offered.add(clarification(names));
        offered.add(reply);
        return List.copyOf(offered);
    }

    /** One function the doctor chose (an action or the question function), plus the reply function. */
    public Optional<List<AssistantModel.Tool>> toolsFor(String name) {
        if (QUESTION.equals(name)) return Optional.of(List.of(question, reply));
        return action(name).map(action -> List.of(tools.get(action.name()), reply));
    }

    public boolean known(String function) {
        return function != null && (actions.containsKey(function) || function.equals(REPLY)
                || function.equals(QUESTION) || function.equals(ASK_CLARIFICATION));
    }

    /** Arabic label of a function the doctor can run again, or empty for the built-in replies. */
    public Optional<String> label(String function) {
        if (QUESTION.equals(function)) return Optional.of(QUESTION_LABEL);
        return action(function).map(AssistantAction::label);
    }

    /** The capabilities, built from the registry alone, so the list is the same every time. */
    public List<AnswerItem> help() {
        return help;
    }

    private AssistantModel.Tool clarification(Collection<String> actionNames) {
        ObjectNode options = json.createObjectNode().put("type", "object");
        ObjectNode list = options.putObject("properties").putObject("options").put("type", "array");
        list.put("description", "The two or three function names the request could mean.");
        ObjectNode item = list.putObject("items").put("type", "string");
        actionNames.forEach(name -> item.withArray("enum").add(name));
        options.putArray("required").add("options");
        return new AssistantModel.Tool(ASK_CLARIFICATION,
                "Use only when the request clearly fits two or three different app tasks and the words do not decide.",
                withHeard(options));
    }

    private ObjectNode replySchema() {
        ObjectNode schema = json.createObjectNode().put("type", "object");
        ObjectNode kind = schema.putObject("properties").putObject("kind").put("type", "string");
        for (ReplyKind value : ReplyKind.values()) kind.withArray("enum").add(value.name());
        schema.putArray("required").add("kind");
        return schema;
    }

    private ObjectNode questionSchema() {
        ObjectNode schema = json.createObjectNode().put("type", "object");
        ObjectNode properties = schema.putObject("properties");
        ObjectNode metric = properties.putObject("metric").put("type", "string");
        for (AssistantMetric value : AssistantMetric.values()) metric.withArray("enum").add(value.name());
        ObjectNode period = properties.putObject("period").put("type", "string")
                .put("description", "The days asked about. Weeks start on Saturday. Use DAY with date for one named day.");
        for (AssistantPeriod value : AssistantPeriod.values()) period.withArray("enum").add(value.name());
        properties.putObject("date").put("type", "string")
                .put("description", "YYYY-MM-DD from the calendar, only when one day was named.");
        properties.putObject("patient_name").put("type", "string")
                .put("description", "The patient's name as said, in Arabic script, only if a patient was named.");
        properties.putObject("patient_phone").put("type", "string")
                .put("description", "The patient's phone number as digits, only if said.");
        properties.putObject("about_open_record").put("type", "boolean")
                .put("description", "True when the question is about the open patient record (له، لها، هالمريض).");
        schema.putArray("required").add("metric");
        return schema;
    }

    private ObjectNode parse(String schema) {
        try {
            JsonNode node = json.readTree(schema);
            if (!(node instanceof ObjectNode object) || !"object".equals(object.path("type").asString())) {
                throw new IllegalStateException("Assistant parameters must be a JSON Schema object.");
            }
            return object;
        } catch (JacksonException error) {
            throw new IllegalStateException("Invalid assistant parameter schema.", error);
        }
    }

    private ObjectNode withHeard(ObjectNode schema) {
        ObjectNode copy = schema.deepCopy();
        copy.withObject("/properties").putObject("heard").put("type", "string")
                .put("description", "This request in Arabic, as you understood it.");
        ArrayNode required = copy.withArray("required");
        required.add("heard");
        return copy;
    }
}
