package com.clinics.lists;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.ClinicContext;
import com.clinics.lists.ClinicListService.Items;
import com.clinics.lists.ClinicListService.Kind;

/** One path per list, so each has its own permission. */
@RestController
@RequestMapping("/api/clinic-lists")
public class ClinicListController {
    public record NewItem(@NotBlank @Size(max = 80) String name) {}

    private final ClinicContext clinics;
    private final ClinicListService lists;

    public ClinicListController(ClinicContext clinics, ClinicListService lists) {
        this.clinics = clinics;
        this.lists = lists;
    }

    @GetMapping("/procedures")
    public Items procedures(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.PROCEDURE);
    }

    @PostMapping("/procedures")
    public Items addProcedure(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.PROCEDURE, item.name());
    }

    @GetMapping("/diseases")
    public Items diseases(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.DISEASE);
    }

    @PostMapping("/diseases")
    public Items addDisease(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.DISEASE, item.name());
    }

    @GetMapping("/allergies")
    public Items allergies(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.ALLERGY);
    }

    @PostMapping("/allergies")
    public Items addAllergy(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.ALLERGY, item.name());
    }

    @GetMapping("/areas")
    public Items areas(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.AREA);
    }

    @PostMapping("/areas")
    public Items addArea(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.AREA, item.name());
    }

    @GetMapping("/occupations")
    public Items occupations(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.OCCUPATION);
    }

    @PostMapping("/occupations")
    public Items addOccupation(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.OCCUPATION, item.name());
    }
}
