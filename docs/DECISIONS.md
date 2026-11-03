# Decision register

Updated: 2026-11-04. Confirmed means chosen by the owner; proposed means an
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

D03 supersedes earlier discussion of staff, offline synchronization, and multiple
clinics in the first release. D04 supersedes native iOS-first discussion. The
earlier clinic dropdown is deferred with multiple clinics. Specific AWS services
and the AI provider remain undecided.

## Working engineering selections
The owner delegated stack selection and said to continue after discussing Flutter.
Use Flutter web, Java/Spring Boot, and MySQL as the working stack. The backend
uses the owner's expertise; MySQL is the relational choice within D12. These are
engineering selections based on that direction, not individually benchmarked or
separately approved framework decisions. Native app delivery remains deferred.
See [Architecture](ARCHITECTURE.md) and [First milestone](FIRST_MILESTONE.md).

For the backend-first slice, engineering selections are Spring Boot 3.5.16, Java
21 bytecode, Maven, Spring JDBC, Flyway, and Spring Security sessions with CSRF.
Spring JDBC supersedes the earlier JPA proposal. The OpenAPI contract defines
implemented behavior; [BACKEND_MILESTONE](BACKEND_MILESTONE.md) records defaults
and verification. No AWS service selection or provisioning is implied.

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
4. Tooth notation/dentition, medical alerts, visit and treatment rules.
5. Currencies, charges, payments, corrections, and balance calculations.
6. Speech/model providers, regional eligibility, retention, and measured free-tier feasibility.
7. Data handling, access controls, recovery/export, and real-patient pilot readiness.
8. Pilot duration, numeric usability/accuracy targets, and commercial pricing.

## Documentation map
- [Product](PRODUCT.md): confirmed scope and intended outcomes.
- [User flows](USER_FLOWS.md): journeys and UX acceptance scenarios.
- [Architecture](ARCHITECTURE.md): proposed module boundaries and pending technology.
- [AI assistant](AI_ASSISTANT.md): voice experiment, tool behavior, availability.
- [Hosting](HOSTING.md): AWS constraints and dated official sources.
- [Roadmap](ROADMAP.md): incremental delivery and readiness gates.
- [First milestone](FIRST_MILESTONE.md): bounded Flutter/Safari feasibility prototype.
- [Backend milestone](BACKEND_MILESTONE.md): current backend slice and verification.
