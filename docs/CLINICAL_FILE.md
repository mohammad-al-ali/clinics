# Clinical file: tooth chart, diagnosis, treatment plan, prescriptions, invoices, links, dashboard

Status: **proposal of 2026-12-20; the order is confirmed (D83), the designs are not approved.** C1 is built on the server only (below); nothing else here is built, and no screen exists yet.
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

## C2: diagnosis forms (proposal)
Configurable form templates (D46): a template is a list of fields (choice, multiple choice, number, text, tooth, date) grouped into
sections, with the dental set first: chief complaint, clinical examination, per-tooth diagnosis, radiographic findings, and the plan.
A completed form belongs to a patient and a visit, keeps the template version it used, and can fill the chart and the plan.
The template editor is for the doctor only; a clinic starts from the dental set and edits a copy. The wording of the dental set
needs the two dentists' review.

## C3: the treatment plan (proposal)
A plan is a list of items; each item has a tooth or a general scope, a procedure from the catalogue, a status (proposed, accepted,
in progress, done, declined), an estimate in the clinic's currency, and an order. Recording a visit procedure for the same tooth and
procedure moves the item forward and suggests the matching charge. The plan shows progress and the remaining estimate and feeds the
dashboard's «خطط العلاج المعلّقة».

## C4: prescriptions (proposal)
A prescription holds the medicines (name, dose, frequency, duration, note) for a patient and a visit, from a clinic list that grows as
the doctor types. It warns when a medicine's class matches a recorded allergy of the interview (D80) and never gives dosing advice. It
is a document (C6) with the clinic's header, numbered per clinic, and cancelled rather than deleted.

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
