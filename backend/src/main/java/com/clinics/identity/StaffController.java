package com.clinics.identity;

import java.util.ArrayList;
import java.util.EnumSet;
import java.util.List;
import java.util.Set;
import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonProperty;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.shared.ApiException;
import tools.jackson.databind.JsonNode;

/** The clinic's doctor manages the staff: templates, list, add a secretary, change one, set a new PIN. */
@RestController
@RequestMapping("/api/staff")
public class StaffController {
    private static final Set<String> PATCH_FIELDS = Set.of("name", "jobTitle", "permissions", "status");

    private final StaffService staff;
    private final ClinicContext clinics;

    public StaffController(StaffService staff, ClinicContext clinics) {
        this.staff = staff;
        this.clinics = clinics;
    }

    /**
     * A secretary to add (D60). The PIN is checked by the policy of her role, not by the request
     * validation, so a short one answers 400 WEAK_PASSWORD PIN_FORMAT. It is kept out of
     * {@link #toString()} so a log line never carries it.
     */
    public record NewStaff(@NotBlank @Size(max = 80) String name, @NotBlank @Size(max = 40) String phone,
                           @NotBlank @Size(max = 72) String pin, @Size(max = 40) String template,
                           List<@NotNull String> permissions,
                           @Size(max = StaffService.JOB_TITLE_MAX) String jobTitle) {
        @Override
        public String toString() {
            return "NewStaff[]";
        }
    }

    /** The new PIN of a secretary, kept out of {@link #toString()}. */
    public record NewPin(@NotBlank @Size(max = 72) String pin) {
        @Override
        public String toString() {
            return "NewPin[]";
        }
    }

    public record Template(String id, String label, String description, List<Permission> permissions) {}

    /** {@code phone} and {@code email} are null when the person has none: staff have a phone, the doctor an email. */
    public record StaffMember(String id, String name, String phone, String email, Role role,
                              @JsonInclude(JsonInclude.Include.NON_NULL) String jobTitle, String status,
                              List<Permission> permissions,
                              @JsonProperty("isClinicDoctor") boolean clinicDoctor) {}

    @GetMapping("/templates")
    public List<Template> templates(Authentication authentication) {
        return staff.templates(clinics.current(authentication)).stream().map(template -> new Template(template.id(),
                template.label(), template.description(), List.copyOf(template.permissions()))).toList();
    }

    @GetMapping
    public List<StaffMember> list(Authentication authentication) {
        return staff.list(clinics.current(authentication)).stream().map(StaffController::view).toList();
    }

    /**
     * The keys are {@code permissions} when sent, else the {@code template}'s, else the SECRETARY
     * template's. An unknown template answers 400 UNKNOWN_TEMPLATE.
     */
    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public StaffMember add(Authentication authentication, @Valid @RequestBody NewStaff request) {
        Set<Permission> permissions = request.permissions() == null ? null : parse(request.permissions());
        PermissionTemplate template = request.template() == null ? null : PermissionTemplate.find(request.template())
                .orElseThrow(() -> new ApiException(HttpStatus.BAD_REQUEST, "UNKNOWN_TEMPLATE", "Unknown permission template."));
        return view(staff.addMember(clinics.current(authentication), new StaffService.NewMember(request.name(),
                request.phone(), request.pin(), Role.SECRETARY, request.jobTitle(), false, permissions, template)));
    }

    /**
     * A body of any of name, jobTitle, permissions, and status; a field that is absent stays as it is,
     * and a null or blank jobTitle clears the title. Read from the tree because "absent" and "null"
     * mean different things here. The name cannot be cleared.
     */
    @PatchMapping("/{id}")
    public StaffMember change(Authentication authentication, @PathVariable String id, @RequestBody JsonNode body) {
        if (!body.isObject() || body.isEmpty()) throw ApiException.invalid("Send at least one field to change.");
        body.properties().forEach(field -> {
            if (!PATCH_FIELDS.contains(field.getKey())) throw ApiException.invalid("Check the request fields and formats.");
        });
        String name = null;
        if (body.has("name")) {
            if (!body.get("name").isString()) throw ApiException.invalid("The name must be text.");
            name = body.get("name").asString();
        }
        boolean changesTitle = body.has("jobTitle");
        String title = null;
        if (changesTitle && !body.get("jobTitle").isNull()) {
            if (!body.get("jobTitle").isString()) throw ApiException.invalid("The job title must be text.");
            title = body.get("jobTitle").asString();
        }
        Set<Permission> permissions = null;
        if (body.has("permissions")) {
            JsonNode keys = body.get("permissions");
            if (!keys.isArray()) throw ApiException.invalid("The permissions must be a list.");
            var names = new ArrayList<String>();
            for (JsonNode key : keys) {
                if (!key.isString()) throw ApiException.invalid("The permissions must be a list of keys.");
                names.add(key.asString());
            }
            permissions = parse(names);
        }
        Boolean active = null;
        if (body.has("status")) {
            String status = body.get("status").isString() ? body.get("status").asString() : "";
            if (!status.equals("ACTIVE") && !status.equals("DISABLED")) {
                throw ApiException.invalid("The status is ACTIVE or DISABLED.");
            }
            active = status.equals("ACTIVE");
        }
        return view(staff.update(clinics.current(authentication), id,
                new StaffService.Update(changesTitle, title, permissions, active, name)));
    }

    /** Sets a new PIN (the member is always a secretary; the clinic's doctor answers 409). */
    @PostMapping("/{id}/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void setPassword(Authentication authentication, @PathVariable String id, @Valid @RequestBody NewPin request) {
        staff.setPassword(clinics.current(authentication), id, request.pin());
    }

    /** Unknown keys answer 400 UNKNOWN_PERMISSION; the rejected text is not echoed back. */
    private static Set<Permission> parse(List<String> keys) {
        var permissions = EnumSet.noneOf(Permission.class);
        for (String key : keys) {
            permissions.add(Permission.stored(key).orElseThrow(() ->
                    new ApiException(HttpStatus.BAD_REQUEST, "UNKNOWN_PERMISSION", "Unknown permission key.")));
        }
        return permissions;
    }

    private static StaffMember view(StaffService.Member member) {
        return new StaffMember(member.id(), member.name(), member.phone(), member.email(), member.role(), member.jobTitle(),
                member.active() ? "ACTIVE" : "DISABLED", List.copyOf(member.permissions()), member.clinicDoctor());
    }
}
