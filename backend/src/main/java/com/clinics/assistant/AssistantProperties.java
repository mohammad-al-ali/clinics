package com.clinics.assistant;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * Assistant settings. The provider is any OpenAI-compatible Chat Completions endpoint; the
 * default points at the Gemini API. The API key comes only from the environment.
 */
@ConfigurationProperties("assistant")
public record AssistantProperties(
        @DefaultValue("false") boolean enabled,
        @DefaultValue("https://generativelanguage.googleapis.com/v1beta/openai") String baseUrl,
        @DefaultValue("gemini-3.5-flash-lite") String model,
        @DefaultValue("") String apiKey,
        @DefaultValue("true") boolean audioInput,
        @DefaultValue("required") String toolChoice,
        @DefaultValue("15s") Duration timeout,
        /** Most tokens the model may write in one reply; zero or less sends no cap. */
        @DefaultValue("600") int maxCompletionTokens,
        @DefaultValue("3") int maxConcurrent,
        @DefaultValue("10") int perDoctorPerMinute,
        @DefaultValue("300") int perDoctorPerDay) {

    public boolean configured() {
        return enabled && apiKey != null && !apiKey.isBlank();
    }

    @Override
    public String toString() {
        // Never print the API key.
        return "AssistantProperties[enabled=" + enabled + ", baseUrl=" + baseUrl + ", model=" + model + "]";
    }
}
