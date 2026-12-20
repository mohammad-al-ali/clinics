package com.clinics.dental;

import java.util.List;
import java.util.UUID;
import com.clinics.identity.ClinicContext;
import jakarta.validation.Valid;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/patients/{id}/tooth-chart")
public class ToothChartController {
    private final ClinicContext clinics;
    private final ToothChartService chart;

    public ToothChartController(ClinicContext clinics, ToothChartService chart) {
        this.clinics = clinics;
        this.chart = chart;
    }

    @GetMapping
    public ToothChartService.Chart get(Authentication auth, @PathVariable UUID id) {
        return chart.chart(clinics.current(auth), id.toString());
    }

    @PutMapping("/{tooth}")
    public ToothChartService.Tooth save(Authentication auth, @PathVariable UUID id, @PathVariable String tooth,
            @Valid @RequestBody ToothChartService.Input input) {
        return chart.save(clinics.current(auth), id.toString(), tooth, input);
    }

    @GetMapping("/{tooth}/history")
    public List<ToothChartService.Change> history(Authentication auth, @PathVariable UUID id,
            @PathVariable String tooth) {
        return chart.history(clinics.current(auth), id.toString(), tooth);
    }
}
