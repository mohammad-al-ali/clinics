package com.clinics.lists;

import java.util.List;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import com.clinics.identity.ClinicContext;
import com.clinics.lists.ClinicListService.Items;
import com.clinics.lists.ClinicListService.Kind;
import com.clinics.lists.ClinicListService.Level;

/** One path per list, so each has its own permission. */
@RestController
@RequestMapping("/api/clinic-lists")
public class ClinicListController {
    /** The longest name of any list; each list has its own limit in {@link Kind}. */
    private static final int MAX_NAME = 120;

    public record NewItem(@NotBlank @Size(max = MAX_NAME) String name) {}

    public record NewSetting(@NotBlank @Size(max = MAX_NAME) String name, Level level,
            @Size(max = ClinicListService.MAX_LINKED) List<@NotBlank @Size(max = MAX_NAME) String> medicines) {}

    private final ClinicContext clinics;
    private final ClinicListService lists;

    public ClinicListController(ClinicContext clinics, ClinicListService lists) {
        this.clinics = clinics;
        this.lists = lists;
    }

    @GetMapping("/procedures")
    public Items listProcedure(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.PROCEDURE);
    }

    @PostMapping("/procedures")
    public Items addProcedure(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.PROCEDURE, item.name());
    }

    @DeleteMapping("/procedures")
    public Items removeProcedure(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.PROCEDURE, name);
    }

    @GetMapping("/diseases")
    public Items listDisease(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.DISEASE);
    }

    @PostMapping("/diseases")
    public Items addDisease(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.DISEASE, item.name());
    }

    @PutMapping("/diseases/settings")
    public Items setDisease(Authentication auth, @Valid @RequestBody NewSetting setting) {
        return lists.set(clinics.current(auth), Kind.DISEASE, setting.name(), setting.level(), setting.medicines());
    }

    @DeleteMapping("/diseases")
    public Items removeDisease(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.DISEASE, name);
    }

    @GetMapping("/allergies")
    public Items listAllergy(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.ALLERGY);
    }

    @PostMapping("/allergies")
    public Items addAllergy(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.ALLERGY, item.name());
    }

    @PutMapping("/allergies/settings")
    public Items setAllergy(Authentication auth, @Valid @RequestBody NewSetting setting) {
        return lists.set(clinics.current(auth), Kind.ALLERGY, setting.name(), setting.level(), setting.medicines());
    }

    @DeleteMapping("/allergies")
    public Items removeAllergy(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.ALLERGY, name);
    }

    @GetMapping("/areas")
    public Items listArea(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.AREA);
    }

    @PostMapping("/areas")
    public Items addArea(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.AREA, item.name());
    }

    @DeleteMapping("/areas")
    public Items removeArea(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.AREA, name);
    }

    @GetMapping("/occupations")
    public Items listOccupation(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.OCCUPATION);
    }

    @PostMapping("/occupations")
    public Items addOccupation(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.OCCUPATION, item.name());
    }

    @DeleteMapping("/occupations")
    public Items removeOccupation(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.OCCUPATION, name);
    }

    @GetMapping("/visit-reasons")
    public Items listVisitReason(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.VISIT_REASON);
    }

    @PostMapping("/visit-reasons")
    public Items addVisitReason(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.VISIT_REASON, item.name());
    }

    @DeleteMapping("/visit-reasons")
    public Items removeVisitReason(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.VISIT_REASON, name);
    }

    @GetMapping("/medicines")
    public Items listMedicine(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.MEDICINE);
    }

    @PostMapping("/medicines")
    public Items addMedicine(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.MEDICINE, item.name());
    }

    @DeleteMapping("/medicines")
    public Items removeMedicine(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.MEDICINE, name);
    }

    @GetMapping("/doses")
    public Items listDose(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.DOSE);
    }

    @PostMapping("/doses")
    public Items addDose(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.DOSE, item.name());
    }

    @DeleteMapping("/doses")
    public Items removeDose(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.DOSE, name);
    }

    @GetMapping("/frequencies")
    public Items listFrequency(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.FREQUENCY);
    }

    @PostMapping("/frequencies")
    public Items addFrequency(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.FREQUENCY, item.name());
    }

    @DeleteMapping("/frequencies")
    public Items removeFrequency(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.FREQUENCY, name);
    }

    @GetMapping("/durations")
    public Items listDuration(Authentication auth) {
        return lists.list(clinics.current(auth), Kind.DURATION);
    }

    @PostMapping("/durations")
    public Items addDuration(Authentication auth, @Valid @RequestBody NewItem item) {
        return lists.add(clinics.current(auth), Kind.DURATION, item.name());
    }

    @DeleteMapping("/durations")
    public Items removeDuration(Authentication auth, @RequestParam @NotBlank @Size(max = MAX_NAME) String name) {
        return lists.remove(clinics.current(auth), Kind.DURATION, name);
    }
}
