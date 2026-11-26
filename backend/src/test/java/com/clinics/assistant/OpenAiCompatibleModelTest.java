package com.clinics.assistant;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Base64;
import java.util.List;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import com.clinics.shared.ApiException;
import com.sun.net.httpserver.HttpServer;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;
import tools.jackson.databind.json.JsonMapper;

/** Runs the adapter against a local stub; no network access or API key is needed. */
class OpenAiCompatibleModelTest {
    private static final String SECRET_ECHO = "ليلى-حسن-0944000001";
    private final ObjectMapper json = new JsonMapper();
    private HttpServer server;
    private volatile String requestBody;
    private volatile String authorization;
    private volatile String contentLength;
    private volatile String transferEncoding;
    private volatile int status;
    private volatile String responseBody;
    private volatile long delayMillis;

    @BeforeEach
    void startStub() throws IOException {
        status = 200;
        delayMillis = 0;
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/v1/chat/completions", exchange -> {
            requestBody = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            authorization = exchange.getRequestHeaders().getFirst("Authorization");
            contentLength = exchange.getRequestHeaders().getFirst("Content-Length");
            transferEncoding = exchange.getRequestHeaders().getFirst("Transfer-Encoding");
            try {
                Thread.sleep(delayMillis);
            } catch (InterruptedException interrupted) {
                Thread.currentThread().interrupt();
            }
            byte[] bytes = responseBody.getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().add("Content-Type", "application/json");
            exchange.sendResponseHeaders(status, bytes.length);
            exchange.getResponseBody().write(bytes);
            exchange.close();
        });
        server.start();
    }

    @AfterEach
    void stopStub() {
        server.stop(0);
    }

    @Test
    void sendsFunctionsAndInlineAudioAndRequiresOneCall() throws Exception {
        responseBody = toolCalls("""
                {"function": {"name": "book_arrival", "arguments": "{\\"heard\\": \\"احجز\\", \\"time\\": \\"10:30\\"}"}}
                """);
        byte[] wav = WavClipTest.wav(16_000, 1, 16, 0.5, false);
        var decision = model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("system text", tools(), null, wav));

        assertThat(decision.function()).isEqualTo("book_arrival");
        assertThat(decision.arguments().path("time").asString()).isEqualTo("10:30");
        assertThat(decision.calls()).hasSize(1);
        JsonNode sent = json.readTree(requestBody);
        assertThat(authorization).isEqualTo("Bearer test-key");
        // Some compatible servers reject chunked bodies, so the length must be declared.
        assertThat(contentLength).isEqualTo(String.valueOf(requestBody.getBytes(StandardCharsets.UTF_8).length));
        assertThat(transferEncoding).isNull();
        assertThat(sent.path("model").asString()).isEqualTo("test-model");
        assertThat(sent.path("tool_choice").asString()).isEqualTo("required");
        assertThat(sent.path("messages").path(0).path("content").asString()).isEqualTo("system text");
        JsonNode audio = sent.path("messages").path(1).path("content").path(1);
        assertThat(audio.path("type").asString()).isEqualTo("input_audio");
        assertThat(audio.path("input_audio").path("format").asString()).isEqualTo("wav");
        assertThat(Base64.getDecoder().decode(audio.path("input_audio").path("data").asString())).isEqualTo(wav);
        assertThat(sent.path("tools").path(0).path("function").path("name").asString()).isEqualTo("book_arrival");
        assertThat(sent.path("tools").path(0).path("function").path("parameters").path("type").asString()).isEqualTo("object");
    }

    @Test
    void sendsTranscriptAsTextIgnoresModelTextAndKeepsUpToThreeCallsInOrder() throws Exception {
        responseBody = """
                {"choices": [{"message": {"role": "assistant", "content": "لا أعرف"}}]}
                """;
        var none = model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "نص تجريبي", null));
        assertThat(none.calls()).isEmpty();
        assertThat(none.function()).isNull();
        assertThat(json.readTree(requestBody).path("messages").path(1).path("content").path(0).path("text").asString())
                .isEqualTo("نص تجريبي");

        responseBody = """
                {"choices": [{"message": {"role": "assistant", "content": "سأحجز لك الآن",
                  "tool_calls": [
                    {"function": {"name": "open_day", "arguments": {"heard": "a"}}},
                    {"function": {"name": "find_patients", "arguments": {"heard": "b"}}},
                    {"function": {"name": "open_patient", "arguments": {"heard": "c"}}},
                    {"function": {"name": "book_arrival", "arguments": {"heard": "d"}}}]}}]}
                """;
        var multiple = model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null));
        assertThat(multiple.calls()).extracting(AssistantModel.Call::function)
                .containsExactly("open_day", "find_patients", "open_patient");
    }

    @Test
    void theContextOpensTheUserMessageAndTheSystemMessageStaysAsGiven() throws Exception {
        responseBody = toolCalls("{\"function\": {\"name\": \"open_day\", \"arguments\": {\"heard\": \"a\"}}}");
        model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("fixed rules", tools(), "Context: 10:00", "نص تجريبي", null));
        JsonNode typed = json.readTree(requestBody).path("messages");
        assertThat(typed.path(0).path("content").asString()).isEqualTo("fixed rules");
        assertThat(typed.path(1).path("content")).hasSize(2);
        assertThat(typed.path(1).path("content").path(0).path("text").asString()).isEqualTo("Context: 10:00");
        assertThat(typed.path(1).path("content").path(1).path("text").asString()).isEqualTo("نص تجريبي");

        byte[] wav = WavClipTest.wav(16_000, 1, 16, 0.5, false);
        model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("fixed rules", tools(), "Context: 10:01", null, wav));
        JsonNode spoken = json.readTree(requestBody).path("messages");
        assertThat(spoken.path(0).path("content").asString()).isEqualTo("fixed rules");
        assertThat(spoken.path(1).path("content")).hasSize(3);
        assertThat(spoken.path(1).path("content").path(0).path("text").asString()).isEqualTo("Context: 10:01");
        assertThat(spoken.path(1).path("content").path(2).path("type").asString()).isEqualTo("input_audio");
    }

    @Test
    void capsTheReplyAndTreatsACutReplyAsAProviderError() throws Exception {
        String call = "{\"function\": {\"name\": \"open_day\", \"arguments\": {\"heard\": \"a\"}}}";
        responseBody = toolCalls(call);
        model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null));
        assertThat(json.readTree(requestBody).path("max_tokens").asInt()).isEqualTo(600);
        model(Duration.ofSeconds(2), 0).decide(new AssistantModel.Request("s", tools(), "x", null));
        assertThat(json.readTree(requestBody).has("max_tokens")).isFalse();

        // A complete reply says why it stopped; only "length" means it was cut.
        responseBody = finished(call, "tool_calls");
        assertThat(model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null)).function())
                .isEqualTo("open_day");
        // Cut after one whole call of several, or with no call at all: neither may be used.
        for (String cut : List.of(finished(call, "length"),
                "{\"choices\": [{\"finish_reason\": \"length\", \"message\": {\"role\": \"assistant\"}}]}")) {
            responseBody = cut;
            assertThatThrownBy(() -> model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null)))
                    .as(cut).isInstanceOf(ApiException.class)
                    .satisfies(error -> assertThat(((ApiException) error).code()).isEqualTo("ASSISTANT_PROVIDER_ERROR"));
        }
    }

    @Test
    void readsTokenUsageWhenTheProviderReportsIt() {
        String call = "{\"function\": {\"name\": \"open_day\", \"arguments\": {\"heard\": \"a\"}}}";
        responseBody = withUsage(toolCalls(call), """
                {"prompt_tokens": 4321, "completion_tokens": 37, "total_tokens": 4400,
                 "prompt_tokens_details": {"cached_tokens": 4096}}""");
        var cached = model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null));
        assertThat(cached.function()).isEqualTo("open_day");
        assertThat(cached.usage().known()).isTrue();
        // The total is the provider's own figure; it can exceed prompt + completion.
        assertThat(cached.usage()).isEqualTo(new AssistantModel.Usage(4321, 37, 4400, 4096));

        // No cache details means nothing was cached; a missing total is the sum.
        responseBody = withUsage(toolCalls(call), "{\"prompt_tokens\": 900, \"completion_tokens\": 20}");
        var plain = model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null));
        assertThat(plain.usage()).isEqualTo(new AssistantModel.Usage(900, 20, 920, 0));

        // A reply without calls still cost tokens.
        responseBody = """
                {"choices": [{"message": {"role": "assistant", "content": "لا أعرف"}}],
                 "usage": {"prompt_tokens": 800, "completion_tokens": 5, "total_tokens": 805}}
                """;
        var none = model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null));
        assertThat(none.calls()).isEmpty();
        assertThat(none.usage()).isEqualTo(new AssistantModel.Usage(800, 5, 805, 0));
    }

    @Test
    void usageIsUnknownNotZeroWhenTheProviderReportsNone() {
        String call = "{\"function\": {\"name\": \"open_day\", \"arguments\": {\"heard\": \"a\"}}}";
        for (String body : List.of(
                toolCalls(call),
                withUsage(toolCalls(call), "null"),
                withUsage(toolCalls(call), "{}"),
                withUsage(toolCalls(call), "{\"prompt_tokens\": 900}"),
                withUsage(toolCalls(call), "{\"prompt_tokens\": null, \"completion_tokens\": null}"),
                withUsage(toolCalls(call), "{\"prompt_tokens\": \"many\", \"completion_tokens\": 20}"))) {
            responseBody = body;
            var decision = model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null));
            assertThat(decision.function()).as(body).isEqualTo("open_day");
            assertThat(decision.usage()).as(body).isSameAs(AssistantModel.Usage.UNKNOWN);
            assertThat(decision.usage().known()).as(body).isFalse();
        }
    }

    @Test
    void providerFailuresMapToStableCodesWithoutEchoingTheProvider() {
        record Case(int status, String body, String code) {}
        for (Case failure : List.of(
                new Case(429, "{\"error\": \"" + SECRET_ECHO + "\"}", "ASSISTANT_UNAVAILABLE"),
                new Case(401, "{\"error\": \"" + SECRET_ECHO + "\"}", "ASSISTANT_UNAVAILABLE"),
                new Case(500, "{\"error\": \"" + SECRET_ECHO + "\"}", "ASSISTANT_PROVIDER_ERROR"),
                new Case(400, "{\"error\": \"" + SECRET_ECHO + "\"}", "ASSISTANT_PROVIDER_ERROR"),
                new Case(200, "not json " + SECRET_ECHO, "ASSISTANT_PROVIDER_ERROR"),
                new Case(200, toolCalls("{\"function\": {\"name\": \"open_day\", \"arguments\": \"{broken " + SECRET_ECHO + "\"}}"),
                        "ASSISTANT_PROVIDER_ERROR"))) {
            status = failure.status();
            responseBody = failure.body();
            assertThatThrownBy(() -> model(Duration.ofSeconds(2)).decide(new AssistantModel.Request("s", tools(), "x", null)))
                    .isInstanceOf(ApiException.class)
                    .satisfies(error -> {
                        assertThat(((ApiException) error).code()).isEqualTo(failure.code());
                        assertThat(error.getMessage()).doesNotContain(SECRET_ECHO);
                    });
        }
    }

    @Test
    void slowAndUnreachableProvidersMapToTimeoutAndUnavailable() {
        responseBody = toolCalls("{\"function\": {\"name\": \"open_day\", \"arguments\": {}}}");
        delayMillis = 1500;
        assertThatThrownBy(() -> model(Duration.ofMillis(300)).decide(new AssistantModel.Request("s", tools(), "x", null)))
                .isInstanceOf(ApiException.class)
                .satisfies(error -> assertThat(((ApiException) error).code()).isEqualTo("ASSISTANT_TIMEOUT"));

        int closedPort;
        try (var socket = new java.net.ServerSocket(0, 1, java.net.InetAddress.getLoopbackAddress())) {
            closedPort = socket.getLocalPort();
        } catch (IOException error) {
            throw new IllegalStateException(error);
        }
        var unreachable = new OpenAiCompatibleModel(new AssistantProperties(true, "http://127.0.0.1:" + closedPort,
                "test-model", "test-key", true, "required", Duration.ofSeconds(2), 600, 3, 10, 300), json);
        assertThatThrownBy(() -> unreachable.decide(new AssistantModel.Request("s", tools(), "x", null)))
                .isInstanceOf(ApiException.class)
                .satisfies(error -> assertThat(((ApiException) error).code()).isEqualTo("ASSISTANT_UNAVAILABLE"));
    }

    private OpenAiCompatibleModel model(Duration timeout) {
        return model(timeout, 600);
    }

    private OpenAiCompatibleModel model(Duration timeout, int maxCompletionTokens) {
        String base = "http://127.0.0.1:" + server.getAddress().getPort() + "/v1/";
        return new OpenAiCompatibleModel(new AssistantProperties(true, base, "test-model", "test-key", true, "required",
                timeout, maxCompletionTokens, 3, 10, 300), json);
    }

    private List<AssistantModel.Tool> tools() {
        return List.of(new AssistantModel.Tool("book_arrival", "Book.",
                json.createObjectNode().put("type", "object")));
    }

    private static String toolCalls(String calls) {
        return "{\"choices\": [{\"message\": {\"role\": \"assistant\", \"tool_calls\": [" + calls + "]}}]}";
    }

    private static String finished(String calls, String reason) {
        return "{\"choices\": [{\"finish_reason\": \"" + reason + "\", \"message\": {\"role\": \"assistant\", "
                + "\"tool_calls\": [" + calls + "]}}]}";
    }

    /** Adds a {@code usage} member to a response object. */
    private static String withUsage(String response, String usage) {
        return response.substring(0, response.lastIndexOf('}')) + ", \"usage\": " + usage + "}";
    }
}
