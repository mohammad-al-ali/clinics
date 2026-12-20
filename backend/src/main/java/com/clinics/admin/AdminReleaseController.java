package com.clinics.admin;

import java.time.Instant;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.shared.ApiException;
import com.clinics.updates.AppId;
import com.clinics.updates.ReleaseRequirement;

/**
 * The owner's decisions about builds of the apps (docs/RELEASES.md, "Update policy"). Every route needs a FULL administrator
 * token. The routes that can force doctors to update take {@code dryRun=true} to say how many clinics they would reach.
 */
@RestController
@RequestMapping("/admin/api")
class AdminReleaseController {
    record NewReleaseRequest(@NotBlank @Size(max = 10) String app, @NotNull Integer build, @NotBlank @Size(max = 40) String versionName,
                             @NotBlank @Size(max = 500) String apkUrl, @NotBlank @Size(max = 64) String sha256, @NotNull Long sizeBytes,
                             @Size(max = 1000) String notesAr) {}

    /** The version the caller last read; leaving it out skips the stale check for a transition the state rules already guard. */
    record VersionRequest(Integer version) {}

    record RevokeRequest(@NotBlank @Size(max = 200) String reason, Integer version) {}

    record RequirementRequest(@NotNull ReleaseRequirement requirement, Instant mandatoryFrom, Integer rolloutPercent, @NotNull Integer version) {}

    record PolicyRequest(@NotNull Integer minBuild, @Size(max = 300) String maintenanceMessage, Instant maintenanceUntil, @NotNull Integer version) {}

    private final AdminReleases releases;

    AdminReleaseController(AdminReleases releases) {
        this.releases = releases;
    }

    @GetMapping("/releases")
    AdminReleases.Listing list(@RequestParam(defaultValue = "DOCTOR") String app) {
        return releases.list(AppId.parse(app).orElseThrow(() -> ApiException.invalid("The app is DOCTOR or ADMIN.")));
    }

    @PostMapping("/releases")
    @ResponseStatus(HttpStatus.CREATED)
    AdminReleases.ReleaseView register(Authentication authentication, @Valid @RequestBody NewReleaseRequest request) {
        return releases.register(principal(authentication), new AdminReleases.NewRelease(request.app(), request.build(),
                request.versionName(), request.apkUrl(), request.sha256(), request.sizeBytes(), request.notesAr()));
    }

    @PostMapping("/releases/{app}/{build}/publish")
    AdminReleases.ReleaseResult publish(Authentication authentication, @PathVariable String app, @PathVariable int build,
                                        @RequestBody(required = false) VersionRequest body) {
        return releases.publish(principal(authentication), appParam(app), build, body == null ? null : body.version());
    }

    @PostMapping("/releases/{app}/{build}/pause")
    AdminReleases.ReleaseResult pause(Authentication authentication, @PathVariable String app, @PathVariable int build,
                                      @RequestBody(required = false) VersionRequest body) {
        return releases.pause(principal(authentication), appParam(app), build, body == null ? null : body.version());
    }

    @PostMapping("/releases/{app}/{build}/resume")
    AdminReleases.ReleaseResult resume(Authentication authentication, @PathVariable String app, @PathVariable int build,
                                       @RequestParam(defaultValue = "false") boolean dryRun, @RequestBody(required = false) VersionRequest body) {
        return releases.resume(principal(authentication), appParam(app), build, body == null ? null : body.version(), dryRun);
    }

    @PostMapping("/releases/{app}/{build}/revoke")
    AdminReleases.ReleaseResult revoke(Authentication authentication, @PathVariable String app, @PathVariable int build,
                                       @RequestParam(defaultValue = "false") boolean dryRun, @Valid @RequestBody RevokeRequest body) {
        return releases.revoke(principal(authentication), appParam(app), build, body.version(), body.reason(), dryRun);
    }

    @PutMapping("/releases/{app}/{build}/requirement")
    AdminReleases.ReleaseResult requirement(Authentication authentication, @PathVariable String app, @PathVariable int build,
                                            @RequestParam(defaultValue = "false") boolean dryRun, @Valid @RequestBody RequirementRequest body) {
        return releases.setRequirement(principal(authentication), appParam(app), build,
                new AdminReleases.RequirementChange(body.requirement(), body.mandatoryFrom(), body.rolloutPercent(), body.version()), dryRun);
    }

    @GetMapping("/policy/{app}")
    AdminReleases.PolicyView policy(@PathVariable String app) {
        return releases.policy(appParam(app));
    }

    @PutMapping("/policy/{app}")
    AdminReleases.PolicyResult setPolicy(Authentication authentication, @PathVariable String app,
                                         @RequestParam(defaultValue = "false") boolean dryRun, @Valid @RequestBody PolicyRequest body) {
        return releases.setPolicy(principal(authentication), appParam(app),
                new AdminReleases.PolicyChange(body.minBuild(), body.maintenanceMessage(), body.maintenanceUntil(), body.version()), dryRun);
    }

    /** An app that does not exist is a missing resource, in a path or a query. */
    private static AppId appParam(String app) {
        return AppId.parse(app).orElseThrow(ApiException::notFound);
    }

    private static AdminSessions.Principal principal(Authentication authentication) {
        return ((AdminTokenFilter.AdminAuthentication) authentication).getPrincipal();
    }
}
