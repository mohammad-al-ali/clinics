# Dental record direction

Updated: 2026-11-06. Local, synthetic-data development scope.

## Scope and numbering
The owner confirmed children's teeth and requested the numbering used in Syria.
Support primary and permanent tooth identifiers in the same patient record, so
mixed dentition does not require a different patient model.

Working engineering selection: two-digit FDI notation. Manara University, Syria,
teaches FDI in its pediatric dentistry material, pages 34-38 (PDF indices 33-37),
including primary/permanent quadrants and separate-digit pronunciation. The
lecture also teaches Universal and Palmer; it does not establish a mandatory
Syrian national notation or a nationwide usage ranking. Do not claim otherwise.

Source reviewed 2026-11-05:
[Manara University: pediatric dentistry / teeth numbering](https://www.manara.edu.sy/downloads/files/1667221018_1.pdf).

## Identifier rules
- Permanent codes: 11-18, 21-28, 31-38, 41-48 (32 standard positions).
- Primary codes: 51-55, 61-65, 71-75, 81-85 (20 standard positions).
- Store/return the canonical tooth code as a two-character string; validate allowed quadrant/position combinations, not a continuous numeric range.
- Quadrants are from the patient's perspective: upper right, upper left, lower left, lower right. Permanent quadrants are 1/2/3/4; primary are 5/6/7/8.
- The clinical diagram's left/right orientation must remain anatomically correct when the surrounding UI is RTL.
- A valid position code does not assert that a tooth is present or erupted. Do not infer actual dentition from patient age or mark all standard positions present.
- Retain historical primary/permanent references. Do not overwrite a primary tooth's history when a permanent tooth erupts.
- Future voice input should support explicit separate digits and disambiguation. Do not guess the numbering system from an ambiguous spoken number.

Examples: 11 is the permanent upper-right central incisor; 46 the permanent
lower-right first molar; 51 the primary upper-right central incisor; 84 the
primary lower-right first molar. They are identifiers, not procedure instructions.

## First clinical slice
- Register a completed visit for an existing patient with an explicit date/time
  including an offset. Require notes, performed procedures, or both. Each
  procedure has a description and may reference one FDI tooth. A general
  consultation can omit the tooth.
- Show paged history in descending visit time order, using visit ID to break
  ties. Preserve the order of procedures entered within a visit.
- Require a doctor session and enforce clinic ownership on the server. Writes
  require CSRF. Save the visit and all procedures in one transaction.
- This local slice is append-only: there is no edit, delete, or correction API.
  Before real-data use, agree how amendments are made and who can make them
  while preserving the original and recording the author and time.
- Appointments, medical alerts, treatment plans, and billing are separate
  workflows. This slice has no automatic appointment or treatment changes.
- A POST creates a new visit each time. Clients must avoid automatic retries
  after an ambiguous result and check history before trying again.

See the [HTTP contract](../backend/openapi.yaml) for field and paging limits.

## Visit screen (D29)
The app records visits from the patient record: procedure chips with a tooth
picker, notes, and a date and time that default to now. The picker draws the
quadrants as the dentist faces the patient, so quadrant 1 (or 5) is at the top
left in RTL too. Visits are append-only; the form confirms before saving and
locks after an uncertain failure so a retry cannot record a second visit.

## Verification

On 2026-11-06, Maven verify passed using the backend's isolated MySQL helper.
Flyway applied V1–V3 and the executable JAR was built. The 19 passing tests
include mixed dentition and toothless procedures, Arabic text round trips,
chronological pagination, validation, doctor role and CSRF, clinic isolation,
and a local OpenAPI parse/reference check.
