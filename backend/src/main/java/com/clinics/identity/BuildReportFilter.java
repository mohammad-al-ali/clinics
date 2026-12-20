package com.clinics.identity;

import java.io.IOException;
import java.time.Instant;
import java.util.OptionalInt;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;
import com.clinics.updates.AppId;
import com.clinics.updates.BuildReports;

/**
 * Remembers which build of the doctors' app a clinic last used, from X-Clinics-Build on a request of a signed-in current
 * member (the owner's adoption count). Cheap by design: {@link BuildReports} writes only a changed value or an hourly one.
 * A request that names no build, or another app, records nothing.
 */
final class BuildReportFilter extends OncePerRequestFilter {
    private final ClinicContext clinics;
    private final BuildReports reports;

    BuildReportFilter(ClinicContext clinics, BuildReports reports) {
        this.clinics = clinics;
        this.reports = reports;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !ApiPaths.isApi(ApiPaths.of(request)) || request.getHeader(AppPolicyFilter.BUILD) == null;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        OptionalInt build = AppPolicyFilter.build(request);
        Authentication authentication = SecurityContextHolder.getContext().getAuthentication();
        if (build.isPresent() && AppPolicyFilter.app(request) == AppId.DOCTOR && authentication != null
                && authentication.isAuthenticated() && !(authentication instanceof AnonymousAuthenticationToken)) {
            clinics.find(authentication).ifPresent(actor -> reports.report(actor.clinicId(), build.getAsInt(), Instant.now()));
        }
        chain.doFilter(request, response);
    }
}
