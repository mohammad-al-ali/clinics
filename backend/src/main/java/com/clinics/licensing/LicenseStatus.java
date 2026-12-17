package com.clinics.licensing;

/**
 * What the owner chose for a clinic (docs/PLATFORM_READINESS.md). TRIAL and ACTIVE end by their date;
 * EXPIRED, SUSPENDED and REVOKED are the states in which the clinic may not work normally.
 */
public enum LicenseStatus {
    TRIAL, ACTIVE, SUSPENDED, EXPIRED, REVOKED
}
