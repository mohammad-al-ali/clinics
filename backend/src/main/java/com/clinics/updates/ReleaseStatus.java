package com.clinics.updates;

/**
 * STAGED: registered, offered to nobody. PUBLISHED: offered to its rollout share. PAUSED: no longer offered, stays installed
 * and keeps working. REVOKED: a bad build; whoever has it is told to move on if there is anywhere to go. There is no way
 * back to STAGED and none out of REVOKED.
 */
public enum ReleaseStatus {
    STAGED, PUBLISHED, PAUSED, REVOKED
}
