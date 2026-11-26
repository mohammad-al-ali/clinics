# Agent instructions

## Project and reading order
Build a commercially viable dental clinic product incrementally. Read
[PRODUCT](docs/PRODUCT.md), [DECISIONS](docs/DECISIONS.md), then the documents
relevant to the task. [ROADMAP](docs/ROADMAP.md) defines delivery stages.

## Decision discipline
- Direct user instructions take precedence. Update affected documentation when decisions change.
- Distinguish confirmed requirements, proposed designs, and unresolved questions.
- Do not treat pending choices as approved architecture. Ask about high-impact product, cost, or data-handling choices; resolve routine implementation details independently.
- Work in small, reviewable increments. Reuse mature libraries after checking maintenance, license, and fit.
- Keep documentation in English and user-facing copy Arabic-first with RTL support.
- Preserve a working manual path when voice or AI is unavailable.

## Implementation boundaries
- Use explicit module interfaces and shared application operations for manual and AI actions.
- Do not build microservices or a dynamic plugin framework without a demonstrated need.
- Enforce account, role, and clinic authorization on the server for every record operation. A secretary never receives financial data (D33).
- The daily basics must work offline and sync later (D34). Offline writes replay the same server operations; never add a path that bypasses validation, authorization, or audit.
- Never put credentials, patient records, recordings, or production exports in source control or diagnostic output.
- Working stack: Flutter (web first), Spring Boot (Java), and MySQL, following the owner's experience/preferences and instruction to continue. See ARCHITECTURE and DECISIONS for rationale and unresolved details.
- Hosting provider is AWS. Specific AWS services, region, and AI provider remain unselected.
- Current operating budget is zero out of pocket. Verify account eligibility, credits, usage limits, and expiration before provisioning. AWS hosting does not imply free AI inference.
- Deployment and paid-plan changes require their own task; the current backend task is local development/testing.

## Verification and handoff
- Add tests for consequential behavior: isolation, booking collisions, payments, and confirmed AI actions. Avoid tests that merely mirror implementation.
- Verify mobile Safari, Arabic RTL, keyboard interaction, and failure states for affected flows.
- Report what changed, what was actually checked, and unresolved limitations.
- Keep backend/openapi.yaml aligned with implementation; it is the authoritative HTTP contract.
- Backend commands and verification are documented in [backend/README](backend/README.md). Tests require a dedicated MySQL database named clinics_test_*; do not substitute H2 and claim MySQL verification.
- Current implementation priority is the "Current order" in [ROADMAP](docs/ROADMAP.md), set by the owner on 2026-11-26 (D32 to D38). [BACKEND_MILESTONE](docs/BACKEND_MILESTONE.md) and [FIRST_MILESTONE](docs/FIRST_MILESTONE.md) describe earlier work.
- Appointments are arrival times with no fixed duration/end; do not introduce overlap rejection. This replaces earlier proposed duration/overlap rules.
- Do not interpret a microphone test or simulated intent as a functioning AI assistant.
