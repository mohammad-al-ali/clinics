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
import com.clinics.licensing.LicenseService;

@RestController
@RequestMapping("/api/auth")
public class AuthController {
    private final RegistrationService registrations;
    private final ClinicContext clinics;
    private final PasswordService passwords;
    private final AccountProfileService profiles;
    private final LicenseService licenses;

    public AuthController(RegistrationService registrations, ClinicContext clinics, PasswordService passwords,
                          AccountProfileService profiles, LicenseService licenses) {
        this.licenses = licenses;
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
                     LicenseService.Effective license) {}

    @GetMapping("/csrf")
    public CsrfResponse csrf(CsrfToken token) {
        return new CsrfResponse(token.getToken(), token.getHeaderName());
    }

    @PostMapping("/register")
    @ResponseStatus(HttpStatus.CREATED)
    public RegistrationService.RegisteredDoctor register(@Valid @RequestBody RegistrationService.Registration request) {
        return registrations.register(request);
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
                licenses.effective(clinic.id()));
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
