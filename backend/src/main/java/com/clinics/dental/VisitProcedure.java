package com.clinics.dental;

/**
 * Common procedures the visit form offers as one-tap choices (D29). The visit itself stores the
 * Arabic description, so this list can change without a migration; the assistant uses these codes
 * to fill the form. Mirrors the enum in openapi.yaml.
 */
public enum VisitProcedure {
    CHECKUP, CLEANING, FILLING, ROOT_CANAL, EXTRACTION, CROWN, BRIDGE, DENTURE, ORTHODONTICS, XRAY, CONSULTATION
}
