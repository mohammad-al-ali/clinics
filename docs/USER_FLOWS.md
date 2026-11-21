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
times with no duration/end; nearby/equal arrivals are allowed. A booking can
carry an optional reason and note (D27).

## The day's arrivals (D27)
1. Counter tiles above the list show الكل، بالانتظار، وصلوا، لم يحضروا (and
   ملغاة when there are any). Tapping one shows only that status.
2. When the patient comes, press «وصل» on the card. «تراجع» stays for five
   seconds, because a large button is easy to press by mistake.
3. The card's menu holds تغيير الوقت، لم يحضر، and إلغاء الموعد. Cancelling
   asks first, takes an optional reason, and offers to change the time instead.
4. A patient marked «لم يحضر» who comes late can still be marked «وصل متأخرًا».
   Any status can go back to «محجوز» from the menu.
5. Later days offer no «وصل» or «لم يحضر» until that day comes.
6. The patient record lists upcoming and past appointments with the same menu.
7. Said to the assistant («ليلى وصلت»، «علي ما إجا»، «أجّل موعد ليلى لبكرا»), the
   change opens in a window over the current screen and waits for the doctor's
   press.

## Visit and payment
Open a patient, review alerts/history, add tooth-linked visit details by typing
or voice, review the draft, then save. Maintain planned versus completed
treatment and record a payment through distinct explicit actions. Detailed
financial and treatment behavior must be specified before implementation.

Payments (D28): from the record's «الحساب» card, «تسجيل دفعة» takes an amount,
a currency, a method, and a date, shows the balance after it, and asks for
confirmation. A visit can carry a fee. A mistaken entry is reversed, never deleted.

Files: from the record's «الملفات» card, add a photo (camera or gallery) or a
PDF, JPG, or PNG up to 5 MiB, and open it from the list. Wrong types and large
files are refused with a reason before anything is uploaded.

Statistics: المزيد › الإحصاءات shows appointments by status, visits, new
patients, and money collected per currency for today, this week (from
Saturday), this month, last month, or a chosen range of at most 93 days.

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
- Mark an arrival, undo it within five seconds, and see the counters follow.
- Cancel with a reason, then return the appointment to «محجوز».
- Confirm that a later day cannot be marked arrived or missed.
- Move an appointment to another day from the day list and from the record.
- Validate the flow on actual pilot iPhones with Arabic input and RTL.
