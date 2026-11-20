# Decision register

Updated: 2026-11-20. Confirmed means chosen by the owner; proposed means an
engineering recommendation; pending means no choice has been made.

## Confirmed
| ID | Decision |
| --- | --- |
| D01 | Start with dental clinics; validate with two dentists before expanding specialties. |
| D02 | Pilot countries: Iraq and Syria. |
| D03 | One clinic per doctor, doctor-only operation, online-only first release. |
| D04 | iPhone-oriented web experience first; native iOS is deferred. |
| D05 | Arabic-first UI; English Markdown documentation for agents. |
| D06 | Booking may precede a complete patient profile; use a minimal patient record. |
| D07 | Include patient basics/alerts, dental visits, basic treatment plans, and patient payments/balances. |
| D08 | Explore a limited voice assistant early; maintain manual workflows. |
| D09 | Voice should cover notes and structured patient/visit information, reviewed before saving. |
| D10 | AWS is the hosting provider; current out-of-pocket operating budget is zero. |
| D11 | Prioritize usability, incremental delivery, and reuse over building everything together. |
| D12 | Owner has Spring Boot experience and prefers MySQL or MongoDB; do not use PostgreSQL. |
| D13 | Start implementation with the backend before the Flutter prototype. |
| D14 | Appointments are patient arrival times, with no fixed end/duration or overlap rejection. |
| D15 | Include children's primary teeth as well as permanent teeth. Owner requested numbering appropriate for Syria. |
| D16 | Expand the dental backend with patient edits, clinical amendments that preserve the original, audit, backup/restore, revocable sharing, statistics, tooth state and treatment tracking, and document issuance/sharing. See [Backend expansion](BACKEND_EXPANSION.md) for pending details. |
| D17 | Issue visit summaries, treatment plans, invoices/receipts, and prescriptions as PDFs. Doctors download and share the files manually. No patient login, verification code, or hosted share link is required for document delivery. |
| D18 | Use an app-wide press-and-hold microphone. Transcribe on the device when an on-device Arabic recognizer is installed; otherwise upload the short clip to the backend, which sends it to a model that accepts audio (amended 2026-11-20). The backend returns a draft for the doctor to review and save. See [Voice assistant](AI_ASSISTANT.md). |
| D19 | Default visual design follows the blue dental reference supplied on 2026-11-19: royal-blue curved header, white body and cards, coral accent. Token values are proposed in [Design system](DESIGN_SYSTEM.md). This supersedes the palettes in FLUTTER_UX_PLAN and the current Flutter theme. |
| D20 | The client must be responsive across phones, tablets, and desktop web. The owner named this the most important UI requirement. Breakpoints and layouts are proposed in [Design system](DESIGN_SYSTEM.md). |
| D21 | The voice assistant covers every app feature through registration: each feature adds one backend action and one client destination. It searches clinic data before preparing a draft, asks when a request is incomplete or ambiguous, and never saves. The model sits behind a replaceable adapter; development starts on free tiers and paid tiers follow real use. |
| D22 | First assistant platforms: the web app on all devices (server audio path) and an Android app (on-device recognition when available). Native iOS waits for macOS build access and an Apple Developer Program account. This adds an Android native client to D04; the web experience stays iPhone-oriented. |
| D23 | Development uses the Gemini API free tier with fictional data only. Google's terms exclude Syria (checked 2026-11-20), so the Syrian pilot clinic keeps the manual path until a legal review or another provider. Real data requires a tier that does not train on inputs and reviewed data terms. |

D03 supersedes earlier discussion of staff, offline synchronization, and multiple
clinics in the first release. D04 supersedes native iOS-first discussion. The
earlier clinic dropdown is deferred with multiple clinics. Specific AWS services
remain undecided; D23 selects only the development model provider. D22 changes
D04 only by adding an Android client for the assistant.

## Working engineering selections
The owner delegated stack selection and said to continue after discussing Flutter.
Use Flutter web, Java/Spring Boot, and MySQL as the working stack. The backend
uses the owner's expertise; MySQL is the relational choice within D12. These are
engineering selections based on that direction, not individually benchmarked or
separately approved framework decisions. Native app delivery remains deferred.
See [Architecture](ARCHITECTURE.md) and [First milestone](FIRST_MILESTONE.md).

For the backend-first slice, engineering selections are Spring Boot 4.2.0, Java
21 bytecode, Maven, Spring JDBC, Flyway, and Spring Security sessions with CSRF.
The backend moved from 3.5.16 to 4.2.0 on 2026-11-20 because 3.5 open-source
support ended on 2026-06-30. On 2026-11-20 spring.io listed 4.2.0 as the current
release and open-source support for 4.2.x until 2027-12-31; upgrade before then.
Spring JDBC supersedes the earlier JPA proposal. The OpenAPI contract defines
implemented behavior; [BACKEND_MILESTONE](BACKEND_MILESTONE.md) records defaults
and verification. No AWS service selection or provisioning is implied.

The connected Flutter web increment reuses the session/CSRF API through the same
origin. For local testing Spring serves an external Flutter build directory;
only explicit public asset GET paths are unauthenticated. This does not select
the production AWS routing/services. Demo remains the default build; connected
mode is selected explicitly with `CLINICS_DEMO=false`. Android builds keep the
session cookie in memory and take the server origin from `CLINICS_API_BASE`;
the production topology remains pending.

Voice assistant: one model call chooses a registered action; the backend resolves
patients through read-only ports in a read-only transaction and returns a draft.
The model never receives clinic records. A thin OpenAI-compatible `RestClient`
adapter is used instead of Spring AI, whose 1.1 line left open-source support on
2026-06-30 together with Spring Boot 3.5. See [Voice assistant](AI_ASSISTANT.md).

Dental numbering: use two-digit FDI as the working engineering choice in response
to D15. Syrian university teaching material documents FDI for primary/permanent
teeth alongside other systems; this establishes local teaching evidence, not a
national mandate or proof of universal clinic use. See [Dental records](DENTAL_RECORDS.md).

## Proposed defaults
Modular monolith; shared operations for UI/AI; replaceable voice pipeline;
synthetic-data prototype before a real-data pilot. These can guide planning but
must not be presented as completed implementation or user-selected technologies.

## Observed account facts
On 2026-11-03, the owner supplied an AWS screenshot showing Free plan status,
USD 140 credits remaining, and 181 days remaining. This is screenshot evidence,
not live verification or a guarantee of service-specific credit eligibility.
See [Hosting](HOSTING.md) for limitations.

## Pending, in priority order
1. AWS account creation date, exact expiration, service-specific credit eligibility, service access, region, and current usage; refresh the supplied balance before deployment.
2. Flutter runtime/dependencies and deployed identity/session topology; backend versions/contracts are now recorded in BACKEND_MILESTONE.
3. Extended patient fields/duplicate-resolution workflows; clinic timezone is now required at registration. Arrival-only booking is confirmed; richer status workflows remain deferred.
4. Medical alerts, visit and treatment rules. Primary/permanent support is confirmed; FDI is the documented working notation.
5. Currencies, charges, payments, corrections, and balance calculations.
6. Real-data model provider and tier, coverage for the Syrian clinic, retention, and measured accuracy/latency of the development model with human recordings.
7. Data handling, access controls, recovery/export, and real-patient pilot readiness.
8. Pilot duration, numeric usability/accuracy targets, and commercial pricing.

## Documentation map
- [Product](PRODUCT.md): confirmed scope and intended outcomes.
- [User flows](USER_FLOWS.md): journeys and UX acceptance scenarios.
- [Architecture](ARCHITECTURE.md): proposed module boundaries and pending technology.
- [Voice assistant](AI_ASSISTANT.md): requirements, request flow, privacy, provider, evaluation gates.
- [Hosting](HOSTING.md): AWS constraints and dated official sources.
- [Roadmap](ROADMAP.md): incremental delivery and readiness gates.
- [First milestone](FIRST_MILESTONE.md): bounded Flutter/Safari feasibility prototype.
- [Backend milestone](BACKEND_MILESTONE.md): current backend slice and verification.
- [Dental records](DENTAL_RECORDS.md): dentition/FDI decisions and pending visit design.
- [Design system](DESIGN_SYSTEM.md): confirmed look, proposed tokens, components, and responsive rules.
