# Clinics backend

Spring Boot 3.5.16, Java 21 bytecode, Maven, MySQL (8.0.16+ constraints; 8.4 for
the development Compose service), Flyway, Spring Security sessions, and Spring
JDBC. Package by business capability: identity, patients, appointments, shared.

This first slice manages accounts, minimal patient records, and arrival bookings.
Verification on 2026-11-04: all 14 tests passed on MySQL 8.0.46, including a real
HTTP cookie/CSRF booking journey; Maven verify produced the executable JAR.
It does not implement clinical records/treatment, billing, voice, staff, or
multi-clinic access. It is for local synthetic-data development, not an
internet-facing clinical release.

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
mvn spring-boot:run
```

DB_PASSWORD is required. The app binds to 127.0.0.1 by default. Keep secure session
cookies enabled and use trusted HTTPS for any deployed/browser pilot. Deploy the
client and API under the same origin or specify and test a deliberate CORS/session
configuration; there is no permissive CORS policy. Sessions currently live in
one server's memory; restarting logs users out. Database records remain persisted.

## HTTP contract
[openapi.yaml](openapi.yaml) is the authoritative checked-in API contract. Import
it into Postman for exploration. No Postman workspace publication is needed.

1. GET /api/auth/csrf, keep cookies, and capture token/headerName.
2. POST /api/auth/register JSON with email, password, clinicName, timezone.
3. POST /api/auth/login with form-encoded email/password and CSRF header.
4. Fetch a fresh CSRF token after login, then send it on all write requests.
5. GET /api/auth/me for current clinic; POST /api/auth/logout to end the session.

Patient routes support creation, single-record reads, and paged substring search.
Names/phones are trimmed, and phone is required but not unique. Shared family
numbers and duplicate names are allowed. No automatic merge/normalization occurs.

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

The helper disables unrelated MySQL option files, stops only the process it
starts, restores temporary environment variables, and retains ignored diagnostics
under ../.local. Maven cache is under ../.tools/m2. No existing server data is used.
Compose is an optional development path; its startup is not validated by the helper.

Tests exercise real MySQL migrations, HTTP authentication/CSRF, isolation,
arrival-date conversion, retry concurrency, stale writes, and transaction rollback.
ContractTest parses the OpenAPI document and checks local references; it is not a
complete OpenAPI schema linter. See [verification record](../docs/BACKEND_MILESTONE.md) for actual outcomes.

## Before a real-data deployment
Account verification/recovery, login/registration abuse controls, audit trails,
operational monitoring, backup/restore, deployment cost/expiry review, and data
handling arrangements still need implementation/validation. Cloud deployment
and production readiness are not claimed by this local milestone.
