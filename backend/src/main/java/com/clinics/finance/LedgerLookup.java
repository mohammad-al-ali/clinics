package com.clinics.finance;

import java.util.List;
import java.util.UUID;
import com.clinics.identity.Actor;

/** Read-only view of a patient's account for the assistant. Needs FINANCE_READ, in the caller's clinic. */
public interface LedgerLookup {
    /** One balance per currency, owed minus paid. */
    List<LedgerService.Balance> balance(Actor actor, UUID patient);
}
