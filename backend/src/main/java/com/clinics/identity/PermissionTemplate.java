package com.clinics.identity;

import static com.clinics.identity.Permission.*;

import java.util.Arrays;
import java.util.Collections;
import java.util.EnumSet;
import java.util.Optional;
import java.util.Set;

/**
 * The ready sets of permissions the doctor picks from when adding staff (D60), served to every client
 * by {@code GET /api/staff/templates} so all of them show the same ones. This enum and {@link Permission}
 * are the only place the catalogue and the templates are defined: {@link Role#SECRETARY}'s starting
 * set is {@link #SECRETARY}'s set, the same object. A template is a starting point: the doctor edits
 * the keys per person afterwards, and the template that was used is not stored. STAFF_MANAGE is in no
 * template and is never granted. Labels and descriptions are Arabic, as the screens are.
 */
public enum PermissionTemplate {
    /** The preset of D33: no money, and the medical record, visits, and files are read-only. */
    SECRETARY("سكرتيرة",
            "تستقبل المرضى وتحجز المواعيد وتقرأ السجل الطبي والمراجعات والملفات، ولا تعدّلها ولا ترى الأمور المالية.",
            EnumSet.of(PATIENTS_READ, PATIENTS_WRITE, APPOINTMENTS_READ, APPOINTMENTS_WRITE, MEDICAL_READ,
                    VISITS_READ, FILES_READ, STATISTICS_READ, ASSISTANT_USE)),
    NURSE("ممرضة",
            "تقرأ بيانات المرضى والمواعيد والوصفات وتسجّل السجل الطبي والمراجعات والملفات، ولا تحجز المواعيد ولا ترى الأمور المالية.",
            EnumSet.of(PATIENTS_READ, APPOINTMENTS_READ, MEDICAL_READ, MEDICAL_WRITE, VISITS_READ, VISITS_WRITE,
                    PRESCRIPTIONS_READ, FILES_READ, FILES_WRITE, ASSISTANT_USE)),
    ACCOUNTANT("محاسب",
            "يسجّل الدفعات والرسوم ويرى الحسابات والإحصاءات، ولا يرى السجل الطبي ولا يعدّل المرضى والمواعيد.",
            EnumSet.of(PATIENTS_READ, APPOINTMENTS_READ, FINANCE_READ, FINANCE_WRITE, STATISTICS_READ));

    private final String label;
    private final String description;
    private final Set<Permission> permissions;

    PermissionTemplate(String label, String description, EnumSet<Permission> permissions) {
        if (permissions.contains(STAFF_MANAGE)) throw new IllegalStateException("STAFF_MANAGE is never in a template.");
        this.label = label;
        this.description = description;
        this.permissions = Collections.unmodifiableSet(permissions);
    }

    /** The id clients send, which is the constant's name. */
    public String id() {
        return name();
    }

    public String label() {
        return label;
    }

    public String description() {
        return description;
    }

    /** The keys a member starts with, in catalogue order. Unmodifiable. */
    public Set<Permission> permissions() {
        return permissions;
    }

    /** The template with this id, or empty for any other text. */
    public static Optional<PermissionTemplate> find(String id) {
        return Arrays.stream(values()).filter(template -> template.name().equals(id)).findFirst();
    }
}
