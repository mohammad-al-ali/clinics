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

/** The clinic's doctor manages the staff: list, add a secretary, change one, set a temporary password. */
@RestController
@RequestMapping("/api/staff")
public class StaffController {
    private static final Set<String> PATCH_FIELDS = Set.of("jobTitle", "permissions", "status");

    private final StaffService staff;
    private final ClinicContext clinics;

    public StaffController(StaffService staff, ClinicContext clinics) {
        this.staff = staff;
        this.clinics = clinics;
    }

    /** The password is kept out of {@link #toString()} so a log line never carries it. */
    public record NewStaff(@NotBlank @Size(max = 254) String email, @NotBlank @Size(min = 12, max = 72) String password,
                           @Size(max = StaffService.JOB_TITLE_MAX) String jobTitle,
                           List<@NotNull String> permissions) {
        @Override
        public String toString() {
            return "NewStaff[]";
        }
    }

    public record NewPassword(@NotBlank @Size(min = 12, max = 72) String password) {
        @Override
        public String toString() {
            return "NewPassword[]";
        }
    }

    public record StaffMember(String id, String email, Role role,
                              @JsonInclude(JsonInclude.Include.NON_NULL) String jobTitle, String status,
                              List<Permission> permissions,
                              @JsonProperty("isClinicDoctor") boolean clinicDoctor) {}

    @GetMapping
    public List<StaffMember> list(Authentication authentication) {
        return staff.list(clinics.current(authentication)).stream().map(StaffController::view).toList();
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public StaffMember add(Authentication authentication, @Valid @RequestBody NewStaff request) {
        Set<Permission> permissions = request.permissions() == null ? null : parse(request.permissions());
        return view(staff.addMember(clinics.current(authentication), new StaffService.NewMember(request.email(),
                request.password(), Role.SECRETARY, request.jobTitle(), false, permissions)));
    }

    /**
     * A body of any of jobTitle, permissions, and status; a field that is absent stays as it is, and
     * a null or blank jobTitle clears the title. Read from the tree because "absent" and "null"
     * mean different things here.
     */
    @PatchMapping("/{id}")
    public StaffMember change(Authentication authentication, @PathVariable String id, @RequestBody JsonNode body) {
        if (!body.isObject() || body.isEmpty()) throw ApiException.invalid("Send at least one field to change.");
        body.properties().forEach(field -> {
            if (!PATCH_FIELDS.contains(field.getKey())) throw ApiException.invalid("Check the request fields and formats.");
        });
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
                new StaffService.Update(changesTitle, title, permissions, active)));
    }

    @PostMapping("/{id}/password")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void setPassword(Authentication authentication, @PathVariable String id, @Valid @RequestBody NewPassword request) {
        staff.setPassword(clinics.current(authentication), id, request.password());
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
        return new StaffMember(member.id(), member.email(), member.role(), member.jobTitle(),
                member.active() ? "ACTIVE" : "DISABLED", List.copyOf(member.permissions()), member.clinicDoctor());
    }
}
