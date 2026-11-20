# Architecture direction

Status: working stack established; detailed implementation and hosting choices pending.

## Confirmed constraints
AWS hosting, iPhone-oriented web client, online-only pilot, separate doctor data,
zero current out-of-pocket budget. The backend-first slice is described in
BACKEND_MILESTONE; mobile contains the Flutter client, initially targeting web.

## Working stack
| Concern | Choice | Reason |
| --- | --- | --- |
| Client | Flutter / Dart, web first | Owner asked to continue after the Flutter comparison; preserve a route to native apps while validating Safari first. |
| Server | Java / Spring Boot / Spring MVC | Build on the owner's Spring Boot experience. |
| Data | MySQL / InnoDB | Choose the relational option within the owner's MySQL-or-MongoDB preference for linked patients, visits, bookings, and payments. |

The owner delegated technology selection, then supplied Spring Boot experience
and a MySQL-or-MongoDB constraint. Flutter and MySQL are engineering selections
within that direction, not claims that alternatives were benchmarked. PostgreSQL,
React, and a separate MongoDB store are not part of this working stack.

The first backend uses Spring Boot 4.2.0 (upgraded from 3.5.16 on 2026-11-20),
Java 21 bytecode, Maven, Spring JDBC, Flyway, Spring Security sessions with CSRF,
Jackson 3 for JSON, and a checked-in OpenAPI contract.
Spring JDBC supersedes the earlier JPA proposal for a small explicit SQL slice.
The connected client uses same-origin session cookies and CSRF with pinned HTTP,
timezone and UUID libraries. Local combined serving and a disposable CI browser
scenario are documented in mobile/README.md. Deployed routing remains pending.
Do not introduce alternative persistence stacks without a concrete need.

The backend is one Spring Boot application arranged by business capability:
identity, patients, appointments, attachments, dental visits, audit, statistics, and
the voice assistant, with shared infrastructure.
These are Java package boundaries; Spring Modulith is not installed and does not
verify them. No event broker is required initially.
The Flutter client is a distinct build artifact, not another backend service.
Keep the UI independent of repositories and wire clients through an application
interface so synthetic-data adapters can be replaced by HTTP adapters.

Backend services own business rules; avoid sharing database entities as HTTP
contracts or duplicating business validation in the AI adapter. Client-side
validation supports usability and does not replace server checks.

## Authorization today

Spring Security assigns registered doctors the fixed `ROLE_DOCTOR` role and
explicitly requires it for patient edits, attachments, dental visits, statistics,
and the assistant.
The other protected routes
require an authenticated session. Record services enforce clinic ownership on
the server; the role does not grant access to another clinic. Configurable
roles and permissions for clinic staff are not implemented.

## Planned modules
Use a modular monolith with clear boundaries for identity/clinic context,
patients, appointments, dental visits/treatment, patient finances, and the AI
adapter. Keep one deployment initially where practical. Module boundaries do
not require a plugin loader or independent services.

Manual UI and AI tools invoke the same application operations. Authentication,
authorization, validation, transactional writes, and duplicate-request protection
belong in application/server code, not model prompts. The model receives only
the tools and minimum data needed for its task.

Keep AI providers behind replaceable adapters; add other extension boundaries
only where justified. Prefer established libraries over building generic systems.

## Voice assistant module

`com.clinics.assistant` turns one request into a draft. `AssistantAction` beans are
the registry: Spring collects them and `AssistantCatalog` offers them to the model
as functions, so a feature joins by adding one bean (plus its client destination).
`AssistantModel` is the provider port; `OpenAiCompatibleModel` calls any
OpenAI-compatible Chat Completions endpoint over `RestClient`, and a disabled model
is used when no key is configured. The model call runs outside any transaction.
`DraftResolver` then runs the chosen action in a read-only transaction, and actions
read patients only through the read-only `PatientLookup` port. The module has no
write path, sends no clinic records to the model, and logs metadata only. See
[Voice assistant](AI_ASSISTANT.md).

In Flutter, `mobile/lib/assistant` holds the client side. `AssistantController`
sits above the navigator (via `MaterialApp.builder`) and draws the microphone.
Each screen wraps itself in an `AssistantScope` that names the screen, reports
which fields are filled, and can apply a draft to the open form.
`assistantDestinations` in `main.dart` opens a screen for every
`AssistantScreen`; a test fails if the contract and this map differ.
`SpeechInputs` chooses the Android on-device recognizer or an in-memory WAV
recording for the server.

## Pending technical decisions
- Further client module boundaries as clinical screens are added. The Android client keeps
  the session cookie in memory (`SessionCookieClient`); iOS transport is not set up.
- Deployed identity/session topology, account verification/recovery, and API contract lint/generation tooling.
- Hosted MySQL version and backup/restore implementation; the first schema/tenant constraints are implemented and tested locally.
- AWS account plan, services, region, deployment, backups, and recovery approach.
- Real-data model provider and tier, coverage for the Syrian clinic, Arabic speech output, and iOS on-device recognition.
- Currencies and clinical record correction policies. Primary/permanent dentition and working FDI notation are documented in DENTAL_RECORDS. Clinic timezone is required at registration; arrival-only booking and concurrent retries are implemented.

Do not generate a production schema or provision infrastructure from this document
alone. Resolve the decisions needed for the next roadmap milestone first.

## References
- [Spring MVC](https://docs.spring.io/spring-boot/reference/web/servlet.html)
- [Spring Modulith](https://docs.spring.io/spring-modulith/reference/fundamentals.html)
- [Flutter web](https://docs.flutter.dev/platform-integration/web)
- [MySQL InnoDB](https://dev.mysql.com/doc/refman/8.4/en/innodb-introduction.html)

Current implementation: [BACKEND_MILESTONE](BACKEND_MILESTONE.md).
Later client prototype: [FIRST_MILESTONE](FIRST_MILESTONE.md).
