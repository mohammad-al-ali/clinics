# Clinics backend

Spring Boot 4.2.0 (Spring Framework 7.1, Spring Security 7.2), Java 21 bytecode,
Maven, MySQL (8.0.16+ constraints; 8.4 for the development Compose service),
Flyway, Spring Security sessions, and Spring JDBC. JSON uses Jackson 3
(`tools.jackson`); Jackson 2 is not on the classpath. Packages follow business
capabilities: identity, patients, appointments, attachments, and dental visits,
with shared infrastructure. Upgrade details: [Spring Boot 4.2 upgrade](../docs/BACKEND_MILESTONE.md#spring-boot-42-upgrade).

The backend manages accounts, minimal patient records, arrival bookings, patient
attachments, and completed dental visits. It also interprets voice-assistant
requests into drafts without writing any data. A clinic's doctor holds every
permission; staff permissions are checked on the server ([staff access](../docs/STAFF_ACCESS.md)),
and the doctor adds and manages staff through `/api/staff`. Treatment plans, invoices, and
multi-clinic access are pending. Use this build for local synthetic-data development.

## Runtime and database
Use a supported JDK 21 or 25 and Maven 3.6.3+. Set JAVA_HOME if Java is not in PATH.
Use a dedicated database; Flyway creates its schema. Never point tests at an
existing application database. No embedded H2 substitution is used.

Optional database with Docker Compose (requires Docker): copy .env.example to
.env, replace both passwords, then run `docker compose up -d` from backend.
An installed MySQL server with a separate clinics database/user is also supported.
The development database is only exposed on loopback.

PowerShell application configuration:

```powershell
$env:DB_URL = 'jdbc:mysql://127.0.0.1:3306/clinics?connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true'
$env:DB_USERNAME = 'clinics'
# Set DB_PASSWORD securely in your local shell; do not paste it into source files.
$env:SESSION_COOKIE_SECURE = 'false' # Loopback HTTP development only.
$env:CLINICS_REGISTRATION_ENABLED = 'true' # Only to sign up a clinic locally; see Security below.
mvn spring-boot:run
```

DB_PASSWORD is required. The app binds to 127.0.0.1 by default. Keep secure session
cookies enabled and use trusted HTTPS for any deployed/browser pilot. Deploy the
client and API under the same origin or specify and test a deliberate CORS/session
configuration; there is no permissive CORS policy. Sessions currently live in
one server's memory; restarting logs users out. Database records remain persisted.

For a combined local browser test, serve the connected Flutter build through
`spring.web.resources.static-locations` as described in [client setup](../mobile/README.md).
Explicit client asset GET paths are public; `/api` authorization is unchanged.
The CI `connected_browser` job uses a disposable MySQL 8.4 service and this exact
same-origin setup. It does not deploy infrastructure or authorize real data.

## HTTP contract
[openapi.yaml](openapi.yaml) is the authoritative checked-in API contract. Import
it into Postman for exploration. No Postman workspace publication is needed.

1. GET /api/auth/csrf, keep cookies, and capture token/headerName.
2. POST /api/auth/register JSON with email and/or phone (at least one), password (the doctor's eight-digit PIN),
   clinicName, timezone, and name (the doctor's, required). It answers 403 `REGISTRATION_CLOSED` unless the server was started
   with `CLINICS_REGISTRATION_ENABLED=true`.
3. POST /api/auth/login with form-encoded identifier/password and CSRF header. The identifier is a phone
   (a Syrian mobile number in any spelling: `0944000101`, `944000101`, `+963944000101`, `00963944000101`,
   with spaces or dashes, in Western, Arabic-Indic, or Persian digits) or an email. The old `email` field still
   works and means the same.
4. Fetch a fresh CSRF token after login, then send it on all write requests.
5. GET /api/auth/me for current clinic; POST /api/auth/logout to end the session.

Patient routes support creation, single-record reads, and paged substring search.
Names/phones are trimmed, and phone is required but not unique. Shared family
numbers and duplicate names are allowed. No automatic merge/normalization occurs.
PUT /api/patients/{id} updates the name and phone using the last-read version.
It requires `PATIENTS_WRITE` and CSRF. A stale version returns 409; the client
should reload and review the latest values. The update and its audit event
commit together; the audit row contains metadata only.

Appointment creation requires a UUID Idempotency-Key and exactly one of patientId
or newPatient. Reuse the same key/body after a timeout; never create a fresh key
just to retry. A replay returns the same booking's current state, even if it was
later rescheduled/cancelled. A changed body under an old key returns 409.

Example booking body (synthetic only):

```json
{
  "newPatient": {"name": "مريض تجريبي", "phone": "+9640000000000"},
  "arrivalAt": "2026-11-10T10:00:00+03:00"
}
```

These are arrival times: there is no duration or overlap rejection. Equal arrival
times are allowed. GET /api/appointments?date=2026-11-10 uses the clinic's IANA
timezone, not the server timezone. Without date, it uses clinic-local today.
The client supplies an explicit offset on writes; output timestamps are UTC.
Writes use microsecond precision and support years 1001 through 9998.

Reschedule with PUT /api/appointments/{id}/schedule, or mark arrival/cancellation
with PATCH /api/appointments/{id}/status. Both require the last-read version.
Only BOOKED records can change in this slice; ARRIVED/CANCELLED are terminal.
Cancelling never deletes the patient. The per-clinic MySQL row lock coordinates
booking retries and changes; database foreign keys also prevent cross-clinic
patient references. Cross-clinic record access returns the same 404 as missing IDs.

POST /api/patients/{id}/visits records a completed visit with an offset timestamp,
notes and/or performed procedures. Each procedure can optionally reference one
permanent or primary FDI tooth. GET on the same path lists visits newest first by
visit time. They require `VISITS_READ` and `VISITS_WRITE` in the same clinic; POST also requires CSRF.
There is no automatic POST retry, amendment, or delete in this slice. See
[dental visit rules](../docs/DENTAL_RECORDS.md) before extending it.

Prescriptions (C4, [clinical file](../docs/CLINICAL_FILE.md)):
`POST /api/patients/{id}/prescriptions` (a UUID `Idempotency-Key` is its id) issues one, numbered per clinic without gaps;
`GET` lists a patient's, `GET .../{prescriptionId}` reads one, `POST .../{prescriptionId}/cancel` cancels with a required reason,
`POST .../prescriptions/check` previews the allergy warnings, and `GET /api/prescriptions/medicines?q=` suggests the clinic's own
medicine names. They need `PRESCRIPTIONS_READ` or `PRESCRIPTIONS_WRITE`. The allergy warning is a text match against the recorded
allergies, never blocks, and is not a drug-class check. A prescription is never edited or deleted.

GET /api/statistics/activity?from=2025-04-01&to=2025-04-30 returns the
authenticated doctor's appointment counts by current status and completed visit
count. Both dates are inclusive in the clinic timezone. The maximum range is
93 days. Visit counts and appointment counts are independent.

## Voice assistant
`/api/assistant/drafts` (text) and `/api/assistant/drafts/audio` (16-bit mono WAV,
15 seconds at most) return a draft for an existing screen; they never write data,
store the request, or log its content. `GET /api/assistant/capabilities` reports
whether the assistant is available. Both POST routes require `ASSISTANT_USE` and
CSRF. Details, privacy, and limits: [Voice assistant](../docs/AI_ASSISTANT.md).

The assistant is off unless the environment enables it. Use fictional data only:
free provider tiers may use inputs to improve products.

```powershell
$env:ASSISTANT_ENABLED = 'true'
# Create a key in Google AI Studio yourself and set it only in this shell.
$env:ASSISTANT_API_KEY = '<your key>'
# Optional: ASSISTANT_BASE_URL, ASSISTANT_MODEL (default gemini-3.5-flash-lite),
# ASSISTANT_AUDIO_INPUT, ASSISTANT_TOOL_CHOICE, ASSISTANT_TIMEOUT,
# ASSISTANT_MAX_COMPLETION_TOKENS (default 600).
```

To try the assistant in a browser on this Windows computer, run:

```powershell
powershell -ExecutionPolicy Bypass -File backend\scripts\Start-LocalAssistant.ps1
```

The script:
- asks for the Gemini key without showing or saving it, and checks it with one call;
- starts a private MySQL with its data in `.local\assistant-try`, without touching the installed service;
- builds what is missing;
- serves the app at `http://127.0.0.1:8080` and opens the browser.

Ctrl+C stops everything.

Measure a real model on the fictional cases (excluded from normal and CI runs):

```powershell
$env:ASSISTANT_EVAL = 'true'
mvn -Pmodel-eval test   # report: target/assistant-eval/report.json
```

## Verification
`mvn verify` requires an isolated MySQL database whose name starts with
clinics_test_. Provide DB_URL/DB_USERNAME/DB_PASSWORD. Tests deliberately fail
before cleanup if the database name is not a test name.

For Windows with an installed MySQL binary, this helper creates a disposable
server on loopback port 33079, random credentials, and a fresh test database:

```powershell
.\scripts\Test-LocalMySql.ps1
# If Maven is not in PATH:
.\scripts\Test-LocalMySql.ps1 -MavenCommand 'D:\Buffer\apache-maven-3.9.11\bin\mvn.cmd'
```

With JDK 25, Maven prints a `sun.misc.Unsafe` warning to stderr. When the helper's
output is captured (for example by an automation tool), Windows PowerShell 5.1
treats that line as an error and stops. Set
`$env:MAVEN_OPTS = '--sun-misc-unsafe-memory-access=allow'` before running it.
The test JVM also writes Mockito and Java agent warnings to stderr, so capturing
with `*>` in the same PowerShell session still stops the helper. Keep MAVEN_OPTS
set and redirect at the process level instead, for example from Git Bash in backend:
`powershell.exe -NoProfile -ExecutionPolicy Bypass -File scripts/Test-LocalMySql.ps1 > verify.log 2>&1`.

The helper disables unrelated MySQL option files, stops only the process it
starts, restores temporary environment variables, and retains ignored diagnostics
under ../.local. Maven cache is under ../.tools/m2. No existing server data is used.
Compose is an optional development path; its startup is not validated by the helper.

Tests exercise real MySQL migrations, HTTP authentication/CSRF, isolation,
arrival-date conversion, retry concurrency, stale writes, and transaction rollback.
ContractTest parses the OpenAPI document and checks local references; it is not a
complete OpenAPI schema linter. See [verification record](../docs/BACKEND_MILESTONE.md) for actual outcomes.

## Security (increment 1.4)
- **Registration is open by default (D81).** A doctor registers the clinic and it starts a trial of the length the
  owner set (`PUT /admin/api/settings`); one client address registers at most 10 clinics in 24 hours
  (`CLINICS_REGISTRATION_MAX_PER_ADDRESS`), since nothing verifies a phone or an email yet. The rest of this
  paragraph describes the switch that closes it.
  `POST /api/auth/register` answers 403 `REGISTRATION_CLOSED` before doing any work, until the server is
  started with `clinics.registration.enabled=true` (environment `CLINICS_REGISTRATION_ENABLED=true`). Turn it
  on only for local development and the CI browser job; `GET /api/auth/csrf` stays open either way.
  Locally, in PowerShell: `$env:CLINICS_REGISTRATION_ENABLED = 'true'` before `mvn spring-boot:run`.
- **Sign-in throttling** is durable (table `login_throttle`, so a restart does not reset it). Every failed
  sign-in, and every wrong current password in `POST /api/auth/password`, counts against the SHA-256 of the
  normalised identifier (the lower-cased email, or the phone as `+9639XXXXXXXX`, so every spelling of one number
  is one key; text that is neither is keyed as typed), whether or not an account has it, and, separately,
  against the client address as `request.getRemoteAddr()` reports it. After 5 failures for an identifier, or
  30 for an address, within 15 minutes the key is locked for 15 minutes: 429 `TOO_MANY_ATTEMPTS` with
  `Retry-After`, and the password is not checked. An unknown phone is counted, locked, and answered exactly
  like a known one, so the answer does not reveal whether a phone has an account. A successful sign-in clears
  the identifier's count. The table still names the kind `EMAIL`.
- **The PIN of every clinic account (D60, D61).** The doctor and the staff alike have a permanent PIN of exactly
  eight digits (Arabic-Indic and Persian digits are read as Western ones). A secretary signs in by phone; the
  doctor by email or phone. Eight digits are 100 million combinations and, unlike a long password, are easy to
  learn for someone close to the person. What makes it acceptable online is the lock above: at most 5 guesses
  per identifier per 15 minutes (and 30 per address), so guessing the whole space is not practical.
  Since D61 the doctor's account has this same weaker secret while holding every permission, money and staff
  management included, so a PIN that is seen, learned, or guessed opens the whole clinic. The lock is the
  online protection and does nothing against someone who watches it being typed. If the database leaked,
  eight-digit PINs would be recovered from their hashes far faster than long passwords: the whole space is
  small enough to try offline, where the lock does not apply. The owner accepted this for one sign-in rule
  across roles. Obvious PINs are refused (one digit repeated, plain ascending or descending runs such as
  12345678 or 87654321, and the last eight digits of the account's own phone number when it has one):
  400 `WEAK_PASSWORD` with reason `PIN_FORMAT` or `PIN_OBVIOUS`. The same policy (`PinPolicy`) applies wherever a
  clinic account's password is chosen: registration (`POST /api/auth/register`, field `password`, with an
  `email`, a `phone`, or both; 400 `INVALID_PHONE`, 409 `PHONE_TAKEN`), a person changing their own
  (`POST /api/auth/password`), the doctor creating a secretary, and the doctor setting a new one
  (`POST /api/staff/{id}/password`, body field `pin`).
- **Permission templates** (`SECRETARY`, `NURSE`, `ACCOUNTANT`) are defined once in `PermissionTemplate` and served by
  `GET /api/staff/templates`; `POST /api/staff` takes a `template` id and/or `permissions` (which win). The template
  used is not stored. Properties `clinics.security.max-failures-per-email`,
  `max-failures-per-ip`, `failure-window`, and `lock-duration` change the limits. Rows hold digests only; to
  lift a lock by hand, delete its row.
- **Older long passwords.** Accounts are not migrated: an account created before D61 (a doctor) or before D60
  (a secretary) keeps signing in with the long password it has, because sign-in only compares the stored hash.
  The next time that password is changed, the new one must be a PIN. `POST /api/auth/password` ends the account's
  other sessions, as before. The twelve-character rule (`PasswordPolicy`: 12 to 72 UTF-8 bytes, not the email, not
  on a short built-in list) is called by no clinic route any more; the class is kept for the super-admin accounts
  of increment 1.5. A new password of the wrong shape answers `WEAK_PASSWORD` `PIN_FORMAT`, not `VALIDATION_FAILED`;
  only a missing one, or one over 72 characters, is a malformed request.
- **Headers** on every response: `Content-Security-Policy` (for the Flutter web app served from the same
  origin; replace it without a rebuild with `CLINICS_CONTENT_SECURITY_POLICY`), `X-Content-Type-Options`,
  `Referrer-Policy: no-referrer`, `Permissions-Policy`, and `X-Frame-Options: DENY`. `Strict-Transport-Security`
  is sent only when the request is secure. The policy has not been tried against a real Flutter bundle:
  check the browser console when a new client build is served.
- **Behind a reverse proxy** (`server.forward-headers-strategy: framework`) the scheme, host, secure flag, and
  client address come from `X-Forwarded-*`. This trusts those headers from anyone who can reach the application,
  so it is safe only when the application is reachable through the proxy alone (bind it to loopback or a private
  network) and the proxy replaces any `X-Forwarded-*` header the client sent. Otherwise a client could
  choose its own address and escape the per-address limit.
  **What was checked (L4, `ClientAddressIntegrationTest`, real Tomcat):** `getRemoteAddr()` is the `X-Forwarded-For` value,
  not the proxy's own address, and when the header holds a chain (`a, b`) the application takes the **left** element,
  which is the one a client can choose. So the sign-in and registration address limits are only as good as the
  proxy: in `deploy/pilot` the application publishes no port and shares only the `frontend` network with Caddy, which
  by its documented default replaces `X-Forwarded-For` from an untrusted client with the peer's address; that Caddy
  behaviour was **not run or verified here** (no Docker on this machine). To remove the doubt, set it explicitly in
  the Caddyfile (`reverse_proxy app:8080 { header_up X-Forwarded-For {remote_host} }`), which overwrites whatever
  the client sent. The code is left unchanged on purpose: trusting only the known proxy (Tomcat's remote-ip valve)
  changes how the secure flag and host are read and cannot be tested without the proxy.
- **Paths (L1).** The licence, membership, sign-in-lock and registration filters used to test the raw text of the URI, so
  `/%61pi/patients` (which Tomcat and Spring MVC route as `/api/patients`) skipped all four: a stopped clinic's member read
  patient data, and the sign-in lock did not apply (both shown over real HTTP by `EncodedPathIntegrationTest` before the fix).
  They now decide on the decoded path (`ApiPaths`), and a filter ahead of the security chains answers 400 `INVALID_PATH` to any
  `/api` or `/admin` path with an encoded character. No client needs one: ids are UUIDs and tooth numbers, and search text and
  dates travel in the query string, which stays free to be encoded.
- **Licence enforcement.** An expired clinic (a trial or paid period that ended, or EXPIRED set by the owner) is read-only for
  `expiredReadOnlyDays` after that date (default 30, set at `PUT /admin/api/settings`, 0 blocks at once) and then blocked.
  SUSPENDED and REVOKED are blocked at once. An enforcement the owner set on the clinic itself is kept as it is. A blocked
  clinic reaches only the exact account routes in `LicenseFilter.OPEN` (CSRF token, register, login, logout, `me` for the read and for `PATCH /api/auth/me`, the caller's own name and the doctor's clinic name, activation
  code, password, photo, health, the update policy, and the three legal routes of D103); any other route, `/api/auth/*` included, answers the licence's 403. A read-only clinic is
  refused every POST, the assistant's included, although the assistant writes nothing. `GET /api/auth/me` shows `blocksAt`
  while the clinic is read-only.
- **One person, one trial (L3).** `accounts.email_canonical` (V26, unique) holds the e-mail in canonical form (lower case, `+tag`
  removed on every domain, dots removed on gmail.com and googlemail.com read as gmail.com). Registration is refused with the
  same 409 as the identical address (`DATA_CONFLICT` for an e-mail, `PHONE_TAKEN` for a phone, whose normalised form was
  already unique) when it matches an account of any clinic in any licence state. Sign-in uses the address as typed. The V26
  backfill cannot fail on existing near-duplicates: the oldest account keeps the canonical value, later ones keep NULL and
  still sign in. Nothing verifies a phone or a mailbox, so a different real number or mailbox gets a new trial.
- **Lifting a revocation.** Activating or issuing a code for a REVOKED clinic, and setting a REVOKED clinic to any other status,
  need a second factor proven in the last five minutes, like revoking. Stopping a clinic that had unused activation codes
  records `ACTIVATION_CODE_CANCELLED` in the administrator's audit; a doctor entering a code records `LICENSE_ACTIVATED`
  (target: the payment) in the clinic's audit.
- **Audit trail**: signing in and out, creating and opening a patient (and their medical history), booking, recording
  a visit, uploading and downloading a file, and changing a password are recorded, with the ones from 1.1 to 1.3.
  Events hold the acting account, the record's id, and the time, never patient data or search text. The doctor
  reads them at `GET /api/audit?limit=&before=` (newest first, at most 100). Failed sign-ins are counters, not events.
- **Health and shutdown**: `GET /api/health` (no session) answers `{"status":"UP"}`, or 503 `{"status":"DOWN"}` when
  the database does not answer within 5 seconds. Shutdown is graceful with a 20 second phase timeout. The
  connection pool holds `DB_POOL_MAX` connections (default 10).
- **Sessions are still held in one server's memory**, so a restart signs everyone out; durable sessions need a
  new dependency and are not built.

## Administrator (P3a, P3b)
The owner's own routes live under `/admin/api`, on a separate security chain: a bearer token on every request,
no cookie, no CSRF token. A clinic session never works there, and an administrator token never works on `/api`.
- **First administrator:** start the server once with `CLINICS_ADMIN_USERNAME`, `CLINICS_ADMIN_PASSWORD`, and
  `CLINICS_SECRET_KEY` (base64 of 32 random bytes; it seals the authenticator secrets). Sign in, set up the
  authenticator, then remove the password from the environment. Keep the key: without it nobody can sign in.
- **Sign-in:** `POST /admin/api/auth/login` (password), then `/auth/mfa` (authenticator or recovery code). The
  full token idles out after 15 minutes and ends after 12 hours.
- **No outsider lock-out:** the administrator's username is not a secret and the routes are public on the same host, so the
  throttle counts an administrator's failures per (username, client address) pair, not per username: five failures lock that
  name only for that address, for 15 minutes, and the owner at another address is not affected. A successful second-factor
  sign-in clears that address's pair. The per-address limit (30 failures) still applies to every address. Clinic accounts keep
  one count per identifier across addresses, as before. **Residual risk:** a guesser using many addresses is slowed by the
  per-address limit, the 12-character password policy and the mandatory second factor, not stopped; the owner should read
  `GET /admin/api/audit` for sign-ins he did not make. The wrong-code counter of a token is not a lock vector: a token exists
  only after a correct password. (Tests for this are written and compile; they were not run locally, only GitHub CI runs them.)
- **Inviting a doctor (closed beta):** see "Inviting a doctor (closed beta)" in
  [deploy/pilot/README](../deploy/pilot/README.md); it uses `POST /admin/api/clinics` through `scripts/New-BetaClinic.ps1`.
- **Clinics and licences:** `GET /admin/api/clinics`, `GET /admin/api/clinics/{id}` (with the licence history),
  `POST /admin/api/clinics` (clinic, doctor, first PIN, and a TRIAL or ACTIVE licence in one transaction), and
  `PUT /admin/api/clinics/{id}/license` (activate, extend, trial, suspend, expire, revoke). A change applies to the
  clinic's next request and deletes nothing. Revoking needs `POST /admin/api/auth/step-up` in the last five minutes.
  These routes return who a clinic is and its licence, never patient, appointment, visit, or money records.
- **Settings, plans, activation (D81):** `GET`/`PUT /admin/api/settings` (trial days, support WhatsApp number, and
  `expiredReadOnlyDays`, how long an expired clinic stays read-only before it is blocked; leave it out to keep it);
  `GET`/`POST /admin/api/plans` and `PUT /admin/api/plans/{id}` (name, days, price in SYP or USD);
  `POST /admin/api/clinics/{id}/activation` activates on a plan now and records the amount (the plan's price, or
  the amount sent); `POST /admin/api/clinics/{id}/activation-codes` returns a one-time code for that clinic, valid
  seven days, which the clinic's doctor enters at `POST /api/auth/license/activate`. A renewal before the end adds
  to the days left. Payment itself stays outside the product; `subscription_payment` is the owner's record.
- **Corrections:** `POST /admin/api/clinics/{id}/extension` adds days with no payment;
  `POST /admin/api/payments/{id}/void` takes a mistaken payment out of revenue (the row stays, the licence is not
  changed); a clinic's unused codes are in its details (`codes`, last four characters only) and
  `DELETE /admin/api/clinics/{id}/activation-codes/{codeId}` cancels one; `PUT /admin/api/clinics/{id}/doctor-pin`
  replaces a forgotten PIN; `POST /admin/api/auth/password` and `POST /admin/api/auth/recovery-codes` renew the
  administrator's own. The doctor's PIN, the password, and the recovery codes need a step-up first.
- **Overview and revenue:** `GET /admin/api/dashboard?endingWithinDays=14` (clinics by state, the ones ending soon
  with days left, revenue per currency by Damascus calendar month and by plan) and `GET /admin/api/payments`.
  Each clinic in `GET /admin/api/clinics` carries `daysLeft`.
- **Audit:** `GET /admin/api/audit`; every write above is a row in the hash-chained `admin_audit`.
- **Update policy (B1):** `GET /api/app/policy` (public), the server's own refusal of builds that must update (426
  `UPGRADE_REQUIRED`) and of every caller during maintenance (503 `MAINTENANCE`), and the admin routes `/admin/api/releases` and
  `/admin/api/policy/{app}`. The contract, the rules, the second-factor and dry-run behaviour, and the limit that a request
  without `X-Clinics-Build` cannot be refused are in [RELEASES](../docs/RELEASES.md#update-policy-server-stage-b1-2026-12-20).
  Settings: `clinics.updates.cache-ttl` (30s), `policy-per-minute` (60 per client address), `report-every` (1h).
- **CI registers a release (C3):** `POST /api/app/releases` with `X-Release-Token` adds a release as STAGED only (no cookie or CSRF
  token; 404 unless `CLINICS_RELEASE_TOKEN_SHA256`, the SHA-256 of the token from `scripts/New-ReleaseToken.ps1`, is set; 10 wrong
  tokens and 30 calls a minute per address; 16 KiB body). See
  [RELEASES](../docs/RELEASES.md#registering-a-release-from-ci-stage-c3-2026-12-20-d86-addendum).
- **Terms of use and privacy policy (D103):** two documents, `TERMS` and `PRIVACY` (tables `legal_documents` and
  `legal_acceptances`, V34). The owner publishes at `PUT /admin/api/legal/{terms|privacy}` (body `{"body": "..."}`, 1 to 60000
  characters after trimming); each save is the next numbered version, identical text answers 409 `DATA_CONFLICT`, and the audit
  row (`LEGAL_PUBLISHED`) names the kind and the version, never the text. No second factor is asked, as for the settings.
  `GET /admin/api/legal` and the public `GET /api/app/legal` return the current version of each (`null` when never published).
  `POST /api/auth/register` must name the current versions in `acceptedTerms` and `acceptedPrivacy` for each kind that is
  published (400 `LEGAL_ACCEPTANCE_REQUIRED`); a clinic the owner creates at `POST /admin/api/clinics` asks nothing. Every
  account, staff included, is asked by the app at sign-in: `GET /api/legal/pending` (what this account has not accepted) and
  `POST /api/legal/acceptances` (`{"terms": n, "privacy": n}`; a number that is not the current version answers 409
  `LEGAL_VERSION_STALE` and records nothing). The three `/api` routes are in `LicenseFilter.OPEN`, so a read-only or blocked
  clinic still reaches them; only `GET /api/app/legal` is exempt from the maintenance window and the mandatory-update refusal.
  The server does not refuse other routes to an account with a pending document: the app asks before it lets the person in.
  The public route reads the database on each call and has no rate limit.
- There is no admin application yet (P3c): use the routes directly with synthetic data.

## Before a real-data deployment
Account verification and email-based recovery (there is no email sender), the admin application,
durable sessions, operational monitoring, backup/restore, deployment cost/expiry review, and data
handling arrangements still need implementation/validation. Cloud deployment
and production readiness are not claimed by this local milestone.
