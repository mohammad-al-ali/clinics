# Staff accounts and permissions

Status: specification for increment 1.1 of the [roadmap](ROADMAP.md), written on
2026-12-01 and revised the same day when the owner replaced the owner/doctor/assistant
roles with a doctor and a secretary (D55). The mechanism follows confirmed decisions
(D33, D46, D48, D55). The secretary's starting permissions are a proposal until the
owner confirms them (DECISIONS, pending 13). The server side is built; see
[Implemented](#implemented).

## What is confirmed
- A clinic belongs to a doctor, who holds every permission in it. There is no
  separate "owner" role (D55).
- The doctor has a secretary on a separate account, possibly more than one later (D33, D55).
- The doctor sets what a secretary may do, per person, finance included (D46 feature 5, D55).
- A staff member without the finance permission never receives financial data:
  not in patient records, statistics, or assistant answers (D33).
- Later, one doctor may run more than one clinic (D55). That is not built now, and
  nothing is built for several secretaries; the schema must not block either.
  Several doctors in one clinic moved after the first sale, and percentage shares
  are cancelled (D56).
- Every record operation is authorised on the server (AGENTS).

## Model
- **Account**: a person who signs in. The former `doctors` table is `accounts`;
  existing ids and password hashes stayed, so every stored actor id remains valid.
- **Membership**: links one account to one clinic with a role, an optional job
  title (free text, for example «ممرضة»), whether the person treats patients, and
  a status (active or disabled). Memberships are unique per clinic and account,
  never per account alone.
- **Roles**: `DOCTOR` and `SECRETARY`. A role only chooses the starting permissions.
- **The clinic's doctor** is the account in `clinics.doctor_id`. That doctor holds
  every permission implicitly, stores none, and cannot lose one or be disabled.
  `clinics.doctor_id` is no longer unique, so the same doctor can have a second
  clinic later. Further doctors of a clinic would be `DOCTOR` members with stored
  permissions; no behaviour exists for them yet, and only a secretary can be added.
- **Secretaries**: the internal service that adds a secretary does not cap their
  number. Unresolved: whether increment 1.2 limits a clinic to one until the owner
  wants more.
- **Permissions**: a fixed catalogue defined in code. Each membership stores the
  keys it holds. There are no clinic-defined roles.
- **One clinic per caller, for now.** The server resolves exactly one clinic from
  the signed-in account. An account that holds more than one active membership is
  refused (it cannot sign in, and its open sessions stop) rather than placed in one
  of them: until the caller can choose a clinic, guessing could write one clinic's
  records into another. The feature that lets a doctor run several clinics replaces
  this with a choice.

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
| `PRESCRIPTIONS_READ` | Read a patient's prescriptions |
| `PRESCRIPTIONS_WRITE` | Issue and cancel prescriptions, check them against the recorded allergies, and read the clinic's medicine suggestions |
| `FILES_READ` | List and open attachments |
| `FILES_WRITE` | Upload attachments |
| `FINANCE_READ` | See fees, prices, balances, the ledger, and money in statistics |
| `FINANCE_WRITE` | Record payments, charges, and reversals; set the price list (D109) |
| `FINANCE_REFUND` | Hand money back to a patient (D95), and undo a refund. In no template |
| `EXPENSES_READ` | See the clinic's expenses and their totals (D107); income and net need `FINANCE_READ` too. In no template |
| `EXPENSES_WRITE` | Record expenses and manage their categories; correcting or cancelling needs `EXPENSES_READ` too. In no template |
| `STATISTICS_READ` | See counts of appointments, visits, and patients |
| `ASSISTANT_USE` | Use the assistant; its answers still obey the other keys |
| `STAFF_MANAGE` | Add staff and edit their permissions |

Medical alerts shown on appointment cards and patient rows need `MEDICAL_READ`.

No key exists before the feature that uses it.

## Proposed preset (owner to confirm)
The clinic's doctor holds every key. A new secretary starts with:

| Key | SECRETARY |
| --- | --- |
| Patients, appointments (read and write) | yes |
| `MEDICAL_READ`, `VISITS_READ`, `FILES_READ` | yes |
| `MEDICAL_WRITE`, `VISITS_WRITE`, `FILES_WRITE` | no |
| `PRESCRIPTIONS_READ`, `PRESCRIPTIONS_WRITE` | no (the NURSE template holds `PRESCRIPTIONS_READ`; the doctor grants more per person, C4) |
| `FINANCE_READ`, `FINANCE_WRITE`, `FINANCE_REFUND`, `EXPENSES_READ`, `EXPENSES_WRITE` | no |
| `STATISTICS_READ`, `ASSISTANT_USE` | yes |
| `STAFF_MANAGE` | no |

The preset follows D33. The doctor can grant any other key per person: finance, or
`VISITS_WRITE` while whether a secretary records visits stays pending (DECISIONS,
pending 11).

## Rules
- Checks live at the entry of each application service and deny by default. URL
  rules stay as a coarse second layer: each area of the API needs one of that
  area's keys.
- A missing permission answers 403 `ACCESS_DENIED`. Another clinic's record
  still answers 404 to a caller who holds the permission.
- Money never leaves the server for a caller without `FINANCE_READ`: balances, the
  ledger, and the collected totals in statistics are omitted, not zeroed. A visit
  never carries its fee back; the fee is a ledger entry.
- Recording money needs `FINANCE_WRITE`. The entry returned to the writer repeats
  the writer's own request. A reversal copies a stored amount, so it needs
  `FINANCE_READ` as well. A visit saved with a fee needs `FINANCE_WRITE` besides
  `VISITS_WRITE`, and is refused whole without it.
- Booking a new patient creates the patient, so it needs `PATIENTS_WRITE` besides
  `APPOINTMENTS_WRITE`.
- Without `MEDICAL_READ` the alerts are omitted from patient and appointment
  responses. Whether a history was recorded at all (`medicalHistoryRecorded`) and
  whether a visit was recorded that day (`visitRecorded`) stay visible.
- The assistant obeys the caller's keys. An action, a question, or an argument the
  caller may not use is not offered to the model and not listed in the help, and a
  request for it gets the existing "cannot do this" reply (`OUT_OF_SCOPE`) instead
  of a draft. Each action needs the key to save what it prepares plus
  `PATIENTS_READ`; `record_payment` needs `FINANCE_WRITE`; the balance question
  needs `FINANCE_READ`; counts need `STATISTICS_READ`. A visit draft for a caller
  without `FINANCE_WRITE` is prepared without the fee that was said.
- A disabled membership cannot sign in, and its open sessions stop on their next
  request with 401.
- A change of permissions applies on the member's next request, without signing in
  again.
- Nobody changes the clinic's doctor's membership or their own, or hands out a key
  they do not hold.
- Audit entries record the acting account, as they did before. Adding a member,
  changing permissions, and disabling a member are audited.
- `GET /api/auth/me` also returns the caller's role, job title, and permission
  keys, so the client can hide what the caller cannot do. Hiding is for clarity
  only; the server decides.

## Out of this increment
- Screens for adding staff and editing permissions. The endpoints exist since 1.2;
  see [Implemented](#implemented).
- Further doctors in a clinic and treating-doctor attribution (1.3, after the first sale, D56).
- A doctor with several clinics, and choosing between them.
- Branches: no table yet; added when a branch feature is built.
- Closing public registration, subscriptions, and super admins (1.4, 1.5).
  Registration keeps creating a clinic with its doctor.

## Acceptance tests
- A matrix over every operation in `backend/openapi.yaml`, run as the doctor, as a
  secretary on the preset, and as the same secretary with finance granted,
  asserting allowed or 403. A new operation that is not listed in the matrix fails
  the test.
- As a secretary: no response contains a fee, balance, ledger row, or collected
  total, including statistics and assistant answers.
- Granting `FINANCE_READ` and `FINANCE_WRITE` to a secretary opens exactly the
  finance fields and operations, and removing them closes them on the next request.
- A database at schema V9 with data migrates, and every existing test passes.
- Removing a permission takes effect on the next request without signing in again.
- Isolation between clinics is unchanged for every kind of caller.
- An account with more than one active membership is refused.

## Implemented
Server side, 2026-12-01 (no screens or staff endpoints; those are 1.2).

- Migrations `V10` (`doctors` becomes `accounts`; `audit_events.actor_doctor_id`
  becomes `actor_account_id`), `V11` (`clinic_memberships`, `membership_permissions`,
  one `DOCTOR` membership per existing clinic), and `V12` (`clinics.doctor_id` no
  longer unique). `clinics.doctor_id` stays: it names the clinic's doctor.
- `ClinicContext` resolves the caller as an `Actor` (clinic, account, role, job
  title, permissions) from the active membership on every request.
- Enforcement in `PatientService`, `MedicalHistoryService`, `AppointmentService`,
  `DentalVisitService`, `AttachmentService`, `LedgerService`, `StatisticsService`,
  `AssistantService`, and `StaffService`; URL rules in `SecurityConfiguration`.
- Verified on 2026-12-01 by `StaffAccessIntegrationTest` and
  `MigrationIntegrationTest` with the rest of the backend suite, on a disposable
  MySQL 8.0 through `backend/scripts/Test-LocalMySql.ps1`: 466 tests, no failures
  (455 before this increment). Four faults planted on purpose (a balance metric
  offered to a secretary, alerts shown without `MEDICAL_READ`, an account with two
  memberships placed in one, a disabled member's session left open) each failed
  the suite and were removed. The assistant was verified with a scripted model
  only; no real model was called with a secretary's permissions.
- Not verified: MySQL 8.4 (the CI service), the Flutter client against the new
  `/api/auth/me` fields, and a secretary using the screens. The client is
  unchanged and still assumes a doctor.

### Increment 1.2: staff endpoints (2026-12-01)
Server side only; the screens come later from approved Figma frames (D53).

- `GET /api/staff`, `POST /api/staff`, `PATCH /api/staff/{id}`, and
  `POST /api/staff/{id}/password`, all needing `STAFF_MANAGE`, which only the clinic's
  doctor holds. The URL rule and `StaffService` both enforce it, so a secretary gets
  403 `ACCESS_DENIED` whatever other keys she holds.
- `STAFF_MANAGE` is never granted: a request that includes it answers 400
  `PERMISSION_NOT_GRANTABLE`, and the service refuses it too. Unknown keys answer 400
  `UNKNOWN_PERMISSION`. The clinic's doctor cannot be edited, disabled, or given a
  password: 409 `CLINIC_DOCTOR_PROTECTED`. A taken email answers 409 `EMAIL_TAKEN`,
  a disabled member's email included. Another clinic's member answers 404.
- Disabling is the removal; nothing is deleted, and re-enabling restores the member
  with the keys stored.
- A new temporary password replaces the hash. Signing in stores a SHA-256 digest of the
  account's password hash in the session (`SessionStamp`), and `ActiveMembershipFilter`
  compares it on every API request, so every session opened with the old password
  answers 401 on its next request. No schema change. Sessions open before this
  increment lack the digest and are asked to sign in again once.
- Audit actions `STAFF_ADDED`, `STAFF_UPDATED`, `STAFF_DISABLED`, `STAFF_ENABLED`, and
  `STAFF_PASSWORD_SET` (these replace the 1.1 `MEMBER_*` names, which no endpoint ever
  wrote) record the acting account and the membership id, written only when something
  changed. `audit_events` has no metadata column, so changed key names are not stored.
- Verified on 2026-12-01 with the whole backend suite on a disposable MySQL 8.0
  through `backend/scripts/Test-LocalMySql.ps1`: 471 tests, no failures (466 before).
  Two faults planted on purpose (the password digest check skipped, `STAFF_MANAGE`
  accepted as grantable) each failed the suite and were removed. Not verified: MySQL
  8.4 and any screen.
- Unresolved: whether a clinic is limited to one secretary for now (still not capped).
  No self-service password change existed yet, so the doctor reset a lost or temporary
  password (a person can now change their own: see increment 1.4).

### D60: sign-in by phone, PINs, and permission templates (2026-12-02)
Update 2026-12-03 (D63): the doctor's `name` is required at `POST /api/auth/register` (1 to 80 characters after trimming; missing or blank: 400 `VALIDATION_FAILED`). This replaces "Registration takes an optional `name`" and the phone-only fallback notes below; the email local part and phone fallbacks remain only for accounts created earlier without a name.

Server side only; the Flutter client has not been changed. Details of the decision are in DECISIONS (D60).

- Migration `V14`: `accounts.display_name` and `accounts.phone` (unique), `accounts.email` optional (an account
  needs an email or a phone). Existing accounts keep their email and get no phone and no name.
- `PhoneNumbers` normalises Syrian mobile numbers to `+9639XXXXXXXX` (400 `INVALID_PHONE` otherwise). The sign-in form
  takes `identifier` (a phone, or an email when it contains an at sign); `email` still works. The session names the
  account id, and `ClinicContext`, `SessionStamp`, and the membership filter all look the account up by it. The sign-in
  lock keys by the normalised identifier.
- A secretary's password is an eight-digit PIN (`PinPolicy`; 400 `WEAK_PASSWORD`, `PIN_FORMAT` or `PIN_OBVIOUS`), checked by
  the role of the account whose password is set. Doctors keep the 12-character policy. The lock is unchanged and is
  what makes the PIN acceptable online (see the backend README).
- `POST /api/staff` takes `name`, `phone`, `pin`, and optional `template`, `permissions`, `jobTitle`; 409 `PHONE_TAKEN`.
  `POST /api/staff/{id}/password` takes `pin`. `PATCH /api/staff/{id}` may change `name`. The staff list and the audit
  trail show name, phone, and email (`actorName`, `actorPhone`, `actorEmail`). A doctor without a display name is shown
  by the local part of her email. Registration takes an optional `name`.
- `PermissionTemplate` (`SECRETARY`, `NURSE`, `ACCOUNTANT`) is the only definition of the templates, and `Role.SECRETARY`'s
  preset is the same object as the `SECRETARY` template. `GET /api/staff/templates` needs `STAFF_MANAGE`. `STAFF_MANAGE` is in none.
- Verified on 2026-12-02 with the whole backend suite on a disposable MySQL 8.0 through
  `backend/scripts/Test-LocalMySql.ps1`: 619 tests, no failures. No fault was planted on purpose this time.
- Not verified: MySQL 8.4 and any screen. An account created before D60 with an email and a long password keeps
  working, and must choose a PIN when she next changes her password.

### Implemented (D61): the doctor's eight-digit PIN (2026-12-03)
Server side only; the Flutter client and the CI browser script have not been changed. Details of the decision are in
DECISIONS (D61). This replaces "Doctors keep the 12-character policy" in the D60 note above and the doctor's
password rule in the increment 1.4 note below.

- One policy for every clinic account: `PinPolicy` (exactly eight digits after reading Arabic-Indic and Persian digits
  as Western ones; one repeated digit, plain runs, and the last eight digits of the account's own phone are refused)
  applies at registration, when a person changes their own password, and on the staff paths. Nothing chooses a policy
  by role any more. `PasswordPolicy` is called by no clinic route and is kept, with its unit test, for the super-admin
  accounts of increment 1.5.
- `POST /api/auth/register` takes `email`, `phone`, or both (neither: 400 `VALIDATION_FAILED`; 400 `INVALID_PHONE`;
  409 `PHONE_TAKEN`; a taken email stays 409 `DATA_CONFLICT`). The field `password` keeps its name and holds the PIN. The
  answer carries `email` and `phone`, each null when not sent. The doctor signs in by either.
- A PIN of the wrong shape answers 400 `WEAK_PASSWORD` with reason `PIN_FORMAT` on every entry point: registration,
  `POST /api/auth/password`, `POST /api/staff`, and `POST /api/staff/{id}/password`. Only a missing password or one over
  72 characters is `VALIDATION_FAILED`. In `POST /api/auth/password` the current password is still checked first, so a
  wrong current password answers `INVALID_CURRENT_PASSWORD` whatever the new one is.
- Existing accounts are not migrated. A doctor with a long password from before D61 keeps signing in, because sign-in
  only compares the stored hash, and must choose a PIN at the next change. The sign-in lock is unchanged.
- A doctor who registers by phone with no email and no name is shown by her phone in the staff list and the audit
  trail (`name`, `actorName`), where the local part of the email was the only fallback before.
- Recorded risk, as in D61 and the backend README: the doctor's account now has the same weaker secret while holding
  every permission; the lock is the online protection, and a leaked database would let eight-digit PINs be recovered
  far faster than long passwords.
- Verified on 2026-12-03 with the whole backend suite on a disposable MySQL 8.0 through
  `backend/scripts/Test-LocalMySql.ps1`: 625 tests, no failures (619 before). Two faults planted on purpose (the phone
  not passed to the PIN check at creation, the PIN check skipped at a password change) failed three of the five new
  tests and were removed.
- Not verified: MySQL 8.4 and any screen. The Flutter sign-up form still demands 12 characters and
  `scripts/test_connected_browser.py` registers with a long password, so the CI `connected_browser` job is expected to
  fail until both follow.

### Increment 1.4: security hardening (2026-12-02)
Server side only. Nothing in the permission catalogue changed.

- **Sign-in throttling**, durable in `login_throttle` (migration `V13`, which also adds the audit read index):
  5 failures for one email (SHA-256 of the lower-cased email, whether or not the account exists) or 30 for one
  client address inside 15 minutes lock that key for 15 minutes. A locked key answers 429 `TOO_MANY_ATTEMPTS` with
  `Retry-After` before any password is checked; an unknown email is counted and answered like a wrong password.
  A successful sign-in clears the email key. The limits are `clinics.security.*` properties.
- **`POST /api/auth/password`**: any signed-in person, no permission. A wrong current password is a failure in the
  same counters (400 `INVALID_CURRENT_PASSWORD`). The other sessions of the account end on their next request through
  `SessionStamp`; the calling session is stamped again and keeps working. Audited as `PASSWORD_CHANGED`.
- **Password policy** (`PasswordPolicy`): 12 to 72 bytes, not the email or its local part, not on a built-in list of
  133 common passwords or one repeated character, at registration, staff creation, the doctor's reset, and the
  change. 400 `WEAK_PASSWORD` with a generic `reason` (`TOO_SHORT`, `TOO_COMMON`, `SAME_AS_EMAIL`). A request whose
  password is under 12 characters is still refused by the request validation as `VALIDATION_FAILED`, as before, so
  `TOO_SHORT` is only seen by code that calls the services directly.
- **Registration closed** unless `clinics.registration.enabled` is true: 403 `REGISTRATION_CLOSED`, ahead of the CSRF
  check. The CI `connected_browser` job and the local assistant script turn it on. `GET /api/auth/csrf` stays open.
- **Headers** (CSP from a property, nosniff, no-referrer, permissions policy, frame options, HSTS on secure requests)
  and **proxy awareness** (`server.forward-headers-strategy: framework`; the application must be reachable through the
  proxy only).
- **Audit**: `LOGIN`, `LOGOUT`, `PATIENT_CREATED`, `APPOINTMENT_BOOKED`, `VISIT_RECORDED`, `ATTACHMENT_UPLOADED`,
  `ATTACHMENT_DOWNLOADED`, `PATIENT_VIEWED` (one patient, and the medical history), `PASSWORD_CHANGED`. Each is written
  in the transaction of its action where there is one, with the record's id and no patient data. The assistant's
  read-only patient lookup writes nothing. `GET /api/audit?limit=&before=` needs `STAFF_MANAGE` and stays in the
  caller's clinic. A search is not audited.
- **`GET /api/health`** and graceful shutdown (20 s); `DB_POOL_MAX` sets the pool size (default 10).
- Not built: durable sessions (they remain in memory), email-based password reset (no email sender).
- Verified on 2026-12-02 with the whole backend suite on a disposable MySQL 8.0 through
  `backend/scripts/Test-LocalMySql.ps1`: 518 tests, no failures (471 before). Two faults planted on purpose (the lock
  check skipped in the sign-in filter, the medical-history read left unaudited) each failed the suite and were removed.
  Not verified: MySQL 8.4 (the CI service), the Content-Security-Policy against the real Flutter bundle, a real
  reverse proxy, and a real server restart for the durable counters.
