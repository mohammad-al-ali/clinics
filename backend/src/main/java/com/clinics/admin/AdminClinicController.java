package com.clinics.admin;

import java.time.Instant;
import java.util.List;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Email;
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
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.licensing.Enforcement;
import com.clinics.licensing.LicenseService;
import com.clinics.licensing.LicenseStatus;

/**
 * Clinics and their licences for the administrator (P3b). Every route here needs a FULL administrator token, which the
 * security chain of /admin checks; a clinic's session never reaches it.
 */
@RestController
@RequestMapping("/admin/api/clinics")
class AdminClinicController {
    /** {@code trialEndsAt} is for TRIAL; {@code validUntil} for the other statuses, and may be left out for no end date. */
    record LicenseRequest(@NotNull LicenseStatus status, @Size(max = 40) String plan, Instant trialEndsAt, Instant validUntil,
                          Enforcement enforcement, @Size(max = 200) String reason) {
        LicenseService.Change change() {
            return new LicenseService.Change(status, plan, trialEndsAt, validUntil, enforcement, reason);
        }
    }

    /** {@code pin} is the doctor's first eight-digit PIN; at least one of {@code email} and {@code phone} is required. */
    record NewClinicRequest(@NotBlank @Size(max = 160) String clinicName, @NotBlank @Size(max = 80) String timezone,
                            @NotBlank @Size(max = 80) String doctorName, @Email @Size(max = 254) String email,
                            @Size(max = 40) String phone, @NotBlank @Size(max = 72) String pin,
                            @NotNull @Valid LicenseRequest license) {
        @Override
        public String toString() {
            return "NewClinicRequest[]";
        }
    }

    record ExtensionRequest(@NotNull Integer days, @Size(max = 150) String reason) {}

    record PinRequest(@NotBlank @Size(max = 72) String pin) {
        @Override
        public String toString() {
            return "PinRequest[]";
        }
    }

    private final AdminClinics clinics;

    AdminClinicController(AdminClinics clinics) {
        this.clinics = clinics;
    }

    @GetMapping
    List<AdminClinics.Clinic> list() {
        return clinics.list();
    }

    @GetMapping("/{id}")
    AdminClinics.Details get(@PathVariable String id) {
        return clinics.get(id);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    AdminClinics.Details create(Authentication authentication, @Valid @RequestBody NewClinicRequest request) {
        return clinics.create(principal(authentication), new AdminClinics.NewClinic(request.clinicName(), request.timezone(),
                request.doctorName(), request.email(), request.phone(), request.pin(), request.license().change()));
    }

    @PutMapping("/{id}/license")
    AdminClinics.Details changeLicense(Authentication authentication, @PathVariable String id,
                                       @Valid @RequestBody LicenseRequest request) {
        return clinics.changeLicense(principal(authentication), id, request.change());
    }

    @PostMapping("/{id}/extension")
    AdminClinics.Details extend(Authentication authentication, @PathVariable String id, @Valid @RequestBody ExtensionRequest request) {
        return clinics.extend(principal(authentication), id, request.days(), request.reason());
    }

    @PutMapping("/{id}/doctor-pin")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void resetDoctorPin(Authentication authentication, @PathVariable String id, @Valid @RequestBody PinRequest request) {
        clinics.resetDoctorPin(principal(authentication), id, request.pin());
    }

    private static AdminSessions.Principal principal(Authentication authentication) {
        return ((AdminTokenFilter.AdminAuthentication) authentication).getPrincipal();
    }
}
