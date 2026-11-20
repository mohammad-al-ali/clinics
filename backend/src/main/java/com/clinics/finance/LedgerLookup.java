package com.clinics.finance;

import java.util.List;
import java.util.UUID;

/** Read-only view of a patient's account for the assistant. */
public interface LedgerLookup {
    /** One balance per currency, owed minus paid. */
    List<LedgerService.Balance> balance(String clinic, UUID patient);
}
