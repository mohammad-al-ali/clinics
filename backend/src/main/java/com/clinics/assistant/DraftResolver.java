package com.clinics.assistant;

import java.util.function.Supplier;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Runs actions and questions in a read-only transaction, so MySQL rejects any write. The model
 * call happens before this, outside any transaction and without holding a connection.
 */
@Service
public class DraftResolver {
    @Transactional(readOnly = true)
    public <T> T read(Supplier<T> work) {
        return work.get();
    }
}
