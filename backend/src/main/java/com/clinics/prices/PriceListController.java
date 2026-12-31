package com.clinics.prices;

import com.clinics.identity.ClinicContext;
import jakarta.validation.Valid;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** The clinic's price list (D109). */
@RestController
@RequestMapping("/api/price-list")
public class PriceListController {
    private final ClinicContext clinics;
    private final PriceListService prices;

    public PriceListController(ClinicContext clinics, PriceListService prices) {
        this.clinics = clinics;
        this.prices = prices;
    }

    @GetMapping
    public PriceListService.PriceList get(Authentication auth) {
        return prices.get(clinics.current(auth));
    }

    @PutMapping
    public PriceListService.PriceList save(Authentication auth, @Valid @RequestBody PriceListService.ListInput request) {
        return prices.save(clinics.current(auth), request);
    }
}
