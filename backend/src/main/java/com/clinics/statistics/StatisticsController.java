package com.clinics.statistics;

import java.time.LocalDate;

import com.clinics.identity.ClinicContext;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class StatisticsController {
    private final ClinicContext clinics;
    private final StatisticsService statistics;

    public StatisticsController(ClinicContext clinics, StatisticsService statistics) {
        this.clinics = clinics;
        this.statistics = statistics;
    }

    @GetMapping("/api/statistics/activity")
    public StatisticsService.Activity activity(Authentication authentication,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return statistics.activity(clinics.current(authentication), from, to);
    }
}
