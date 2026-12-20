package com.clinics.plan;

/**
 * Where a treatment plan item stands (D90, C3). The statuses move freely, as the doctor judges; nothing is deleted, a
 * mistaken or refused item is {@link #DECLINED}. Mirrors the enum in openapi.yaml.
 */
public enum PlanStatus {
    PROPOSED, ACCEPTED, IN_PROGRESS, DONE, DECLINED;

    /** True for the items that still wait for work: their estimates make up the remaining total. */
    public boolean pending() {
        return this != DONE && this != DECLINED;
    }
}
