package com.clinics.admin;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

/**
 * Creates the first administrator at start-up, only when there is none and both CLINICS_ADMIN_USERNAME and
 * CLINICS_ADMIN_PASSWORD are set. It never changes an existing administrator, so the variables can be removed
 * once it has run, and leaving them in place does nothing. The password must satisfy the long-password rule;
 * a weak one stops the start with the reason, never the value.
 */
@Component
class AdminBootstrap implements ApplicationRunner {
    private static final Logger LOG = LoggerFactory.getLogger(AdminBootstrap.class);

    private final AdminProperties properties;
    private final AdminAccounts accounts;
    private final AdminAuditLog audit;

    AdminBootstrap(AdminProperties properties, AdminAccounts accounts, AdminAuditLog audit) {
        this.properties = properties;
        this.accounts = accounts;
        this.audit = audit;
    }

    @Override
    public void run(ApplicationArguments arguments) {
        if (properties.bootstrapUsername().isBlank() || properties.bootstrapPassword().isBlank() || accounts.count() > 0) return;
        var admin = accounts.create(properties.bootstrapUsername(), properties.bootstrapPassword());
        audit.record(admin.id(), AdminAuditLog.Action.ADMIN_CREATED, "admin", admin.id(), "bootstrap");
        LOG.info("Created the first administrator. Sign in, set up the authenticator, then remove CLINICS_ADMIN_PASSWORD.");
    }
}
