package com.clinics.licensing;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import com.clinics.shared.ApiException;

/**
 * What the owner sets centrally (D81): how long a newly registered clinic's trial lasts, the support number a
 * clinic is told to contact, and how long a clinic whose licence expired stays read-only before it is blocked.
 * One row, read on use, so a change applies to the next request or registration at once.
 */
@Service
public class PlatformSettings {
    /**
     * {@code trialDays} 0 means no trial: a new clinic needs activating before it can write.
     * {@code expiredReadOnlyDays} is how many days after its licence ended a clinic still reads (but cannot write);
     * then it is blocked. 0 blocks at once. It does not apply to a licence that carries its own enforcement choice.
     */
    public record Settings(int trialDays, String supportWhatsapp, int expiredReadOnlyDays) {}

    public static final int DEFAULT_EXPIRED_READ_ONLY_DAYS = 30;

    private final JdbcClient jdbc;

    public PlatformSettings(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    public Settings get() {
        return jdbc.sql("SELECT trial_days, support_whatsapp, expired_read_only_days FROM platform_settings WHERE id = 1")
                .query((rs, row) -> new Settings(rs.getInt(1), rs.getString(2), rs.getInt(3))).single();
    }

    /** Only what the owner sends changes: a null {@code expiredReadOnlyDays} keeps the value as it is. */
    public Settings update(Integer trialDays, String supportWhatsapp, Integer expiredReadOnlyDays) {
        if (trialDays == null || trialDays < 0 || trialDays > 365) throw ApiException.invalid("A trial is 0 to 365 days.");
        if (expiredReadOnlyDays != null && (expiredReadOnlyDays < 0 || expiredReadOnlyDays > 365)) {
            throw ApiException.invalid("An expired clinic stays read-only for 0 to 365 days.");
        }
        String number = supportWhatsapp == null ? "" : supportWhatsapp.replaceAll("[\\s-]", "");
        if (!number.matches("\\+[1-9][0-9]{7,14}")) {
            throw ApiException.invalid("The support number is international, for example +963935200536.");
        }
        int days = expiredReadOnlyDays != null ? expiredReadOnlyDays : get().expiredReadOnlyDays();
        jdbc.sql("UPDATE platform_settings SET trial_days = :days, support_whatsapp = :number, expired_read_only_days = :grace, "
                        + "updated_at = :now WHERE id = 1")
                .param("days", trialDays).param("number", number).param("grace", days)
                .param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return get();
    }
}
