# Clinical file: tooth chart, diagnosis, treatment plan, prescriptions, invoices, links, dashboard

Status: **proposal of 2026-12-20; the order is confirmed (D83).** C4 (prescriptions) is built on the server and, as a prototype on demo data, in the app, owner review pending (see C4); C1 is built, and its screens (a tab «الأسنان» in the record, reviewed in the browser on demo data) were **approved by the owner on 2026-12-20**; they are not yet connected to the server. C2's server is built and verified on GitHub (2026-12-20, 819 server tests); its screens are not built and not approved, and C3 onward is not built.
It answers the owner's request to complete the missing features of D46. Screens follow the rule of D53 and D59: a prototype in
Flutter with demo data, reviewed in the browser, approved, then connected to the server.

## Order (confirmed, D83)
| Step | What | Depends on | Size |
| --- | --- | --- | --- |
| C1 | Tooth chart: state of every tooth and its history | visits with a tooth code (exist) | L |
| C2 | Diagnosis forms: configurable templates, a dental set first | C1 | L |
| C3 | Treatment plan: items per tooth, status, estimate, progress | C1, C2, visits | L |
| C4 | Prescriptions | patient record, medical history (allergies) | M |
| C5 | Invoices with gap-free numbers per clinic | the ledger (exists) | M |
| C6 | Documents behind secret links, QR, and WhatsApp (D50) | C3, C4, C5, a hosted server | L |
| C7 | The patient link with a verification question (D51) | C6 | M |
| D | The doctor's dashboard | the ledger and visits now; the plan card after C3 | M |
| — | The shareable medical record | **postponed** | — |

The dashboard needs no other step for its first three cards, so it can ship alongside C1.
C6 and C7 can be built and tested locally, but a patient can open a link only when the server is reachable from outside; the pilot
host of D82 holds fictional data only, so real patients still wait for paid hosting (D52).

## C1: the tooth chart (server built 2026-12-20, screens not built)
**Goal.** The doctor sees the whole mouth at a glance, marks what he finds in two taps, and the chart tells him what still needs treatment.

**Screen (a tab «الأسنان» in the patient record).**
- FDI numbering as the visit form already uses, permanent and primary teeth with one switch. The chart keeps the dentist's
  orientation (the patient's right on the viewer's left) even in a right-to-left app, and says so with two small labels.
- Phones show four rows of eight teeth, one per quadrant, each tooth at least 44 px wide. Wide windows show the two full arches.
- Each tooth is coloured by its state and carries a small icon, never colour alone. A strip under the chart counts the states
  («٣ نخور · ٢ محشو · ١ يحتاج قلع») and each count filters the chart.
- Tapping a tooth opens a sheet: the current state as one-tap chips, the five surfaces (mesial, distal, occlusal or incisal,
  buccal or labial, lingual or palatal) as five tappable cells, a note, the history of this tooth taken from the visits, and two buttons:
  «تسجيل معالجة» (opens the visit form with this tooth) and «إضافة إلى خطة العلاج» (C3).
- «ما يحتاج علاجًا» highlights the teeth in states that need work and offers «إنشاء خطة من المحدّد».

**Built on the server (D84: 2D now, 3D later).**
- Migration V24: `tooth_states` (one row per examined tooth, with a version) and `tooth_state_history` (append-only); both go with their patient.
- `GET /api/patients/{id}/tooth-chart` lists the examined teeth, `PUT /api/patients/{id}/tooth-chart/{tooth}` records one tooth,
  and `GET .../{tooth}/history` lists its changes with who made each. A tooth that was never examined has no entry and is never made sound.
- States: SOUND, CARIES, FILLED, ROOT_CANAL, CROWN, BRIDGE, IMPLANT, MISSING, EXTRACTION_NEEDED, FRACTURED, IMPACTED; the response says
  `needsTreatment` for CARIES, EXTRACTION_NEEDED, and FRACTURED. Five surfaces; they are refused for a MISSING or IMPLANT tooth.
- Optimistic version per tooth (0 for a new one). The same request sent again is answered with the stored tooth, another stale one is 409.
- Read with `VISITS_READ` (a secretary reads it), changed with `VISITS_WRITE`. Audit event `TOOTH_CHART_SAVED` with the patient and version only.
- Sync: a new kind `TOOTH_CHART`, one item per patient holding every tooth, readable with `VISITS_READ`.
- Not built: the assistant's chart answers, updating a state from a visit procedure, and every screen.

**States (a proposal for the two dentists to review, item 14 of the pending questions).**
سليم، نخر، محشو، معالجة جذور، تاج، جسر (دعامة أو بدلة)، زرعة، مفقود، يحتاج قلع، مكسور، مطمور. Each state has a code, an
Arabic label, and a flag «needs treatment» (نخر، يحتاج قلع، مكسور).

**Data (proposal).**
- `tooth_states`: one current row per clinic, patient, and tooth, holding the state, the surfaces marked, a note, and a version;
  `tooth_state_history`: append-only, one row per change, with who and when, as the medical history does.
- Ids are chosen by the device and a repeat is safe (D78); the table joins the sync log as a new kind, readable with `VISITS_READ` and
  writable with `VISITS_WRITE`. A secretary reads the chart and cannot change it, as with visits today.
- Recording a visit procedure for a tooth can offer to update that tooth's state (for example «حشوة» to محشو), never silently.
- Every change is audited without medical content, and the assistant can answer «ما حالة السن ٣٦؟» from the record without advice.

## C2: diagnosis forms (scope chosen, D87; server built, screens not built)
**Chosen scope (owner, 2026-12-20).** The dental set ships ready as a template stored as data, filled by the doctor in a visit; the
template **editor** (copy a template, add fields and sections) comes later. A completed form **suggests** updating the tooth chart and
changes nothing until the doctor taps to confirm.

**Template.** A list of sections, each a list of fields. Field types: `choice`, `multi_choice`, `number`, `text`, `date`, `tooth`, and
`tooth_findings` (a list of {tooth, finding, note} rows, the per-tooth diagnosis). A choice option may carry `suggestsState`, a tooth
state (D84) the client offers for the tooth when that finding is chosen. A field may be required (checked when the form is completed,
not while it is a draft). The definition is JSON validated by the server; the dental set is built in (`clinic_id` null, code
`DENTAL`, version 1) and every clinic reads it. A later clinic copy is a row with the clinic's id and a higher version.

**Dental set (draft wording, to be reviewed by the two dentists).**
1. Chief complaint: the complaint in the patient's words (text), how long (choice), pain (none, mild, moderate, severe), pain kind
   (multi: on cold, on heat, on biting, spontaneous, at night).
2. Clinical examination: extra-oral (text), soft tissue (text), oral hygiene (good, fair, poor), gums (healthy, gingivitis,
   periodontitis), tooth mobility (none, mild, moderate, severe), bite (text).
3. Per-tooth diagnosis (`tooth_findings`): findings such as superficial, moderate, or deep caries; reversible or irreversible
   pulpitis; pulp necrosis; apical periodontitis; fracture; needs extraction; impacted; each with the tooth state it suggests.
4. Radiographic findings: kind (periapical, bitewing, panoramic; multi), findings (text).
5. Plan: the proposed plan in words (text), which C3 later turns into items.

**Completed form.** Belongs to a patient and optionally a visit of that patient, keeps the template id, code, and version it used,
holds the answers as JSON, and has a version per form. Draft until completed; a saved change appends to an append-only history, as the
chart does. The id is chosen by the device and a repeat is safe (D78).

**Server (built, migration V28).** `diagnosis_templates` (global rows with a null clinic and a unique owner key, plus later clinic copies),
`diagnosis_forms`, and an append-only `diagnosis_form_history`; the built-in set is seeded with code `DENTAL`, version 1, marked
`reviewed: false`. `GET /api/diagnosis/templates` lists every visible version with a `latest` flag; `GET /api/patients/{id}/diagnosis-forms`
and `GET .../{formId}` read; `PUT .../{formId}` creates or updates with the version read (0 for new), `complete`, and an optional
`visitId`. Read needs `VISITS_READ` (a secretary reads), write needs `VISITS_WRITE`. The server validates answers against the template
(types, options, FDI codes, lengths, a 32 KB cap) and enforces required fields only when completing. A completed form stays completed
(a draft save is 409 `FORM_COMPLETED`); it can still be corrected by completing again, which keeps the first completion time. A form keeps
its template. Audit event `DIAGNOSIS_FORM_SAVED` with the patient and version only. Sync kind `DIAGNOSIS_FORM`, one item per patient
holding its forms. The chart suggestion is made on the client from `suggestsState`; the server never changes the chart from a form.

**Screens (after the server).** From a visit or the record: «تشخيص جديد», the template's sections as steps with the progress shown,
tooth findings added from the chart's own tooth picker, a save as draft, a complete button, and the suggestion sheet «تحديث مخطط
الأسنان؟» listing the proposed changes with a tick each. Prototype on demo data first, reviewed in the browser (D53, D59).

## C3: the treatment plan (scope chosen, D90; server and screens not built yet)
The diagnosis forms screens were approved on 2026-12-20 (D90); they are a prototype on demo data and not yet connected to the server.

**Chosen (owner, D90).** A visit offers the patient's pending plan items to pick: a tap links the visit to the item and marks it in
progress or done, and suggests the charge from the estimate; nothing changes or is charged without that tap. The clinic price list came later (D109):
the estimate starts from the price of the procedure and the doctor may change it.

**Model.** One plan per patient, made of ordered items (no separate plan row). An item has: a tooth (FDI) or none for a general scope, an
optional procedure code (the `VisitProcedure` codes), a required description in Arabic, a status (`PROPOSED`, `ACCEPTED`, `IN_PROGRESS`,
`DONE`, `DECLINED`), an optional estimate (an amount and its own currency, SYP or USD), a note, a sort order, an optional link to the
visit that did it, a version per item, and who and when. The device chooses the item id (a repeat is safe, D78). An item is never
deleted: a mistaken or refused one is `DECLINED`. Statuses move freely (the doctor's judgement); every change is appended to a history.

**Money (D33).** An estimate is financial: it is returned and counted only for an account with `FINANCE_READ`, so a secretary or a nurse
without it sees items with no amount and no totals, and an estimate is set or changed only with `FINANCE_WRITE` (a request that changes it
without that is 403; a request that leaves it alone keeps it). The server computes the totals per currency: the estimate of the items not
yet done or declined (remaining) and of the done ones, plus the counts by status.

**Server (to build, migration V29).** `GET /api/patients/{id}/treatment-plan` returns the items in order and the totals;
`PUT /api/patients/{id}/treatment-plan/items/{itemId}` creates or updates one item with the version read (0 for new) and an optional
`visitId` (checked to be this patient's visit of this clinic). Read needs `VISITS_READ`, write needs `VISITS_WRITE`. Audit event
`TREATMENT_PLAN_SAVED` (patient and version only). Sync kind `TREATMENT_PLAN`, one item per patient, with estimates removed for an actor
without `FINANCE_READ`. Creating a plan from the chart's needs-treatment teeth or from a diagnosis form's findings is done by the client,
one item per confirmed tooth, through the same call.

**Screens (after the server).** A tab «خطة العلاج» in the patient record: the items as cards grouped by status with a progress bar and the
remaining estimate (only with `FINANCE_READ`), «إضافة بند» and «إنشاء خطة من المحدّد» (from the chart's teeth that need treatment),
a reorder control, and in the visit form a section «من خطة العلاج» listing the pending items to tap. Prototype on demo data, reviewed
in the browser, then approved (D53, D59).

## C4: prescriptions (server built 2026-12-20; app screens written 2026-12-20 as a prototype on demo data, owner review pending, tests NOT run)
**Scope chosen by the owner:** prescriptions only. Invoices (C5) are postponed. No public link, PDF, or WhatsApp (C6, later), and
no dosing advice anywhere.

**Built on the server (migration V30; V29 belongs to another session).**
- A prescription belongs to a clinic and a patient, optionally to one visit of that patient, and holds 1 to 20 ordered lines
  (medicine name in free text, up to 120 characters, required; dose, frequency, duration up to 60; a line note up to 200), a free note
  (up to 1000), and the server's issue time. It is numbered per clinic from 1 without gaps: the number comes from a counter row locked in
  the same transaction that inserts the prescription, so a refused or rolled-back issue gives its number back. A cancelled prescription
  keeps its number.
- Never edited, never deleted. `POST /api/patients/{id}/prescriptions` issues (a UUID `Idempotency-Key` is the prescription's id; the same
  request again returns the stored row, another request with that id or an id of another clinic is 409 `IDEMPOTENCY_CONFLICT`).
  `GET` on the same path lists the patient's prescriptions, newest first, with `page` and `size`. `GET .../{prescriptionId}` reads one.
  `POST .../{prescriptionId}/cancel` takes a required `reason` (status ISSUED to CANCELLED with time, account, and reason; cancelling twice
  returns the first cancellation unchanged). A correction is a cancellation plus a new prescription.
- `GET /api/prescriptions/medicines?q=&limit=` suggests the clinic's own previously issued medicine names (not cancelled ones), the most
  used first, names that start with the typed text or have a word that does before names that only contain it, ignoring case, Arabic
  diacritics, hamza forms, and digit forms. There is no bundled drug list (unresolved 4 stays a later choice).
- Permissions: `PRESCRIPTIONS_READ` (list, read) and `PRESCRIPTIONS_WRITE` (issue, check, cancel, suggestions). The doctor holds both, the
  NURSE template holds READ, the SECRETARY template and ACCOUNTANT hold neither; the doctor may grant them per person (D55).
- Audit: `PRESCRIPTION_ISSUED` (target: the prescription; version: how many allergy warnings were shown, 0 for none) and
  `PRESCRIPTION_CANCELLED`; never the medicines or the reason. Sync: a new kind `PRESCRIPTION`, one item per prescription with its lines,
  readable with `PRESCRIPTIONS_READ`.

**Allergy warning (a text match, not a drug-class check).** Issuing, and `POST .../prescriptions/check` (which saves nothing), compare
each medicine name with the allergies of the patient's medical interview (D80): the allergy's free note (whole and split at commas,
slashes, semicolons, plus signs) and the one substance an allergy class itself names (penicillin, sulfa, iodine, latex, codeine), after
folding case, diacritics, and digits. A medicine matches when its name contains such a term or such a term contains the whole name; names
and terms under three letters never match. An allergy ticked on the checklist of an older history is matched by its class's substance.
The answer lists `warnings` (the line index and the allergy). A warning never blocks the issue: the doctor decides. It names an allergy
only, never HIV, syphilis, or hepatitis (D80), and a caller without `MEDICAL_READ` receives the line index alone. Limits the screens must
state: **a missing warning proves nothing** (amoxicillin is not found for a penicillin allergy unless the note says so), and a drug-class
dictionary is medical content that needs the two dentists' review and is not built.

**App screens (prototype on demo data; not yet reviewed by the owner, D53/D59).** A tab «الوصفات» in the patient record, visible with
`PRESCRIPTIONS_READ`; issuing, cancelling, and the medicine suggestions and check need `PRESCRIPTIONS_WRITE` (the server decides; hiding is
not protection). Newest first, twenty at a time, each card with «وصفة رقم N», date and 12-hour time, the medicine count and first names, a
status mark, and an allergy-warning mark. The detail (a sheet on phones, a dialog on wide windows) shows the lines in the doctor's words, the
note, who issued it only when the caller may read the staff list (the data carries ids, no names), the cancellation with its reason, and
«إلغاء الوصفة» with a required reason and the warning that it cannot be undone. The new-prescription form (a page on phones, a dialog on wide
windows) takes up to 20 medicines, each one field that searches the clinic's own names and accepts a new one (D69); dose, frequency,
duration, and note are free text with no default; a general note; an optional link to one of the latest visits. The allergy check runs when a
line is finished and again at the review, shows an amber panel that names the allergy only when the answer carries it and always says it is a
text match and that no warning proves nothing, and never blocks: issuing with a warning needs the doctor's explicit confirmation. The review
states that an issued prescription cannot be edited. The `Idempotency-Key` is chosen once when the form opens and reused by every retry, and an
uncertain result says the retry is safe. The demo store follows the server's rules (per-clinic numbering, idempotent issue, text match).
**Not added:** the voice-assistant action for prescriptions (a follow-up, D21); the new permissions in the staff screen's grant list.

**Not built.** The owner-approved screens; the clinic header and the document layout (C6, C5 settings); a bundled or reviewed drug list; any drug-class
or interaction check; dosing advice; print, PDF, link, and WhatsApp; an issue time chosen by the device (the server's clock is used, so a
prescription issued offline carries the time it reaches the server).
**Verification.** The app tests (`mobile/test/prescriptions_test.dart`: contract against `openapi.yaml`, demo store, list, detail, cancel, form, layout in both themes) are written and have **not been run** either. The server tests (`PrescriptionIntegrationTest`, `PrescriptionMigrationIntegrationTest`, `AllergyCheckTest`, and the new rows of
the staff matrix, the licence test, and the contract) are written and compile; they have **not been run** (the owner's rule: tests run on GitHub only).

## C5: invoices (proposal)
An invoice groups charges of a patient, gets the next number of its clinic without gaps (a counter row locked in the same
transaction), and is never edited: a correction is a cancellation and a new invoice, as the ledger does with reversals. Currency
follows the charges (SYP or USD). Payments stay in the ledger and an invoice shows its paid and remaining amounts.

## C6 and C7: links (proposal, unchanged from D50 and D51)
Documents are pages behind a secret link; WhatsApp sends the link, a QR code opens it, and the browser prints or saves a PDF. The
doctor can revoke a link. The patient link shows only the treatment plan, appointments, and payments, behind an unguessable link and a
verification question (the last four phone digits or the birth year), revocable. Public pages never show the medical history, notes,
or files (AGENTS.md). Rate limits and no-index headers apply.

## D: the doctor's dashboard (chosen cards)
1. **Today:** the appointments of the day by status and the next patient, with a one-tap open of the record.
2. **Money** (only for accounts with `FINANCE_READ`, so never for a secretary, D33): income of the day, the week, and the month by currency;
   the amount due across patients with the largest balances.
3. **Work:** the most performed procedures of the period, and the pending treatment plans (after C3).
Not chosen: new patients and attendance comparison. The period is a day, a week, or a month, with an own range calendar later.
The server computes every figure; the screen shows only what the account may read.

## Unresolved
1. The tooth states and their needs-treatment flags, and the dental diagnosis questions: the two dentists.
2. Whether a visit procedure may update a tooth state automatically or only after a tap.
3. The shareable medical record: postponed; what it contains and who receives it is still open.
4. The prescription medicine list: a bundled list or a clinic-grown one; the owner's choice later.
5. Invoice layout and the clinic header (name, address, phone, logo): clinic settings of Phase 5.
