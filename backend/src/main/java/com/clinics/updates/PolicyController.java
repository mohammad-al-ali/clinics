package com.clinics.updates;

import java.time.Instant;
import jakarta.servlet.http.HttpServletRequest;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.shared.ApiException;

/**
 * The one public route about updates: what a build of an app must do. No session, no patient or clinic data, only what the
 * owner published about releases. It is also the answer's body inside the 426 the server gives an old build.
 */
@RestController
@RequestMapping("/api/app")
class PolicyController {
    private final UpdatePolicies policies;
    private final PolicyRateLimiter limiter;

    PolicyController(UpdatePolicies policies, PolicyRateLimiter limiter) {
        this.policies = policies;
        this.limiter = limiter;
    }

    @GetMapping("/policy")
    ResponseEntity<UpdatePolicy.Decision> policy(@RequestParam String app, @RequestParam int build,
                                                 @RequestParam(required = false) String installId, HttpServletRequest request) {
        if (!limiter.allow(request.getRemoteAddr())) {
            throw new ApiException(HttpStatus.TOO_MANY_REQUESTS, "RATE_LIMITED", "Too many requests. Try again shortly.",
                    java.util.Map.of(), 60L);
        }
        AppId id = AppId.parse(app).orElseThrow(() -> ApiException.invalid("Unknown app."));
        if (build < 0) throw ApiException.invalid("A build is a whole number from 0.");
        return ResponseEntity.ok().cacheControl(CacheControl.noStore()).body(policies.evaluate(id, build, installId, Instant.now()));
    }
}
