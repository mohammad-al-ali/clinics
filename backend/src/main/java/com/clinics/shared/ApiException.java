package com.clinics.shared;

import java.util.Map;
import org.springframework.http.HttpStatus;

public class ApiException extends RuntimeException {
    private final HttpStatus status;
    private final String code;
    private final Map<String, Object> properties;
    private final Long retryAfterSeconds;

    public ApiException(HttpStatus status, String code, String message) {
        this(status, code, message, Map.of(), null);
    }

    /**
     * {@code properties} are extra fields of the problem body (never request values), and
     * {@code retryAfterSeconds} becomes the Retry-After header; both may be empty or null.
     */
    public ApiException(HttpStatus status, String code, String message, Map<String, Object> properties,
                        Long retryAfterSeconds) {
        super(message);
        this.status = status;
        this.code = code;
        this.properties = Map.copyOf(properties);
        this.retryAfterSeconds = retryAfterSeconds;
    }

    public HttpStatus status() { return status; }
    public String code() { return code; }
    public Map<String, Object> properties() { return properties; }
    /** Seconds to wait before retrying, or null when the answer carries no Retry-After header. */
    public Long retryAfterSeconds() { return retryAfterSeconds; }

    public static ApiException notFound() {
        return new ApiException(HttpStatus.NOT_FOUND, "NOT_FOUND", "Resource not found.");
    }

    /** The caller lacks the permission. The same answer whether or not the record exists. */
    public static ApiException denied() {
        return new ApiException(HttpStatus.FORBIDDEN, "ACCESS_DENIED", "You do not have permission for this action.");
    }

    /** No signed-in account with an active clinic membership. */
    public static ApiException unauthenticated() {
        return new ApiException(HttpStatus.UNAUTHORIZED, "AUTHENTICATION_REQUIRED", "Sign in to continue.");
    }

    public static ApiException invalid(String message) {
        return new ApiException(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", message);
    }

    public static ApiException conflict(String code, String message) {
        return new ApiException(HttpStatus.CONFLICT, code, message);
    }

    /** Too many failed sign-ins; try again after {@code retryAfterSeconds}. */
    public static ApiException tooManyAttempts(long retryAfterSeconds) {
        return new ApiException(HttpStatus.TOO_MANY_REQUESTS, "TOO_MANY_ATTEMPTS", "Too many attempts. Try again later.",
                Map.of(), retryAfterSeconds);
    }
}
