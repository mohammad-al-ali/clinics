# User flows

Status: product direction confirmed; interaction details proposed.

## Design principles
Prioritize everyday tasks over dashboards. Use Arabic labels alongside clear
icons, progressive disclosure, visible feedback, and recoverable errors. Never
display success until the server confirms a write. Online-only must be explicit
when connectivity fails; do not imply an unsaved change is synchronized.

## Book first
1. Start from Today and choose Add appointment.
2. Find an existing patient or enter a new patient's name and one phone number.
3. Select a date/time and review the booking.
4. Save the appointment and minimal patient record together for a new patient.
5. Open the patient from the appointment and complete clinical details at the visit.

Proposed safeguards: clarify duplicate candidates instead of silently merging;
preserve entered values after errors; prevent retries from duplicating bookings.
Phones are not unique in the first backend slice. The owner selected arrival
times with no duration/end; nearby/equal arrivals are allowed. The first slice
supports BOOKED -> ARRIVED/CANCELLED and versioned rescheduling while BOOKED.

## Visit and payment
Open a patient, review alerts/history, add tooth-linked visit details by typing
or voice, review the draft, then save. Maintain planned versus completed
treatment and record a payment through distinct explicit actions. Detailed
financial and treatment behavior must be specified before implementation.

## Initial navigation
Today, patient search, and patient record are the initial destinations. Today
shows appointments and a prominent booking action; appointment selection opens
the patient. A multi-clinic dropdown discussed earlier belongs to the deferred
multi-clinic phase, not the single-clinic pilot.

## Acceptance scenarios
- Book a new patient without completing medical fields.
- Find and reuse an existing patient without creating a duplicate.
- Disambiguate patients sharing a name.
- Recover from denied microphone permission, network errors, and failed saves.
- Complete the same core task manually when AI is disabled.
- Book by voice from any screen; choose between patients who share a name; confirm
  that nothing is saved until the doctor presses Save.
- Validate the flow on actual pilot iPhones with Arabic input and RTL.
