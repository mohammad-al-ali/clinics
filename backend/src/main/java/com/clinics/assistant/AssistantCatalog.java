package com.clinics.assistant;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collection;
import java.util.Collections;
import java.util.Comparator;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.TreeMap;
import java.util.regex.Pattern;
import java.util.stream.Collectors;
import org.springframework.stereotype.Component;
import com.clinics.assistant.AssistantDtos.AnswerItem;
import com.clinics.identity.Permission;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * Turns the registered actions into the functions offered to the model, and into the list of
 * capabilities shown when the doctor asks what the assistant can do.
 *
 * <p>Both depend on the caller's permissions (docs/STAFF_ACCESS.md): an action, a question metric,
 * or an argument the caller may not use is neither offered to the model nor listed. The methods
 * without permissions describe the whole catalogue, which is what the clinic's doctor is offered.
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
    private static final Set<Permission> EVERYTHING = Collections.unmodifiableSet(EnumSet.allOf(Permission.class));
    private static final AssistantAction.Help QUESTION_HELP = new AssistantAction.Help(90, "أسئلة عن العيادة",
            "يجيب عن عدد المواعيد، والموعد القادم، وآخر مراجعة لمريض، وتنبيهاته الطبية، وعدد المراجعات والمرضى، من بيانات عيادتك.",
            List.of("كم موعد عندي بكرا؟", "كم مراجعة هذا الشهر؟", "كم مريض عندي؟"));

    /** What the {@code reply} function can say. The server writes every reply's text. */
    enum ReplyKind { HELP, GREETING, THANKS, MEDICAL_QUESTION, OUT_OF_SCOPE, NOT_UNDERSTOOD, NO_SPEECH }

    /**
     * What one set of permissions is offered. {@code question} is null when no metric is allowed,
     * and {@code clarification} when fewer than two actions are, since it would have nothing to choose between.
     */
    private record Offer(Map<String, AssistantModel.Tool> tools, AssistantModel.Tool question,
                         AssistantModel.Tool clarification, List<AnswerItem> help) {}

    private final ObjectMapper json;
    private final Map<String, AssistantAction> actions = new TreeMap<>();
    private final Map<String, ObjectNode> schemas = new TreeMap<>();
    private final AssistantModel.Tool reply;
    /** The whole catalogue, as the clinic's doctor is offered it. Other callers' offers are built per request. */
    private final Offer everything;

    public AssistantCatalog(List<AssistantAction> registered, ObjectMapper json) {
        this.json = json;
        for (AssistantAction action : registered) {
            String name = action.name();
            if (!NAME.matcher(name).matches() || name.equals(REPLY) || name.equals(QUESTION)
                    || name.equals(ASK_CLARIFICATION) || actions.putIfAbsent(name, action) != null) {
                throw new IllegalStateException("Invalid or duplicate assistant action name: " + name);
            }
            if (action.permissions() == null || action.permissions().isEmpty()) {
                throw new IllegalStateException("Assistant action without a permission: " + name);
            }
            schemas.put(name, parse(action.parameters()));
        }
        reply = new AssistantModel.Tool(REPLY, """
                Use for anything that is neither an app task nor a question about the clinic's data. \
                HELP: the dentist asks what you can do or how you can help. GREETING: a greeting. THANKS: thanks. \
                MEDICAL_QUESTION: any question about health, symptoms, drugs, doses, antibiotics, anaesthesia, \
                diagnosis or treatment; never answer it. OUT_OF_SCOPE: something the app cannot do, such as sending \
                messages, printing, invoices, deleting data, or general questions. NOT_UNDERSTOOD: unclear words. \
                NO_SPEECH: nothing was said.""", withHeard(replySchema()));
        if (actions.size() + 3 > MAX_TOOLS) {
            throw new IllegalStateException("Too many assistant functions: " + (actions.size() + 3) + " > " + MAX_TOOLS);
        }
        everything = build(EVERYTHING);
    }

    public Collection<AssistantAction> actions() {
        return Collections.unmodifiableCollection(actions.values());
    }

    public Optional<AssistantAction> action(String name) {
        return Optional.ofNullable(name == null ? null : actions.get(name));
    }

    /**
     * Whether a caller holding {@code held} may use the function: every permission of an action,
     * or the permission of at least one question metric. The built-in replies need none.
     */
    public boolean allowed(String function, Set<Permission> held) {
        if (REPLY.equals(function) || ASK_CLARIFICATION.equals(function)) return true;
        if (QUESTION.equals(function)) return !metrics(held).isEmpty();
        return action(function).map(action -> held.containsAll(action.permissions())).orElse(false);
    }

    /** Every registered action plus the question, clarification and reply functions. */
    public List<AssistantModel.Tool> allTools() {
        return allTools(EVERYTHING);
    }

    /** Every function a caller holding {@code held} may use. */
    public List<AssistantModel.Tool> allTools(Set<Permission> held) {
        Offer offer = offer(held);
        return with(new ArrayList<>(offer.tools().values()), offer.question(), offer.clarification());
    }

    /** {@link #toolsWith(Collection, Set)} for the whole catalogue. */
    public List<AssistantModel.Tool> toolsWith(Collection<String> actionNames) {
        return toolsWith(actionNames, EVERYTHING);
    }

    /**
     * Only the named actions the caller may use, in the catalogue's order, plus the question,
     * clarification and reply functions. The clarification function lists only these actions as
     * its options. Names that are not registered are ignored.
     */
    public List<AssistantModel.Tool> toolsWith(Collection<String> actionNames, Set<Permission> held) {
        Offer offer = offer(held);
        var offered = new ArrayList<AssistantModel.Tool>();
        var names = new ArrayList<String>();
        offer.tools().forEach((name, tool) -> {
            if (actionNames.contains(name)) {
                names.add(name);
                offered.add(tool);
            }
        });
        if (names.size() == offer.tools().size()) return allTools(held);
        return with(offered, offer.question(), offer.clarification() == null ? null : clarification(names));
    }

    /** {@link #toolsFor(String, Set)} for the whole catalogue. */
    public Optional<List<AssistantModel.Tool>> toolsFor(String name) {
        return toolsFor(name, EVERYTHING);
    }

    /**
     * One function the doctor chose (an action or the question function), plus the reply function.
     * Empty for a name that is not registered and for a function the caller may not use.
     */
    public Optional<List<AssistantModel.Tool>> toolsFor(String name, Set<Permission> held) {
        Offer offer = offer(held);
        if (QUESTION.equals(name)) return Optional.ofNullable(offer.question()).map(question -> List.of(question, reply));
        return Optional.ofNullable(name == null ? null : offer.tools().get(name)).map(tool -> List.of(tool, reply));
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
        return help(EVERYTHING);
    }

    /** The capabilities of a caller holding {@code held}: nothing the caller may not do is listed. */
    public List<AnswerItem> help(Set<Permission> held) {
        return offer(held).help();
    }

    /** Building one is a few small copies, so only the common case is kept and no cache can grow. */
    private Offer offer(Set<Permission> held) {
        return held.containsAll(EVERYTHING) ? everything : build(held);
    }

    private Offer build(Set<Permission> held) {
        var tools = new TreeMap<String, AssistantModel.Tool>();
        var entries = new ArrayList<AssistantAction.Help>();
        actions.forEach((name, action) -> {
            if (!held.containsAll(action.permissions())) return;
            ObjectNode schema = schemas.get(name).deepCopy();
            action.restrictedParameters().forEach((parameter, permission) -> {
                if (!held.contains(permission)) remove(schema, parameter);
            });
            tools.put(name, new AssistantModel.Tool(name, action.description(), withHeard(schema)));
            entries.add(action.help());
        });
        List<AssistantMetric> metrics = metrics(held);
        AssistantModel.Tool question = metrics.isEmpty() ? null : question(metrics);
        if (question != null) entries.add(QUESTION_HELP);
        entries.sort(Comparator.comparingInt(AssistantAction.Help::order));
        return new Offer(Collections.unmodifiableMap(tools), question,
                tools.size() < 2 ? null : clarification(tools.keySet()),
                entries.stream().map(entry -> new AnswerItem(entry.title(), entry.summary(), entry.examples())).toList());
    }

    private List<AssistantModel.Tool> with(List<AssistantModel.Tool> offered, AssistantModel.Tool question,
                                           AssistantModel.Tool clarification) {
        if (question != null) offered.add(question);
        if (clarification != null) offered.add(clarification);
        offered.add(reply);
        return List.copyOf(offered);
    }

    private static List<AssistantMetric> metrics(Set<Permission> held) {
        return Arrays.stream(AssistantMetric.values()).filter(metric -> held.contains(metric.permission())).toList();
    }

    /** Drops one argument from a function's schema, for a caller who may not use it. */
    private static void remove(ObjectNode schema, String parameter) {
        if (schema.get("properties") instanceof ObjectNode properties) properties.remove(parameter);
        if (schema.get("required") instanceof ArrayNode required) {
            for (int index = required.size() - 1; index >= 0; index--) {
                if (parameter.equals(required.get(index).asString(null))) required.remove(index);
            }
        }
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

    /** The question function for the metrics the caller may ask about; the others are not named at all. */
    private AssistantModel.Tool question(List<AssistantMetric> metrics) {
        String description = "Answer a question about this clinic's own records. The app computes the answer; you only "
                + "choose the metric and its parameters. "
                + metrics.stream().map(metric -> metric.name() + ": " + meaning(metric) + ".").collect(Collectors.joining(" "))
                + " Examples: " + metrics.stream().map(AssistantCatalog::example).collect(Collectors.joining("; ")) + ".";
        ObjectNode schema = json.createObjectNode().put("type", "object");
        ObjectNode properties = schema.putObject("properties");
        ObjectNode metric = properties.putObject("metric").put("type", "string");
        for (AssistantMetric value : metrics) metric.withArray("enum").add(value.name());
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
        return new AssistantModel.Tool(QUESTION, description, withHeard(schema));
    }

    private static String meaning(AssistantMetric metric) {
        return switch (metric) {
            case APPOINTMENTS -> "how many appointments on a day or in a period";
            case NEXT_APPOINTMENT -> "when the next appointment is, for a named patient or for the clinic";
            case LAST_VISIT -> "when a patient last visited and what was done";
            case VISIT_COUNT -> "how many visits in a period, for the clinic or one patient";
            case PATIENT_COUNT -> "how many patients, and how many are new";
            case PATIENT_ALERTS -> "what the record lists for a patient's diseases, allergies and medicines";
            case PATIENT_BALANCE -> "what a patient still owes or has paid ahead (كم باقي عليه، شقد ذمته)";
        };
    }

    private static String example(AssistantMetric metric) {
        return switch (metric) {
            case APPOINTMENTS -> "«كم موعد عندي بكرا؟» APPOINTMENTS TOMORROW";
            case NEXT_APPOINTMENT -> "«متى موعد ليلى حسن الجاي؟» NEXT_APPOINTMENT";
            case LAST_VISIT -> "«إيمتى آخر مرة إجا علي كاظم؟» LAST_VISIT";
            case VISIT_COUNT -> "«كم مراجعة صار هالشهر؟» VISIT_COUNT THIS_MONTH";
            case PATIENT_COUNT -> "«قديش مريض عندي؟» PATIENT_COUNT";
            case PATIENT_ALERTS -> "«هل عند ليلى حسن حساسية؟» PATIENT_ALERTS";
            case PATIENT_BALANCE -> "«كم باقي على زينب جاسم؟» PATIENT_BALANCE";
        };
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
