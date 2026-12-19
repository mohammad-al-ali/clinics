# Medical interview and clinical file

Status: **proposal; three answers confirmed on 2026-12-19 (D80).** Built: the server side of increment 1a
(migration V21, `MedicalInterview`, answers, steps, structured medicines and allergies, derived alerts, the
sensitive-condition rule; see `backend/openapi.yaml`). Not built: the personal fields (increment 1b) and every
screen; the app still sends the old shape, which clears the interview fields on save.
It starts from the form the owner pasted on 2026-12-19 and from what the app already has
([PATIENT_RECORD](PATIENT_RECORD.md), D25). Questions that block the build are at the end.

## Goal
The doctor fills in and reads the medical interview with the fewest taps and the least doubt,
on a phone, in Arabic, right to left. A dangerous answer is visible the moment the record opens.

## What the form needs, and what the app has

| Form section | In the app today | Gap |
| --- | --- | --- |
| 1. Personal data | Name, birth date, age (computed), sex, phone, city, occupation | File number, height, weight, treating doctor, interview date |
| 2. General history (6 questions) | Nothing | Yes / no / unknown answers with details |
| 3. Diseases | 36 conditions in ten groups with alert levels | About ten named in the form are missing or merged (see below) |
| 4. Bleeding history | `BLEEDING_DISORDER`, `ANEMIA` | Four separate questions plus a note |
| 5. Current medicines | One free-text field, 500 characters | A list: class, name, dose, frequency |
| 6. Drug allergies | Four allergy conditions and one "other" | Seven classes, plus the kind and severity of the reaction |
| 7. Extra information | `PRIOR_COMPLICATION`, `PREGNANCY`, `BREASTFEEDING` | Radiation exposure at work, contact lenses, other diseases |
| 8. Dental file | Visits with procedures per tooth, notes, attachments (X-rays), ledger | Chief complaint, clinical examination, diagnosis, treatment plan with sessions, prescription, consent with signature |
| 9. Alerts | Three levels, in the header, booking, cards, and list rows | Derive them from the new answers as well |
| 10. Sections | Patients, interview, appointments, attachments, payments, statistics, staff | Tooth chart with diagnosis, prescriptions, stock |

Diseases named in the form with no equivalent today: rheumatic fever, chest pain or shortness of breath,
ankle swelling, hay fever, jaundice, arthritis, peptic ulcer, chronic cough or coughing blood,
skin diseases, syphilis, and tumours as a group. Several overlap an existing condition
(for example `HEART_DISEASE`, `ASTHMA`, `LIVER_DISEASE`) and should be merged, not duplicated.
The wording and the alert level of each need the two dentists' review, as D25 already says.

## The one change that touches the data model
The form says: never set "no" before the interview is filled in.
The app today stores only the ticked conditions, and a save with none ticked means "no known conditions".
That cannot tell "answered no" from "not asked".

Proposal: each question stores one of four answers: **not asked** (the default), **yes**, **no**, **unknown**.
- A record opened before the interview shows "not asked", never "no".
- A "yes" can carry a short detail text, shown only after "yes" is chosen.
- Existing records keep their ticked conditions as "yes"; every other question reads "not asked".
- The existing revision history and audit event stay (they hold no medical content in the audit).

## Proposed screen design (not approved)
- **One topic per step**, seven short steps, a progress line («٣ من ٧»), «السابق» and «التالي» fixed at the bottom.
  The interview can be saved half-way and resumed.
- **Yes / no / unknown** as one three-way control per question, each segment at least 44 px high.
  The details field opens under the question only after "yes".
- **«لا شيء من هذه»** at the top of a step sets every question in that step to "no" in one tap.
  It is a deliberate action, not a default, so the form's rule holds without making the doctor tap 20 times.
- **Diseases** as grouped chips, with the live count «الحالات المحددة: N».
- **Medicines and allergies** as a list: pick the class from the form's list, then type the name, dose, and frequency.
- **Last step: a summary** of positive answers only, with the alert level of each, before saving.
- **In the record:** a red strip at the top for HIGH alerts, amber for CAUTION, icon plus word (never colour alone),
  tapping it opens the answer behind it.
- Age is computed from the birth date and shown, never typed.

## Increments if the owner approves
1. **Interview rework:** answers with the four states, structured medicines and allergies, the personal fields
   (file number, height, weight, treating doctor, interview date). Server first with isolation and alert tests,
   then the screens, prototyped in Flutter with demo data and reviewed in the browser (D59).
2. **Clinical file:** chief complaint, examination, diagnosis, treatment plan with sessions, prescription.
3. **Consent and card:** patient or guardian signature, medical card as PDF.
4. **Stock and supplies:** a separate module; it is not in the roadmap today.

## Constraints that stay
- The server checks the account, role, and clinic on every operation; a secretary never receives financial data (D33).
- Medical answers are shown only to those who hold the medical read permission, as today.
- Patient text goes through the shared application operations, so the assistant and the manual path stay equal.
- No medical content in logs or audit events.

## Confirmed by the owner (2026-12-19, D80)
1. The doctor or the secretary asks the patient. Questions are written as short spoken questions; the patient does not fill the form alone.
2. Four answers per question (not asked, yes, no, unknown) replace "ticked means present".
3. The first increment is the interview rework.

## Still unresolved
1. The exact question list, medicine classes, and alert level of each answer.
2. Which sensitive diseases (for example syphilis, HIV) are listed, and who sees them.
3. The two dentists' review of the wording and the alert levels.
4. The order of increments 2 to 4, after the first.
