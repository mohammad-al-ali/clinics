package com.clinics.identity;

import java.io.IOException;
import java.util.List;
import com.fasterxml.jackson.annotation.JsonInclude;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.http.CacheControl;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.Authentication;
import org.springframework.security.web.csrf.CsrfToken;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import java.util.OptionalLong;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.PlatformSettings;
import com.clinics.licensing.Subscriptions;
import com.clinics.shared.ApiException;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private final RegistrationService registrations;
    private final ClinicContext clinics;
    private final PasswordService passwords;
    private final AccountProfileService profiles;
    private final LicenseService licenses;
    private final Subscriptions subscriptions;
    private final PlatformSettings settings;
    private final LoginThrottle throttle;

    public AuthController(RegistrationService registrations, ClinicContext clinics, PasswordService passwords,
                          AccountProfileService profiles, LicenseService licenses, Subscriptions subscriptions,
                          PlatformSettings settings, LoginThrottle throttle) {
        this.licenses = licenses;
        this.subscriptions = subscriptions;
        this.settings = settings;
        this.throttle = throttle;
        this.registrations = registrations;
        this.clinics = clinics;
        this.passwords = passwords;
        this.profiles = profiles;
    }

    public record CsrfResponse(String token, String headerName) {}

    /**
     * The new password is an eight-digit PIN for every clinic account (D60, D61); {@link PinPolicy} checks it,
     * not the request validation. Both are kept out of {@link #toString()} so a log line never carries them.
     */
    public record PasswordChange(@NotBlank @Size(max = 72) String currentPassword,
                                 @NotBlank @Size(max = 72) String newPassword) {
        @Override
        public String toString() {
            return "PasswordChange[]";
        }
    }

    /**
     * The caller's clinic, then who the caller is in it. The permission keys let the client hide
     * what the caller cannot do; the server decides on every request whatever the client shows.
     */
    public record Me(String id, String doctorId, String name, String timezone, String accountId, String accountName,
                     @JsonInclude(JsonInclude.Include.NON_NULL) String accountPhone, boolean hasPhoto, Role role,
                     @JsonInclude(JsonInclude.Include.NON_NULL) String jobTitle, List<Permission> permissions,
                     LicenseService.Effective license, String supportWhatsapp) {}

    /** The code the owner gave the doctor. Kept out of {@link #toString()} so a log line never carries it. */
    public record ActivationRequest(@NotBlank @Size(max = 40) String code) {
        @Override
        public String toString() {
            return "ActivationRequest[]";
        }
    }

    @GetMapping("/csrf")
    public CsrfResponse csrf(CsrfToken token) {
        return new CsrfResponse(token.getToken(), token.getHeaderName());
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public RegistrationService.RegisteredDoctor register(@Valid @RequestBody RegistrationService.Registration request,
                                                         HttpServletRequest http) {
        return registrations.register(request, http.getRemoteAddr());
    }

    /**
     * The clinic's doctor enters the activation code the owner gave him (D81). It sits under /api/auth so that it
     * answers whatever the licence says. A wrong, used, expired, or foreign code answers alike, and wrong codes are
     * counted like failed sign-ins, per clinic and per address.
     */
    @PostMapping("/license/activate")
    public LicenseService.Effective activate(Authentication authentication, HttpServletRequest http,
                                             @Valid @RequestBody ActivationRequest request) {
        Actor actor = clinics.current(authentication);
        if (!actor.clinicDoctor()) throw ApiException.denied();
        String key = "activation:" + actor.clinicId();
        OptionalLong locked = throttle.lockedFor(key, http.getRemoteAddr());
        if (locked.isPresent()) throw ApiException.tooManyAttempts(locked.getAsLong());
        if (subscriptions.redeem(actor.clinicId(), request.code()).isEmpty()) {
            throttle.recordFailure(key, http.getRemoteAddr());
            throw new ApiException(HttpStatus.BAD_REQUEST, "INVALID_ACTIVATION_CODE", "The activation code is not valid.");
        }
        throttle.clear(key);
        return licenses.effective(actor.clinicId());
    }

    /** Needs a signed-in session and no permission: everyone may change their own password. */
    @PostMapping("/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void changePassword(Authentication authentication, HttpServletRequest http,
                               @Valid @RequestBody PasswordChange request) {
        passwords.change(clinics.current(authentication), http.getRemoteAddr(), http.getSession(false),
                request.currentPassword(), request.newPassword());
    }

    @GetMapping("/me")
    public Me me(Authentication authentication) {
        Actor actor = clinics.current(authentication);
        ClinicContext.Clinic clinic = actor.clinic();
        AccountProfileService.Profile profile = profiles.profile(actor);
        return new Me(clinic.id(), clinic.doctorId(), clinic.name(), clinic.timezone(), actor.accountId(), profile.name(),
                profile.phone(), profile.hasPhoto(), actor.role(), actor.jobTitle(), List.copyOf(actor.permissions()),
                licenses.effective(clinic.id()), settings.get().supportWhatsapp());
    }

    /** The caller's own photo. Served as plain bytes that no browser or proxy keeps. */
    @GetMapping("/photo")
    public ResponseEntity<byte[]> photo(Authentication authentication) {
        byte[] content = profiles.photo(clinics.current(authentication));
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.APPLICATION_OCTET_STREAM).contentLength(content.length).body(content);
    }

    @PostMapping(path = "/photo", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void setPhoto(Authentication authentication, @RequestPart("file") MultipartFile file) throws IOException {
        Actor actor = clinics.current(authentication);
        try (var stream = file.getInputStream()) {
            profiles.setPhoto(actor, stream);
        }
    }

    @DeleteMapping("/photo")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void removePhoto(Authentication authentication) {
        profiles.removePhoto(clinics.current(authentication));
    }
}
