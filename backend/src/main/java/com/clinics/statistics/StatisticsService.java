package com.clinics.statistics;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.time.temporal.ChronoUnit;

import com.clinics.appointments.AppointmentService;
import com.clinics.dental.DentalVisitService;
import com.clinics.finance.LedgerService;
import com.clinics.patients.PatientLookup;
import java.util.List;
import com.clinics.identity.ClinicContext;
import com.clinics.shared.ApiException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class StatisticsService {
    private final AppointmentService appointments;
    private final DentalVisitService visits;
    private final PatientLookup patients;
    private final LedgerService ledger;

    public StatisticsService(AppointmentService appointments, DentalVisitService visits, PatientLookup patients,
            LedgerService ledger) {
        this.appointments = appointments;
        this.visits = visits;
        this.patients = patients;
        this.ledger = ledger;
    }

    public record Activity(LocalDate from, LocalDate to, String timezone,
                           AppointmentService.Counts appointments, long completedVisits, long newPatients,
                           List<LedgerService.Balance> collected) {}

    @Transactional(readOnly = true)
    public Activity activity(ClinicContext.Clinic clinic, LocalDate from, LocalDate to) {
        if (from.getYear() < 1001 || to.getYear() > 9998 || from.isAfter(to)
                || ChronoUnit.DAYS.between(from, to) >= 93) {
            throw ApiException.invalid("Choose a valid date range of at most 93 days.");
        }
        ZoneId zone = ZoneId.of(clinic.timezone());
        LocalDateTime start = LocalDateTime.ofInstant(from.atStartOfDay(zone).toInstant(), ZoneOffset.UTC);
        LocalDateTime end = LocalDateTime.ofInstant(to.plusDays(1).atStartOfDay(zone).toInstant(), ZoneOffset.UTC);
        return new Activity(from, to, clinic.timezone(), appointments.countArrivals(clinic.id(), start, end),
                visits.countCompleted(clinic.id(), start, end), patients.countCreated(clinic.id(), start, end),
                ledger.collected(clinic.id(), from, to));
    }
}
