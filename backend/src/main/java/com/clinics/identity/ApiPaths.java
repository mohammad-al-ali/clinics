package com.clinics.identity;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.util.UriUtils;

/**
 * The one way the security filters read the path of a request. Tomcat and Spring MVC route on the decoded path, so
 * {@code /%61pi/patients} reaches {@code /api/patients}; a filter that tested the raw text of the URI
 * ({@code getRequestURI()}) saw something that did not start with {@code /api/} and let the request past the licence,
 * the sign-in lock and the registration gate. Every filter now decides on {@link #of(HttpServletRequest)}, and
 * {@link Guard} refuses any request to the API whose path carries an encoded character, so the two spellings cannot
 * differ. No client of this API needs one: ids are UUIDs and tooth numbers, and text such as a search term travels in the
 * query string, which is not part of the path.
 */
final class ApiPaths {
    private ApiPaths() {}

    /** The decoded path inside the application: what the container and Spring MVC route on. */
    static String of(HttpServletRequest request) {
        String servletPath = request.getServletPath();
        String pathInfo = request.getPathInfo();
        String routed = (servletPath == null ? "" : servletPath) + (pathInfo == null ? "" : pathInfo);
        if (!routed.isEmpty()) return routed;
        // A request that was not routed by a container (a mock one) has only its raw URI.
        String raw = rawPath(request);
        try {
            return raw.indexOf('%') < 0 ? raw : UriUtils.decode(raw, StandardCharsets.UTF_8);
        } catch (IllegalArgumentException malformed) {
            return raw;
        }
    }

    /** The path as it came on the wire, without the context path and without the query. */
    static String rawPath(HttpServletRequest request) {
        String uri = request.getRequestURI();
        String context = request.getContextPath();
        return context == null || context.isEmpty() ? uri : uri.substring(context.length());
    }

    /** The record routes and the account routes: everything under {@code /api}. */
    static boolean isApi(String path) {
        return path.equals("/api") || path.startsWith("/api/");
    }

    private static boolean isApiOrAdmin(String path) {
        String lower = path.toLowerCase(java.util.Locale.ROOT);
        return lower.equals("/api") || lower.startsWith("/api/") || lower.equals("/admin") || lower.startsWith("/admin/");
    }

    /** Answers 400 INVALID_PATH to an API or administrator request whose path contains an encoded character. */
    static final class Guard extends OncePerRequestFilter {
        @Override
        protected boolean shouldNotFilter(HttpServletRequest request) {
            // Without a percent sign the raw and the decoded path are the same text, and the filters read it as it is.
            return rawPath(request).indexOf('%') < 0;
        }

        @Override
        protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
                throws ServletException, IOException {
            String raw = rawPath(request);
            if (isApiOrAdmin(ApiPaths.of(request)) || isApiOrAdmin(raw)) {
                response.setStatus(400);
                response.setContentType("application/problem+json");
                response.getWriter().write("{\"type\":\"about:blank\",\"status\":400,\"code\":\"INVALID_PATH\"}");
                return;
            }
            chain.doFilter(request, response);
        }
    }
}
