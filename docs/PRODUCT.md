# Product

Status: confirmed direction; detailed specification in progress. Updated: 2026-11-26.

## Goal and pilot
Deliver a complete, simple dental clinic management product that clinics use
daily and eventually pay for. The market is Syria only (D32). Earlier interest
from two dentists is interest, not validated adoption or revenue.

## Scope change of 2026-11-26
The owner widened the product (D32 to D38). Where this section and the list
below disagree, this section wins.
- A doctor and a secretary on separate accounts; several doctors and branches later (D33).
- The daily basics work offline and sync when the internet returns (D34).
- Android by APK; iPhone and desktop through an installed web app (D35); one permanent QR code (D36).
- Then, in order: tooth chart, treatment plans, and prescriptions; price list,
  invoices, expenses, and financial reports; inventory and lab orders; a
  WhatsApp reminder button (D37).
- The owner chooses the visual design from presented options (D38).

## Confirmed first release
- Superseded by D33 and D34: one clinic per doctor, doctor-only access, online operation.
- Flutter web experience optimized for iPhone; native iOS distribution is deferred.
- Arabic-first, RTL, clear labels, few steps, and a calm interface.
- Quick patient search and reliable records.
- Book an appointment before requiring a complete patient profile. A new name creates a minimal record; the phone is optional (D73).
- Appointments represent arrival times, not fixed-duration treatment slots. Start with the backend before the Flutter prototype.
- Patient basics, medical alerts, dental visit history, tooth-linked treatment plans, and basic patient balances/payments.
- Include primary and permanent teeth, including mixed dentition. Working numbering choice is two-digit FDI; see DENTAL_RECORDS.md for evidence and boundaries.
- A voice assistant on every screen: press and hold, speak, and the right screen opens
  with fields filled for review. It covers every feature through registration,
  searches clinic data first, asks when unsure, and never saves. On-device speech
  recognition first, server audio fallback. Web and Android first; see
  [Voice assistant](AI_ASSISTANT.md).
- The assistant also answers questions (D30):
  - it lists what it can do;
  - it answers questions about the clinic's own records with server-computed values;
  - it declines medical questions with a fixed reply.
- A realistic patient record (D24), with an optional medical history and visible alerts (D25).
- Bottom-bar navigation (D26).
- Appointment reasons, notes, and no-shows (D27).
- Visits, attachments, and statistics screens (D29).
- Simple payments in SYP and USD with a separate balance per currency (D28).
- Voice input should later cover visit fields and dictated notes, with review before saving.
- English project documentation; AWS hosting; zero current out-of-pocket operating budget.

The owner also selected patient profile edits, clinical amendments, audit,
backup/restore, revocable sharing, operational statistics, tooth state and
treatment tracking, and document issuance. See [Backend expansion](BACKEND_EXPANSION.md)
for implementation order and decisions that are still open.

## Deferred
Other specialties, App Store and Windows releases, automatic reminder sending,
and continuous voice conversation. Staff roles, offline synchronization,
inventory, and reminders left this list on 2026-11-26 (D33, D34, D37).

## Success and limits
Measure completed real workflows, doctor corrections, time to find a record/book
a visit, repeat usage, and willingness to pay. Numeric targets and pilot duration
must be agreed with the dentists. Real patient data is not yet authorized for a
particular hosting or AI configuration; use synthetic data for initial prototypes.

Patient and medical fields (D24, D25), currencies and payment rules (D28), and
appointment statuses (D27) are now specified. Treatment states, price lists, and
further appointment policies remain to be specified.
