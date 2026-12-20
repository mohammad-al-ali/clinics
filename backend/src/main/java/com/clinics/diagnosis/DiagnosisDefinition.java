package com.clinics.diagnosis;

import java.math.BigDecimal;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Pattern;
import com.clinics.dental.ToothState;
import tools.jackson.databind.JsonNode;

/**
 * A diagnosis template's definition (D87, C2) read from its stored JSON: sections of fields. Only what answers are
 * checked against is kept (the sections' titles and the labels are for the screen). A definition is data the server
 * seeds or, later, validates when a clinic saves a copy, so a malformed one is a server error and not the caller's.
 *
 * <pre>
 * {"reviewed": false, "sections": [{"id": "complaint", "title": "...", "fields": [
 *    {"id": "pain", "type": "choice", "label": "...", "required": true,
 *     "options": [{"value": "MILD", "label": "...", "suggestsState": "CARIES"}],
 *     "min": 0, "max": 10, "maxLength": 500, "maxRows": 64, "noteMaxLength": 300}]}]}
 * </pre>
 */
final class DiagnosisDefinition {
    /** A choice's value and the tooth state the client offers when it is chosen; null when it suggests none. */
    record Option(String value, String label, ToothState suggestsState) {}

    record Field(String id, DiagnosisFieldType type, boolean required, List<Option> options, BigDecimal min,
                 BigDecimal max, int maxLength, int maxRows, int noteMaxLength) {
        Option option(String value) {
            return options.stream().filter(option -> option.value().equals(value)).findFirst().orElse(null);
        }
    }

    static final int DEFAULT_TEXT = 1000;
    static final int MAX_TEXT = 4000;
    static final int DEFAULT_ROWS = 64;
    static final int MAX_ROWS = 200;
    static final int DEFAULT_NOTE = 300;
    static final int MAX_NOTE = 1000;
    /** A number answer never exceeds this in size, whatever the field says. */
    static final BigDecimal LIMIT = BigDecimal.valueOf(1_000_000_000L);

    private static final Pattern ID = Pattern.compile("^[A-Za-z][A-Za-z0-9]{0,39}$");
    private static final Pattern VALUE = Pattern.compile("^[A-Z][A-Z0-9_]{0,39}$");

    private final List<Field> fields;

    private DiagnosisDefinition(List<Field> fields) {
        this.fields = fields;
    }

    /** Every field of every section, in the order the template lists them. */
    List<Field> fields() {
        return fields;
    }

    static DiagnosisDefinition parse(JsonNode definition) {
        JsonNode sections = definition.path("sections");
        if (!sections.isArray()) throw malformed();
        var fields = new ArrayList<Field>();
        var ids = new HashSet<String>();
        for (JsonNode section : sections) {
            JsonNode listed = section.path("fields");
            if (!listed.isArray()) throw malformed();
            for (JsonNode field : listed) {
                Field parsed = field(field);
                if (!ids.add(parsed.id())) throw malformed();
                fields.add(parsed);
            }
        }
        return new DiagnosisDefinition(List.copyOf(fields));
    }

    private static Field field(JsonNode node) {
        String id = node.path("id").stringValue("");
        if (!ID.matcher(id).matches()) throw malformed();
        DiagnosisFieldType type = DiagnosisFieldType.of(node.path("type").stringValue(""));
        var options = new ArrayList<Option>();
        Set<String> values = new HashSet<>();
        for (JsonNode option : node.path("options")) {
            String value = option.path("value").stringValue("");
            if (!VALUE.matcher(value).matches() || !values.add(value)) throw malformed();
            String suggests = option.path("suggestsState").stringValue(null);
            options.add(new Option(value, option.path("label").stringValue(""), suggests == null ? null : state(suggests)));
        }
        if (type.hasOptions() && options.isEmpty()) throw malformed();
        BigDecimal min = node.path("min").isNumber() ? node.path("min").decimalValue() : LIMIT.negate();
        BigDecimal max = node.path("max").isNumber() ? node.path("max").decimalValue() : LIMIT;
        return new Field(id, type, node.path("required").booleanValue(false), List.copyOf(options), min, max,
                Math.min(MAX_TEXT, node.path("maxLength").intValue(DEFAULT_TEXT)),
                Math.min(MAX_ROWS, node.path("maxRows").intValue(DEFAULT_ROWS)),
                Math.min(MAX_NOTE, node.path("noteMaxLength").intValue(DEFAULT_NOTE)));
    }

    private static ToothState state(String name) {
        try {
            return ToothState.valueOf(name);
        } catch (IllegalArgumentException unknown) {
            throw malformed();
        }
    }

    private static IllegalStateException malformed() {
        return new IllegalStateException("A diagnosis template has a malformed definition.");
    }
}
