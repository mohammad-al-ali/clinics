package com.clinics.assistant;

import org.springframework.http.HttpStatus;
import com.clinics.shared.ApiException;

/** Stable assistant error codes. Messages never repeat request or provider content. */
final class AssistantErrors {
    private AssistantErrors() {}

    static ApiException unavailable() {
        return new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "ASSISTANT_UNAVAILABLE",
                "The assistant is unavailable. Continue manually.");
    }

    static ApiException timeout() {
        return new ApiException(HttpStatus.GATEWAY_TIMEOUT, "ASSISTANT_TIMEOUT", "The assistant did not answer in time.");
    }

    static ApiException provider() {
        return new ApiException(HttpStatus.BAD_GATEWAY, "ASSISTANT_PROVIDER_ERROR",
                "The assistant returned an unusable answer.");
    }

    static ApiException rateLimited() {
        return new ApiException(HttpStatus.TOO_MANY_REQUESTS, "ASSISTANT_RATE_LIMITED",
                "Too many assistant requests. Try again shortly.");
    }

    static ApiException audioTooLarge() {
        return new ApiException(HttpStatus.CONTENT_TOO_LARGE, "AUDIO_TOO_LARGE",
                "The recording exceeds 15 seconds or the size limit.");
    }

    static ApiException unsupportedAudio() {
        return new ApiException(HttpStatus.UNSUPPORTED_MEDIA_TYPE, "UNSUPPORTED_AUDIO", "Send 16-bit mono PCM WAV audio.");
    }
}
