package com.clinics.assistant;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.fasterxml.jackson.databind.JsonNode;

/**
 * Runs an action's resolution in a read-only transaction, so MySQL rejects any write. The
 * model call happens before this, outside any transaction and without holding a connection.
 */
@Service
public class DraftResolver {
    @Transactional(readOnly = true)
    public Outcome resolve(AssistantAction action, Resolution resolution, JsonNode arguments) {
        return action.resolve(resolution, arguments);
    }
}
