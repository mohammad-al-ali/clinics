# Backend first milestone

Updated: 2026-11-04. Owner requested backend-first implementation; this supersedes
the earlier Flutter-first execution order, not the planned client stack.

## Implemented scope
Spring Boot 3.5.16 with Java 21 bytecode, Maven, MySQL/InnoDB, Flyway, Spring
Security session/CSRF support, and Spring JDBC. Java 25.0.1 and Maven 3.9.11 were
located on the development machine. MySQL 8.0.46 binaries are available; the
optional development Compose service targets MySQL 8.4.

Spring JDBC is an engineering selection instead of the previously proposed JPA:
this small slice uses explicit parameterized queries, transactions, and locking
without exposing persistence objects to clients. It does not introduce a custom
ORM or require a future JPA migration.

The initial modules were identity, patients, appointments, and a small shared
error layer. Follow-up slices added [attachments](ATTACHMENTS.md) and
[completed dental visits](DENTAL_RECORDS.md).
Application services can later be called by confirmed AI tools; no model-specific
code is mixed into the business operations.

## Confirmed booking rule
The owner chose arrival times without a fixed duration/end. Do not reject nearby
or identical arrival times as overlaps. No automatic treatment-duration or
waiting-time calculation is included. Every booking still has an explicit instant
and is listed against the clinic's IANA timezone.

## Engineering defaults for this slice
- Registration creates one doctor and clinic together; it does not log in.
- Email/password login uses Spring Security form processing and server sessions.
- CSRF applies to all writes, including registration/login; clients refresh tokens after login/logout.
- Passwords are hashed with BCrypt. No credentials or hashes are returned.
- Patient name/phone are required; shared numbers and duplicate names are allowed, without auto-merging.
- Search and reads are scoped server-side; foreign resources return 404.
- Booking an existing patient or a new minimal patient is a single transaction.
- Creation requires a UUID retry key. Identical normalized retries return the same record; changed requests conflict.
- Rescheduling/status changes use a record version to reject stale updates.
- Statuses: BOOKED -> ARRIVED or CANCELLED. Reopening/changes to terminal records are deferred.
- Cancellation preserves the patient's record.
- The database also enforces clinic/patient linkage with a composite foreign key.

See [backend setup](../backend/README.md) and the authoritative
[OpenAPI contract](../backend/openapi.yaml) for formats, error codes, and commands.
These defaults can change through deliberate contract/migration changes as the
dentists validate their workflow.

## Initial verification record
Executed on 2026-11-04 with Java 25.0.1, Maven 3.9.11, and an isolated MySQL
8.0.46 process using a fresh randomly named test database. The installed MySQL
service/data was not used. The temporary process was shut down after the run.

Command from backend (PowerShell):

```powershell
.\scripts\Test-LocalMySql.ps1 -MavenCommand 'D:\Buffer\apache-maven-3.9.11\bin\mvn.cmd'
```

Outcome: Maven verify and executable JAR packaging passed. 14 tests ran with
zero failures, errors, or skips: 13 backend integration scenarios and one contract
parse/reference check. Coverage includes real HTTP registration/login/cookies/
CSRF/Arabic booking; session fixation and logout; password hashing; tenant read,
search, booking and update isolation; foreign-key isolation; duplicate/shared
patient names/phones; literal wildcard search; concurrent idempotent booking;
changed-key payload conflicts; clinic-local date boundaries; equal arrival times;
stale rescheduling; terminal status behavior; and atomic patient/booking rollback.

Flyway applied V1 successfully to a fresh MySQL schema. The checked-in OpenAPI
document parsed and all local references resolved. This is not a complete
OpenAPI conformance lint or a Postman collection run. Report files are generated
under backend/target/surefire-reports and are ignored by Git.

Docker Compose/MySQL 8.4, Flutter/iPhone, AWS, production HTTPS, and a live AI
provider have not been exercised. The test helper needed a Windows MySQL
process-ownership correction during development; the final successful run used
the exact executable plus unique data-directory check, not just launcher PID.

## Connected-client verification
On 2026-11-08, local Maven verify and executable JAR packaging passed again with
22 tests (21 integration scenarios and the contract check), zero failures/errors/
skips, on isolated MySQL 8.0.46. The added security check ensures public client
asset paths do not make patient, appointment or current-clinic APIs public.

## Deferred scope
Clinical alerts, visit amendments, treatment plans, patient accounts/payments,
the remaining Flutter clinical/financial screens,
staff, multiple clinics, offline operation, and AWS provisioning. Public signup
abuse controls, account recovery/verification, audit trails, backup/recovery,
and clinical deployment readiness are not established by this local slice.

## Voice assistant verification
On 2026-11-20, `mvn verify` passed with 44 tests on isolated MySQL 8.0.46,
including the assistant API with a scripted model. No real model or speech was
used; see [Voice assistant](AI_ASSISTANT.md#verification-record).
