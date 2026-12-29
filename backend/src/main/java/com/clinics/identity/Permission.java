package com.clinics.identity;

import java.util.Optional;

/**
 * The fixed catalogue of what a clinic member may do (docs/STAFF_ACCESS.md). A membership stores
 * the keys it holds; the clinic's doctor holds all of them. Mirrors the enum in openapi.yaml.
 * Removing or renaming a key needs a migration of membership_permissions; adding one does not.
 */
public enum Permission {
    /** Search patients and open basic details. */
    PATIENTS_READ,
    /** Create and edit patient details. */
    PATIENTS_WRITE,
    /** See the day list and a patient's appointments. */
    APPOINTMENTS_READ,
    /** Book, reschedule, and change status. */
    APPOINTMENTS_WRITE,
    /** Read the medical history and alerts. */
    MEDICAL_READ,
    /** Save the medical history. */
    MEDICAL_WRITE,
    /** Read visits and their procedures. */
    VISITS_READ,
    /** Record a visit. */
    VISITS_WRITE,
    /** Read a patient's prescriptions. */
    PRESCRIPTIONS_READ,
    /** Issue and cancel prescriptions, and read the clinic's medicine suggestions. */
    PRESCRIPTIONS_WRITE,
    /** List and open attachments. */
    FILES_READ,
    /** Upload attachments. */
    FILES_WRITE,
    /** See fees, balances, the ledger, and money in statistics. */
    FINANCE_READ,
    /** Record payments, charges, and reversals. */
    FINANCE_WRITE,
    /** Hand money back to a patient (D95), and undo a refund. In no template: the doctor grants it. */
    FINANCE_REFUND,
    /** See what the clinic spends (D107). Income and net beside it need FINANCE_READ too. In no template. */
    EXPENSES_READ,
    /** Record, correct, and cancel expenses, and manage their categories. In no template. */
    EXPENSES_WRITE,
    /** See counts of appointments, visits, and patients. */
    STATISTICS_READ,
    /** Use the assistant; its answers still obey the other keys. */
    ASSISTANT_USE,
    /** Add staff and edit their permissions. */
    STAFF_MANAGE;

    /** The stored key, or empty for one the catalogue no longer has: such a key grants nothing. */
    static Optional<Permission> stored(String key) {
        try {
            return Optional.of(valueOf(key));
        } catch (IllegalArgumentException unknown) {
            return Optional.empty();
        }
    }
}
