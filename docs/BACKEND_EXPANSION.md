# Backend expansion

The owner selected patient edits, clinical amendments with original history,
audit, backup/restore, revocable sharing, statistics, dental chart and treatment
tracking, and document issuance/sharing. All development uses synthetic data.
These are incremental changes in the existing Spring Boot application.

| Increment | Acceptance and dependencies |
| --- | --- |
| Patient profile edits | A doctor updates their patient's name and phone using the latest version. A concurrent stale edit is rejected. The patient ID and linked records stay intact. |
| Audit and clinical amendments | An edit event records actor, time, action, and target without copying names, phones, or notes into the audit log. Clinical corrections are append-only revisions with a reason, author, and timestamp; history keeps the original. Define other auditable actions and retention before real-data use. |
| Clinic statistics | Start with appointment counts by status and completed visit counts over a bounded date range in the clinic timezone. Define the exact scope before adding revenue metrics, which require charges/payments. |
| Dental chart and plan | Define the first tooth states with the pilot dentists. Support primary and permanent FDI teeth, distinguish unassessed from healthy, and keep observed state separate from planned work. A completed item references the corresponding performed procedure. |
| Backup and restore | Verify an isolated MySQL restore from a synthetic backup, including file bytes and relational constraints. Production backup location, encryption, access, retention, and recovery targets require separate decisions and deployment work. |
| Documents and sharing | Issue downloadable PDFs for visit summaries, treatment plans, invoices/receipts, and prescriptions. The doctor downloads each PDF in an authenticated, clinic-scoped session and shares the file manually. No patient account, verification code, public document link, or automatic sending in this flow. |

## PDF delivery order

The owner confirmed all listed document types and manual PDF sharing.
Start with a visit summary using data already available. Follow with a treatment
plan PDF after treatment tracking exists, an invoice/receipt after charges and
payments are defined, and a prescription after its required fields and explicit
doctor review are defined. Preserve the issued version as a snapshot so future
edits do not silently change a previously issued document. Use Arabic shaping,
RTL layout, and an embedded font; verify each document visually with synthetic
data.

An exported PDF cannot be revoked once the doctor shares it. The earlier request
for revocable access would require a separate in-app sharing feature; do not
introduce one for documents under the current manual PDF decision.

## Current implementation and verification

Patient profile edits, audit events for successful edits, and appointment/visit
activity statistics are implemented in the [HTTP contract](../backend/openapi.yaml).
Audit retrieval and other event types are pending. Clinical amendments, a
restore drill, chart state, treatment tracking, and document issuance are not
implemented yet. The next clinical increment is append-only visit amendments.

On 2026-11-06, Maven verify passed against isolated MySQL (21 tests, no failures
or skips). Flyway applied V1–V5. Checks cover cross-clinic and unauthorized edits,
stale writes, audit attribution, booking linkage, and clinic-local statistics.

Do not expose live clinical records, send external messages, or provision AWS
for these local increments. No pilot data may be admitted until sharing and
backup policies and the security checks relevant to that pilot are settled.
