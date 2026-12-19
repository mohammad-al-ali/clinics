package com.clinics.admin;

import java.util.List;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** The owner's overview and revenue (D81). Read-only; every route needs a FULL administrator token. */
@RestController
@RequestMapping("/admin/api")
class AdminDashboardController {
    private final AdminDashboard dashboard;

    AdminDashboardController(AdminDashboard dashboard) {
        this.dashboard = dashboard;
    }

    @GetMapping("/dashboard")
    AdminDashboard.Dashboard dashboard(@RequestParam(defaultValue = "14") int endingWithinDays) {
        return dashboard.get(endingWithinDays);
    }

    @GetMapping("/payments")
    List<AdminDashboard.PaymentRow> payments(@RequestParam(defaultValue = "100") int limit) {
        return dashboard.payments(limit);
    }
}
