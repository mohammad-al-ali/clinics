package com.clinics.assistant;

import java.net.SocketTimeoutException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpTimeoutException;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestClientResponseException;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * Calls an OpenAI-compatible Chat Completions endpoint (for example the Gemini API) with the
 * assistant's functions and asks for function calls. Audio is sent inline as WAV.
 * Provider responses and error bodies are never logged or returned, because they can echo the
 * doctor's words.
 */
public final class OpenAiCompatibleModel implements AssistantModel {
    private static final Logger log = LoggerFactory.getLogger(OpenAiCompatibleModel.class);

    private final AssistantProperties properties;
    private final ObjectMapper json;
    private final RestClient http;
    private final URI endpoint;

    public OpenAiCompatibleModel(AssistantProperties properties, ObjectMapper json) {
        this.properties = properties;
        this.json = json;
        var factory = new JdkClientHttpRequestFactory(
                HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build());
        factory.setReadTimeout(properties.timeout());
        this.http = RestClient.builder().requestFactory(factory).build();
        this.endpoint = URI.create(properties.baseUrl().replaceAll("/+$", "") + "/chat/completions");
    }

    @Override
    public boolean available() {
        return true;
    }

    @Override
    public boolean acceptsAudio() {
        return properties.audioInput();
    }

    @Override
    public Decision decide(Request request) {
        // Serialize first so the request carries a Content-Length. A streamed (chunked) body is
        // rejected by some OpenAI-compatible servers and proxies.
        byte[] payload;
        try {
            payload = json.writeValueAsBytes(body(request));
        } catch (JacksonException error) {
            throw AssistantErrors.provider();
        }
        JsonNode response;
        try {
            response = http.post().uri(endpoint)
                    .header(HttpHeaders.AUTHORIZATION, "Bearer " + properties.apiKey())
                    .contentType(MediaType.APPLICATION_JSON)
                    .contentLength(payload.length)
                    .body(payload)
                    .retrieve()
                    .body(JsonNode.class);
        } catch (RestClientResponseException error) {
            int status = error.getStatusCode().value();
            log.warn("Assistant provider answered HTTP {}", status);
            // Bad keys, missing access and exhausted quotas are not the doctor's error.
            if (status == 401 || status == 403 || status == 429) throw AssistantErrors.unavailable();
            throw AssistantErrors.provider();
        } catch (ResourceAccessException error) {
            if (timedOut(error)) {
                log.warn("Assistant provider timed out");
                throw AssistantErrors.timeout();
            }
            log.warn("Assistant provider is unreachable");
            throw AssistantErrors.unavailable();
        } catch (RestClientException error) {
            log.warn("Assistant provider answer could not be read");
            throw AssistantErrors.provider();
        }
        return decision(response);
    }

    /** The request body exactly as sent. Package-private so its size can be measured without a call. */
    ObjectNode body(Request request) {
        ObjectNode root = json.createObjectNode();
        root.put("model", properties.model());
        root.put("temperature", 0);
        ArrayNode messages = root.putArray("messages");
        messages.addObject().put("role", "system").put("content", request.system());
        ArrayNode content = messages.addObject().put("role", "user").putArray("content");
        // What changes with each request comes after the system message, which stays cacheable.
        if (request.context() != null && !request.context().isBlank()) {
            content.addObject().put("type", "text").put("text", request.context());
        }
        if (request.wav() != null) {
            content.addObject().put("type", "text").put("text", "The dentist's request is in this audio clip.");
            content.addObject().put("type", "input_audio").putObject("input_audio")
                    .put("data", Base64.getEncoder().encodeToString(request.wav()))
                    .put("format", "wav");
        } else {
            content.addObject().put("type", "text").put("text", request.transcript());
        }
        ArrayNode tools = root.putArray("tools");
        for (Tool tool : request.tools()) {
            ObjectNode function = tools.addObject().put("type", "function").putObject("function");
            function.put("name", tool.name());
            function.put("description", tool.description());
            function.set("parameters", tool.parameters());
        }
        root.put("tool_choice", properties.toolChoice());
        // The widely accepted name for the cap; zero or less sends none, for a provider that refuses it.
        if (properties.maxCompletionTokens() > 0) root.put("max_tokens", properties.maxCompletionTokens());
        return root;
    }

    /**
     * Reads the function calls. Any text the model wrote is ignored: the app writes every reply.
     * A reply without calls is "not understood", decided by the caller. A reply the provider cut
     * short ({@code finish_reason} "length") is a provider error.
     */
    private Decision decision(JsonNode response) {
        if (response == null) throw AssistantErrors.provider();
        Usage usage = usage(response.path("usage"));
        JsonNode choice = response.path("choices").path(0);
        // A reply cut at the token cap can hold half a call or miss later ones; never use part of it.
        if ("length".equals(choice.path("finish_reason").asString(""))) {
            log.warn("Assistant provider reply was cut at the completion token cap");
            throw AssistantErrors.provider();
        }
        JsonNode calls = choice.path("message").path("tool_calls");
        if (!calls.isArray() || calls.isEmpty()) return new Decision(List.of(), usage);
        var read = new ArrayList<Call>();
        for (JsonNode call : calls) {
            if (read.size() == MAX_CALLS) break;
            JsonNode function = call.path("function");
            String name = function.path("name").asString("");
            JsonNode arguments = function.path("arguments");
            if (arguments.isString()) {
                try {
                    arguments = json.readTree(arguments.stringValue());
                } catch (JacksonException error) {
                    throw AssistantErrors.provider();
                }
            }
            if (name.isBlank() || arguments == null || !arguments.isObject()) throw AssistantErrors.provider();
            read.add(new Call(name, arguments));
        }
        return new Decision(read, usage);
    }

    /**
     * Reads the provider's token counts. They are unknown unless both the prompt and completion
     * counts are present; a missing total is their sum, and a missing cached count is zero.
     */
    private static Usage usage(JsonNode usage) {
        int prompt = count(usage.path("prompt_tokens"));
        int completion = count(usage.path("completion_tokens"));
        if (prompt < 0 || completion < 0) return Usage.UNKNOWN;
        int total = count(usage.path("total_tokens"));
        int cached = count(usage.path("prompt_tokens_details").path("cached_tokens"));
        return new Usage(prompt, completion, total < 0 ? prompt + completion : total, Math.max(cached, 0));
    }

    /** A token count, or -1 when the node is not a non-negative whole number. */
    private static int count(JsonNode node) {
        return node.isIntegralNumber() && node.canConvertToInt() && node.intValue() >= 0 ? node.intValue() : -1;
    }

    private static boolean timedOut(Throwable error) {
        for (Throwable cause = error; cause != null; cause = cause.getCause()) {
            if (cause instanceof HttpTimeoutException || cause instanceof SocketTimeoutException) return true;
        }
        return false;
    }
}
