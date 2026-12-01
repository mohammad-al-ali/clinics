package com.clinics.assistant;

import java.util.List;
import org.springframework.stereotype.Component;
import com.clinics.identity.Actor;
import com.clinics.patients.PatientLookup;
import com.clinics.patients.PatientService.Patient;
import com.clinics.shared.ArabicText;

/**
 * Finds the patient the caller named, within the caller's clinic. A spoken phone number is
 * decisive when it matches. A name alone selects a patient only when exactly one record has
 * that full name; otherwise the doctor chooses.
 */
@Component
public class PatientMatcher {
    private static final int CHOICES = 5;

    private final PatientLookup patients;

    public PatientMatcher(PatientLookup patients) {
        this.patients = patients;
    }

    public sealed interface Match permits None, One, Many {}

    public record None() implements Match {}

    public record One(Patient patient) implements Match {}

    public record Many(List<Patient> patients) implements Match {}

    public Match find(Actor actor, String name, String phone) {
        if (phone != null) {
            List<Patient> byPhone = patients.matchPhone(actor, phone, CHOICES);
            if (byPhone.size() == 1) return new One(byPhone.get(0));
            if (byPhone.size() > 1) {
                if (name != null) {
                    var named = byPhone.stream().filter(patient -> sameName(patient, name)).toList();
                    if (named.size() == 1) return new One(named.get(0));
                }
                return new Many(byPhone);
            }
        }
        if (name == null) return new None();
        List<Patient> byName = patients.matchName(actor, name, CHOICES);
        var exact = byName.stream().filter(patient -> sameName(patient, name)).toList();
        if (phone == null && exact.size() == 1) return new One(exact.get(0));
        return byName.isEmpty() ? new None() : new Many(byName);
    }

    public boolean nameExists(Actor actor, String name) {
        return patients.matchName(actor, name, CHOICES).stream().anyMatch(patient -> sameName(patient, name));
    }

    private static boolean sameName(Patient patient, String name) {
        return ArabicText.foldName(patient.name()).equals(ArabicText.foldName(name));
    }
}
