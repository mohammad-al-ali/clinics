package com.clinics.identity;

import java.util.Collections;
import java.util.EnumSet;
import java.util.Set;

/**
 * What a member is in a clinic (docs/STAFF_ACCESS.md). A role only chooses the permissions a new
 * member starts with; the doctor then edits them per person. Mirrors the enum in openapi.yaml.
 * The nurse and accountant of D60 are {@link PermissionTemplate}s on the SECRETARY role, not roles.
 */
public enum Role {
    /**
     * The clinic's own doctor (clinics.doctor_id) holds every permission implicitly and stores
     * none. Further doctors of a clinic, with stored permissions, come with a later increment, so
     * there is no starting set for them yet.
     */
    DOCTOR(Collections.unmodifiableSet(EnumSet.noneOf(Permission.class))),
    /** No money, and the medical record, visits, and files are read-only (D33), until the doctor grants more. */
    SECRETARY(PermissionTemplate.SECRETARY.permissions());

    private final Set<Permission> preset;

    Role(Set<Permission> preset) {
        this.preset = preset;
    }

    /** The permissions stored for a new member with this role. */
    public Set<Permission> preset() {
        return preset;
    }
}
