package com.clinics.licensing;

import java.time.LocalDateTime;
import java.time.ZoneOffset;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import com.clinics.shared.ApiException;

/**
 * What the owner sets centrally (D81): how long a newly registered clinic's trial lasts, and the support number a
 * clinic is told to contact. One row, read on use, so a change applies to the next registration at once.
 */
@Service
public class PlatformSettings {
    /** {@code trialDays} 0 means no trial: a new clinic needs activating before it can write. */
    public record Settings(int trialDays, String supportWhatsapp) {}

    private final JdbcClient jdbc;

    public PlatformSettings(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    public Settings get() {
        return jdbc.sql("SELECT trial_days, support_whatsapp FROM platform_settings WHERE id = 1")
                .query((rs, row) -> new Settings(rs.getInt(1), rs.getString(2))).single();
    }

    public Settings update(Settings wanted) {
        if (wanted.trialDays() < 0 || wanted.trialDays() > 365) throw ApiException.invalid("A trial is 0 to 365 days.");
        String number = wanted.supportWhatsapp() == null ? "" : wanted.supportWhatsapp().replaceAll("[\\s-]", "");
        if (!number.matches("\\+[1-9][0-9]{7,14}")) {
            throw ApiException.invalid("The support number is international, for example +963935200536.");
        }
        jdbc.sql("UPDATE platform_settings SET trial_days = :days, support_whatsapp = :number, updated_at = :now WHERE id = 1")
                .param("days", wanted.trialDays()).param("number", number).param("now", LocalDateTime.now(ZoneOffset.UTC)).update();
        return get();
    }
}
