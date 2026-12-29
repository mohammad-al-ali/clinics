package com.clinics.expenses;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import com.clinics.identity.ClinicContext;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import org.springframework.format.annotation.DateTimeFormat;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.Authentication;
import org.springframework.web.bind.annotation.*;

/** The clinic's expenses and the categories they are sorted by (D107). */
@RestController
@RequestMapping("/api/expenses")
public class ExpenseController {
    public record NewCategory(@NotBlank @Size(max = 40) String name) {}

    private final ClinicContext clinics;
    private final ExpenseService expenses;
    private final ExpenseCategories categories;

    public ExpenseController(ClinicContext clinics, ExpenseService expenses, ExpenseCategories categories) {
        this.clinics = clinics;
        this.expenses = expenses;
        this.categories = categories;
    }

    @GetMapping
    public List<ExpenseService.Expense> list(Authentication auth,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "50") @Min(1) @Max(100) int size) {
        return expenses.list(clinics.current(auth), from, to, page, size);
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public ExpenseService.Expense record(Authentication auth, @RequestHeader("Idempotency-Key") UUID key,
            @Valid @RequestBody ExpenseService.ExpenseInput request) {
        return expenses.record(clinics.current(auth), key, request);
    }

    @PostMapping("/{id}/correction")
    @ResponseStatus(HttpStatus.CREATED)
    public ExpenseService.Expense correct(Authentication auth, @PathVariable UUID id,
            @RequestHeader("Idempotency-Key") UUID key, @Valid @RequestBody ExpenseService.ExpenseInput request) {
        return expenses.correct(clinics.current(auth), id, key, request);
    }

    @PostMapping("/{id}/cancel")
    public ExpenseService.Expense cancel(Authentication auth, @PathVariable UUID id) {
        return expenses.cancel(clinics.current(auth), id);
    }

    @GetMapping("/summary")
    public ExpenseService.Summary summary(Authentication auth,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate from,
            @RequestParam @DateTimeFormat(iso = DateTimeFormat.ISO.DATE) LocalDate to) {
        return expenses.summary(clinics.current(auth), from, to);
    }

    @GetMapping("/categories")
    public ExpenseCategories.Categories categories(Authentication auth) {
        return categories.list(clinics.current(auth));
    }

    @PostMapping("/categories")
    public ExpenseCategories.Categories addCategory(Authentication auth, @Valid @RequestBody NewCategory request) {
        return categories.add(clinics.current(auth), request.name());
    }

    @DeleteMapping("/categories")
    public ExpenseCategories.Categories removeCategory(Authentication auth,
            @RequestParam @NotBlank @Size(max = 40) String name) {
        return categories.remove(clinics.current(auth), name);
    }
}
