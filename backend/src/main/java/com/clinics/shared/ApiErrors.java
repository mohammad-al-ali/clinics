package com.clinics.shared;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.ConstraintViolationException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.ProblemDetail;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingRequestHeaderException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.multipart.MaxUploadSizeExceededException;
import org.springframework.web.multipart.support.MissingServletRequestPartException;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;

@RestControllerAdvice
public class ApiErrors {
    @ExceptionHandler(ApiException.class)
    ResponseEntity<ProblemDetail> domain(ApiException error) {
        ProblemDetail problem = problem(error.status(), error.code(), error.getMessage());
        error.properties().forEach(problem::setProperty);
        var response = ResponseEntity.status(error.status());
        if (error.retryAfterSeconds() != null) response.header(HttpHeaders.RETRY_AFTER, error.retryAfterSeconds().toString());
        return response.body(problem);
    }

    @ExceptionHandler({MethodArgumentNotValidException.class, ConstraintViolationException.class,
            HandlerMethodValidationException.class, HttpMessageNotReadableException.class,
            MissingRequestHeaderException.class, MissingServletRequestParameterException.class,
            MethodArgumentTypeMismatchException.class,
            MissingServletRequestPartException.class})
    ProblemDetail invalid(Exception error) {
        // Never include rejected values: request bodies can contain credentials or clinical data.
        return problem(HttpStatus.BAD_REQUEST, "VALIDATION_FAILED", "Check the request fields and formats.");
    }

    @ExceptionHandler(DataIntegrityViolationException.class)
    ProblemDetail conflict(DataIntegrityViolationException error) {
        return problem(HttpStatus.CONFLICT, "DATA_CONFLICT", "The operation conflicts with an existing record.");
    }

    @ExceptionHandler(MaxUploadSizeExceededException.class)
    ProblemDetail uploadTooLarge(MaxUploadSizeExceededException error, HttpServletRequest request) {
        if (request.getRequestURI().startsWith("/api/assistant/")) {
            return problem(HttpStatus.CONTENT_TOO_LARGE, "AUDIO_TOO_LARGE", "The recording exceeds the upload limit.");
        }
        return problem(HttpStatus.CONTENT_TOO_LARGE, "ATTACHMENT_TOO_LARGE", "File exceeds the upload limit.");
    }

    private ProblemDetail problem(HttpStatus status, String code, String detail) {
        var problem = ProblemDetail.forStatusAndDetail(status, detail);
        problem.setProperty("code", code);
        return problem;
    }
}
