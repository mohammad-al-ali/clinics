package com.clinics.admin;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.legal.LegalDocuments;

/**
 * The owner's side of the terms of use and the privacy policy (D103). A publication and its row in the chained audit
 * commit together. The audit names the kind and the version, never the text.
 */
@Service
public class AdminLegal {
    private final LegalDocuments documents;
    private final AdminAuditLog audit;

    public AdminLegal(LegalDocuments documents, AdminAuditLog audit) {
        this.documents = documents;
        this.audit = audit;
    }

    public LegalDocuments.Pair current() {
        return documents.current();
    }

    @Transactional
    public LegalDocuments.Doc publish(AdminSessions.Principal admin, LegalDocuments.Kind kind, String body) {
        LegalDocuments.Doc published = documents.publish(kind, body, admin.adminId());
        audit.record(admin.adminId(), AdminAuditLog.Action.LEGAL_PUBLISHED, "legal", kind.name(),
                kind.name() + " version " + published.version());
        return published;
    }
}
