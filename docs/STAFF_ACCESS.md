# Staff accounts and permissions

Status: specification for increment 1.1 of the [roadmap](ROADMAP.md), written on
2026-12-01. The mechanism follows confirmed decisions (D33, D46, D48). The role
presets are proposals until the owner confirms them (DECISIONS, pending 13).

## What is confirmed
- A clinic has an owner and may add staff on their own accounts (D33, D46).
- The owner sets what each staff member may do (D46, feature 5).
- A staff member without the finance permission never receives financial data:
  not in patient records, statistics, or assistant answers (D33).
- Several doctors per clinic must be possible (D33). Their screens are increment 1.3.
- Every record operation is authorised on the server (AGENTS).

## Model
- **Account**: a person who signs in. Today's `doctors` table becomes `accounts`;
  existing ids and password hashes stay, so every stored actor id remains valid.
- **Membership**: links one account to one clinic with a role, an optional job
  title (free text, for example «سكرتيرة» or «ممرضة»), whether the person treats
  patients, and a status (active or disabled). One active membership per account
  for now; the schema must not prevent several later.
- **Roles**: `OWNER`, `DOCTOR`, `ASSISTANT`. A role only chooses the starting
  permissions. Each clinic has exactly one owner.
- **Permissions**: a fixed catalogue defined in code. Each membership stores the
  keys it holds. The owner holds all of them implicitly and cannot lose them.
  There are no clinic-defined roles.

## Permission catalogue
| Key | Allows |
| --- | --- |
| `PATIENTS_READ` | Search patients and open basic details |
| `PATIENTS_WRITE` | Create and edit patient details |
| `APPOINTMENTS_READ` | See the day list and a patient's appointments |
| `APPOINTMENTS_WRITE` | Book, reschedule, and change status |
| `MEDICAL_READ` | Read the medical history and alerts |
| `MEDICAL_WRITE` | Save the medical history |
| `VISITS_READ` | Read visits and their procedures |
| `VISITS_WRITE` | Record a visit |
| `FILES_READ` | List and open attachments |
| `FILES_WRITE` | Upload attachments |
| `FINANCE_READ` | See fees, balances, the ledger, and money in statistics |
| `FINANCE_WRITE` | Record payments, charges, and reversals |
| `STATISTICS_READ` | See counts of appointments, visits, and patients |
| `ASSISTANT_USE` | Use the assistant; its answers still obey the other keys |
| `STAFF_MANAGE` | Add staff and edit their permissions |

Medical alerts shown on appointment cards and patient rows need `MEDICAL_READ`.

## Proposed presets (owner to confirm)
| Key | DOCTOR | ASSISTANT |
| --- | --- | --- |
| Patients, appointments (read and write) | yes | yes |
| `MEDICAL_READ`, `VISITS_READ`, `FILES_READ` | yes | yes |
| `MEDICAL_WRITE`, `VISITS_WRITE`, `FILES_WRITE` | yes | no |
| `FINANCE_READ`, `FINANCE_WRITE` | no | no |
| `STATISTICS_READ`, `ASSISTANT_USE` | yes | yes |
| `STAFF_MANAGE` | no | no |

The assistant preset follows D33. Whether an assistant records visits stays
pending (DECISIONS, pending 11); the owner can grant `VISITS_WRITE` per person.

## Rules
- Checks live at the entry of each application service and deny by default. URL
  rules stay as a coarse second layer.
- A missing permission answers 403 `ACCESS_DENIED`. Another clinic's record
  still answers 404, as today.
- Money never leaves the server for a caller without `FINANCE_READ`: the visit
  fee, balances, ledger, and the collected totals in statistics are omitted, not
  zeroed. The assistant refuses finance questions and finance actions with its
  existing "cannot do this" reply.
- A disabled membership cannot sign in, and its open sessions stop working.
- Audit entries record the acting account, as they do today.
- `GET /api/auth/me` also returns the caller's role, job title, and permission
  keys, so the client can hide what the caller cannot do. Hiding is for clarity
  only; the server decides.

## Out of this increment
- Screens and endpoints for adding staff and editing permissions (1.2). Until
  then staff exist only through tests.
- Treating-doctor attribution and revenue shares (1.3, 3.1).
- Branches: no table yet; added when a branch feature is built.
- Closing public registration, subscriptions, and super admins (1.4, 1.5).
  Registration keeps creating a clinic with its owner.

## Acceptance tests
- A matrix over every operation in `backend/openapi.yaml`, run as owner, doctor,
  and assistant presets, asserting allowed or 403. A new operation that is not
  listed in the matrix fails the test.
- As an assistant: no response contains a fee, balance, ledger row, or collected
  total, including statistics and assistant answers.
- A database at schema V9 with data migrates, and every existing test passes.
- Removing a permission takes effect on the next request without signing in again.
- Isolation between clinics is unchanged for every role.
