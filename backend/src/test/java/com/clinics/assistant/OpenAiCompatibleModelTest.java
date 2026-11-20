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
                "test-model", "test-key", true, "required", Duration.ofSeconds(2), 3, 10, 300), json);
        assertThatThrownBy(() -> unreachable.decide(new AssistantModel.Request("s", tools(), "x", null)))
                .isInstanceOf(ApiException.class)
                .satisfies(error -> assertThat(((ApiException) error).code()).isEqualTo("ASSISTANT_UNAVAILABLE"));
    }

    private OpenAiCompatibleModel model(Duration timeout) {
        String base = "http://127.0.0.1:" + server.getAddress().getPort() + "/v1/";
        return new OpenAiCompatibleModel(new AssistantProperties(true, base, "test-model", "test-key", true, "required",
                timeout, 3, 10, 300), json);
    }

    private List<AssistantModel.Tool> tools() {
        return List.of(new AssistantModel.Tool("book_arrival", "Book.",
                json.createObjectNode().put("type", "object")));
    }

    private static String toolCalls(String calls) {
        return "{\"choices\": [{\"message\": {\"role\": \"assistant\", \"tool_calls\": [" + calls + "]}}]}";
    }
}
