package com.clinics.identity;

import java.util.Collections;
import java.util.EnumSet;
import java.util.Set;
import com.clinics.shared.ApiException;

/**
 * The caller of one request: an account acting in a clinic through its active membership. Every
 * application service takes the actor and checks a permission before anything else.
 *
 * @param clinic the clinic the membership belongs to; records are always filtered by its id
 * @param accountId the acting account, recorded as the actor of audit events and ledger entries
 * @param jobTitle free text such as «ممرضة», or null
 * @param permissions the keys stored for the membership; the clinic's doctor holds all of them
 */
public record Actor(ClinicContext.Clinic clinic, String accountId, Role role, String jobTitle,
                    Set<Permission> permissions) {
    public Actor {
        var held = EnumSet.noneOf(Permission.class);
        // The clinic's doctor holds every key implicitly and cannot lose one, whatever is stored.
        if (accountId.equals(clinic.doctorId())) {
            held.addAll(EnumSet.allOf(Permission.class));
        } else {
            held.addAll(permissions);
        }
        permissions = Collections.unmodifiableSet(held);
    }

    public String clinicId() {
        return clinic.id();
    }

    /** The doctor the clinic belongs to, as opposed to a member that doctor added. */
    public boolean clinicDoctor() {
        return accountId.equals(clinic.doctorId());
    }

    public boolean can(Permission permission) {
        return permissions.contains(permission);
    }

    /** Answers 403 ACCESS_DENIED unless the caller holds every one of the permissions. */
    public void require(Permission... required) {
        for (Permission permission : required) {
            if (!can(permission)) throw ApiException.denied();
        }
    }
}
