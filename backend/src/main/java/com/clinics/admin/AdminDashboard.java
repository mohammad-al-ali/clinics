package com.clinics.admin;

import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDateTime;
import java.time.YearMonth;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.EnumMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import com.fasterxml.jackson.annotation.JsonInclude;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import com.clinics.finance.Currency;
import com.clinics.licensing.LicenseStatus;
import com.clinics.licensing.Subscriptions;

/**
 * What the owner looks at first (D81): how many clinics are in each state, which ones end soon, and the revenue he
 * recorded. Revenue is the sum of {@code subscription_payment} amounts, per currency and never converted. Months are
 * the owner's calendar months (Asia/Damascus). Nothing of a clinic's patients or its own money is read.
 */
@Service
public class AdminDashboard {
    /** The calendar the owner's months follow. */
    static final ZoneId OWNER_ZONE = ZoneId.of("Asia/Damascus");
    static final int MONTHS = 12;

    /** {@code status} counts are of what applies now, so a trial past its date counts as expired. */
    public record ClinicCounts(int total, int trial, int active, int expired, int suspended, int revoked, int newLast30Days,
                               int activeAccounts) {}

    /** A usable clinic whose trial or paid period ends within the days asked for, soonest first. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Ending(String clinicId, String name, String doctorName, String doctorPhone, LicenseStatus status,
                         Instant endsAt, long daysLeft) {}

    public record Money(Currency currency, BigDecimal amount, long payments) {}

    /** {@code month} is yyyy-MM in the owner's calendar. A month with no payment has an empty list. */
    public record Month(String month, List<Money> totals) {}

    public record PlanRevenue(String planId, String planName, Currency currency, BigDecimal amount, long payments) {}

    public record Revenue(List<Money> thisMonth, List<Money> lastMonth, List<Money> allTime, List<Month> months,
                          List<PlanRevenue> byPlan) {}

    public record Dashboard(Instant generatedAt, ClinicCounts clinics, int endingWithinDays, List<Ending> endingSoon,
                            Revenue revenue) {}

    /** One recorded activation with the clinic it belongs to, for the list under the totals. */
    public record PaymentRow(Subscriptions.Payment payment, String clinicName) {}

    private final JdbcClient jdbc;
    private final AdminClinics clinics;

    public AdminDashboard(JdbcClient jdbc, AdminClinics clinics) {
        this.jdbc = jdbc;
        this.clinics = clinics;
    }

    @Transactional(readOnly = true)
    public Dashboard get(int endingWithinDays) {
        int days = Math.max(1, Math.min(endingWithinDays, 365));
        Instant now = Instant.now();
        List<AdminClinics.Clinic> all = clinics.list();
        var byStatus = new EnumMap<LicenseStatus, Integer>(LicenseStatus.class);
        int recent = 0;
        int accounts = 0;
        var ending = new ArrayList<Ending>();
        for (AdminClinics.Clinic clinic : all) {
            var effective = clinic.license().effective();
            byStatus.merge(effective.status(), 1, Integer::sum);
            if (clinic.createdAt() != null && clinic.createdAt().isAfter(now.minus(Duration.ofDays(30)))) recent++;
            if (effective.usable()) accounts += clinic.activeMembers();
            if (clinic.daysLeft() != null && clinic.daysLeft() <= days) {
                ending.add(new Ending(clinic.id(), clinic.name(), clinic.doctor().name(), clinic.doctor().phone(),
                        effective.status(), effective.endsAt(), clinic.daysLeft()));
            }
        }
        ending.sort(Comparator.comparing(Ending::endsAt));
        var counts = new ClinicCounts(all.size(), byStatus.getOrDefault(LicenseStatus.TRIAL, 0),
                byStatus.getOrDefault(LicenseStatus.ACTIVE, 0), byStatus.getOrDefault(LicenseStatus.EXPIRED, 0),
                byStatus.getOrDefault(LicenseStatus.SUSPENDED, 0), byStatus.getOrDefault(LicenseStatus.REVOKED, 0), recent, accounts);
        return new Dashboard(now, counts, days, ending, revenue(now));
    }

    private Revenue revenue(Instant now) {
        YearMonth current = YearMonth.from(now.atZone(OWNER_ZONE));
        var months = new LinkedHashMap<YearMonth, Map<Currency, Money>>();
        for (int back = MONTHS - 1; back >= 0; back--) months.put(current.minusMonths(back), new EnumMap<>(Currency.class));
        Instant from = current.minusMonths(MONTHS - 1).atDay(1).atStartOfDay(OWNER_ZONE).toInstant();
        jdbc.sql("SELECT amount, currency, created_at FROM subscription_payment WHERE created_at >= :from")
                .param("from", LocalDateTime.ofInstant(from, ZoneOffset.UTC))
                .query(rs -> {
                    YearMonth month = YearMonth.from(rs.getObject("created_at", LocalDateTime.class).toInstant(ZoneOffset.UTC)
                            .atZone(OWNER_ZONE));
                    Currency currency = Currency.valueOf(rs.getString("currency"));
                    BigDecimal amount = rs.getBigDecimal("amount");
                    Map<Currency, Money> totals = months.get(month);
                    if (totals != null) {
                        totals.merge(currency, new Money(currency, amount, 1),
                                (had, add) -> new Money(currency, had.amount().add(add.amount()), had.payments() + 1));
                    }
                });
        List<Money> allTime = jdbc.sql("SELECT currency, SUM(amount), COUNT(*) FROM subscription_payment GROUP BY currency ORDER BY currency")
                .query((rs, row) -> new Money(Currency.valueOf(rs.getString(1)), rs.getBigDecimal(2), rs.getLong(3))).list();
        List<PlanRevenue> byPlan = jdbc.sql("""
                SELECT p.plan_id, s.name, p.currency, SUM(p.amount), COUNT(*) FROM subscription_payment p
                JOIN subscription_plan s ON s.id = p.plan_id GROUP BY p.plan_id, s.name, p.currency ORDER BY s.name, p.currency
                """).query((rs, row) -> new PlanRevenue(rs.getString(1), rs.getString(2), Currency.valueOf(rs.getString(3)),
                rs.getBigDecimal(4), rs.getLong(5))).list();
        List<Month> listed = months.entrySet().stream()
                .map(entry -> new Month(entry.getKey().toString(), List.copyOf(entry.getValue().values()))).toList();
        return new Revenue(List.copyOf(months.get(current).values()), List.copyOf(months.get(current.minusMonths(1)).values()),
                allTime, listed, byPlan);
    }

    /** Recorded activations of every clinic, newest first. */
    public List<PaymentRow> payments(int limit) {
        return jdbc.sql("""
                SELECT p.id, p.clinic_id, p.plan_id, s.name, p.amount, p.currency, p.period_start, p.period_end, p.source,
                       p.note, p.created_at, c.name AS clinic_name
                FROM subscription_payment p JOIN subscription_plan s ON s.id = p.plan_id JOIN clinics c ON c.id = p.clinic_id
                ORDER BY p.created_at DESC, p.id LIMIT :limit
                """).param("limit", Math.max(1, Math.min(limit, 500)))
                .query((rs, row) -> new PaymentRow(new Subscriptions.Payment(rs.getString(1), rs.getString(2), rs.getString(3),
                        rs.getString(4), rs.getBigDecimal(5), Currency.valueOf(rs.getString(6)),
                        rs.getObject(7, LocalDateTime.class).toInstant(ZoneOffset.UTC),
                        rs.getObject(8, LocalDateTime.class).toInstant(ZoneOffset.UTC),
                        Subscriptions.Source.valueOf(rs.getString(9)), rs.getString(10),
                        rs.getObject(11, LocalDateTime.class).toInstant(ZoneOffset.UTC)), rs.getString(12))).list();
    }
}
