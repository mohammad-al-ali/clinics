package com.clinics.diagnosis;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import com.clinics.dental.ToothChartService;
import com.clinics.shared.ApiException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.JsonNodeFactory;
import tools.jackson.databind.node.ObjectNode;

/**
 * Checks the answers of a diagnosis form against its template (D87, C2) and returns them in one canonical shape:
 * only the fields that were answered, in the template's order, text stripped, numbers as a whole number or a double,
 * choices in the options' order. An answer that is empty (blank text, no choice made, no rows) counts as not answered.
 * Required fields are enforced only when the form is completed, never while it is a draft. Messages name the template's
 * own field ids and never repeat what the caller sent.
 */
final class DiagnosisAnswers {
    private static final JsonNodeFactory NODES = JsonNodeFactory.instance;
    private static final int YEAR_FROM = 1900;
    private static final int YEAR_TO = 2100;

    private DiagnosisAnswers() {}

    static ObjectNode check(DiagnosisDefinition definition, JsonNode answers, boolean complete) {
        if (answers == null || !answers.isObject()) throw invalid("The answers must be an object keyed by field id.");
        Set<String> known = new HashSet<>();
        definition.fields().forEach(field -> known.add(field.id()));
        for (String name : answers.propertyNames()) {
            if (!known.contains(name)) throw invalid("The answers name a field the template does not have.");
        }
        ObjectNode clean = NODES.objectNode();
        for (DiagnosisDefinition.Field field : definition.fields()) {
            JsonNode value = answers.get(field.id());
            JsonNode answer = value == null || value.isNull() ? null : answer(field, value);
            if (answer == null) {
                if (complete && field.required()) throw invalid("Answer the required field " + field.id() + ".");
                continue;
            }
            clean.set(field.id(), answer);
        }
        return clean;
    }

    /** The canonical answer, or null when the value is empty. */
    private static JsonNode answer(DiagnosisDefinition.Field field, JsonNode value) {
        return switch (field.type()) {
            case CHOICE -> choice(field, value);
            case MULTI_CHOICE -> multiChoice(field, value);
            case NUMBER -> number(field, value);
            case TEXT -> text(field, value);
            case DATE -> date(field, value);
            case TOOTH -> tooth(field, value);
            case TOOTH_FINDINGS -> findings(field, value);
        };
    }

    private static JsonNode choice(DiagnosisDefinition.Field field, JsonNode value) {
        if (!value.isString() || field.option(value.stringValue()) == null) {
            throw invalid("Field " + field.id() + " must be one of its options.");
        }
        return NODES.stringNode(value.stringValue());
    }

    private static JsonNode multiChoice(DiagnosisDefinition.Field field, JsonNode value) {
        if (!value.isArray()) throw invalid("Field " + field.id() + " must be a list of its options.");
        Set<String> chosen = new LinkedHashSet<>();
        for (JsonNode item : value) {
            if (!item.isString() || field.option(item.stringValue()) == null) {
                throw invalid("Field " + field.id() + " must be a list of its options.");
            }
            chosen.add(item.stringValue());
        }
        if (chosen.isEmpty()) return null;
        ArrayNode list = NODES.arrayNode();
        // In the order of the options, so the same choice is stored the same way whatever order it was sent in.
        for (DiagnosisDefinition.Option option : field.options()) {
            if (chosen.contains(option.value())) list.add(option.value());
        }
        return list;
    }

    private static JsonNode number(DiagnosisDefinition.Field field, JsonNode value) {
        if (!value.isNumber()) throw invalid("Field " + field.id() + " must be a number.");
        BigDecimal number = value.decimalValue();
        if (number.abs().compareTo(DiagnosisDefinition.LIMIT) > 0 || number.compareTo(field.min()) < 0
                || number.compareTo(field.max()) > 0) {
            throw invalid("Field " + field.id() + " is outside its range.");
        }
        BigDecimal trimmed = number.stripTrailingZeros();
        return trimmed.scale() <= 0 ? NODES.numberNode(trimmed.longValueExact()) : NODES.numberNode(trimmed.doubleValue());
    }

    private static JsonNode text(DiagnosisDefinition.Field field, JsonNode value) {
        String text = text(value, field.maxLength(), "Field " + field.id());
        return text == null ? null : NODES.stringNode(text);
    }

    private static JsonNode date(DiagnosisDefinition.Field field, JsonNode value) {
        if (!value.isString()) throw invalid("Field " + field.id() + " must be a date such as 2026-12-20.");
        if (value.stringValue().isBlank()) return null;
        try {
            LocalDate date = LocalDate.parse(value.stringValue());
            if (date.getYear() < YEAR_FROM || date.getYear() > YEAR_TO) {
                throw invalid("Field " + field.id() + " is outside the supported dates.");
            }
            return NODES.stringNode(date.toString());
        } catch (DateTimeParseException notADate) {
            throw invalid("Field " + field.id() + " must be a date such as 2026-12-20.");
        }
    }

    private static JsonNode tooth(DiagnosisDefinition.Field field, JsonNode value) {
        if (!value.isString() || !ToothChartService.TOOTH.matcher(value.stringValue()).matches()) {
            throw invalid("Field " + field.id() + " must be an FDI tooth code such as 36 or 84.");
        }
        return NODES.stringNode(value.stringValue());
    }

    private static JsonNode findings(DiagnosisDefinition.Field field, JsonNode value) {
        if (!value.isArray()) throw invalid("Field " + field.id() + " must be a list of findings.");
        if (value.size() > field.maxRows()) throw invalid("Field " + field.id() + " has too many findings.");
        ArrayNode rows = NODES.arrayNode();
        Set<List<String>> seen = new HashSet<>();
        for (JsonNode row : value) {
            if (!row.isObject()) throw invalid("Each finding must be an object with a tooth and a finding.");
            for (String name : row.propertyNames()) {
                if (!List.of("tooth", "finding", "note").contains(name)) {
                    throw invalid("A finding has only a tooth, a finding, and a note.");
                }
            }
            JsonNode tooth = row.get("tooth");
            if (tooth == null || !tooth.isString() || !ToothChartService.TOOTH.matcher(tooth.stringValue()).matches()) {
                throw invalid("Each finding needs an FDI tooth code such as 36 or 84.");
            }
            JsonNode finding = row.get("finding");
            if (finding == null || !finding.isString() || field.option(finding.stringValue()) == null) {
                throw invalid("Each finding must be one of the options of field " + field.id() + ".");
            }
            if (!seen.add(List.of(tooth.stringValue(), finding.stringValue()))) {
                throw invalid("The same finding is listed twice for one tooth.");
            }
            String note = row.get("note") == null || row.get("note").isNull() ? null
                    : text(row.get("note"), field.noteMaxLength(), "A finding's note");
            ObjectNode clean = NODES.objectNode();
            clean.put("tooth", tooth.stringValue());
            clean.put("finding", finding.stringValue());
            if (note != null) clean.put("note", note);
            rows.add(clean);
        }
        return rows.isEmpty() ? null : rows;
    }

    /** Stripped text within the limit, or null when blank. */
    private static String text(JsonNode value, int limit, String what) {
        if (!value.isString()) throw invalid(what + " must be text.");
        String text = value.stringValue().strip();
        if (text.codePointCount(0, text.length()) > limit) throw invalid(what + " is longer than " + limit + " characters.");
        return text.isEmpty() ? null : text;
    }

    private static ApiException invalid(String message) {
        return ApiException.invalid(message);
    }
}
