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
- Offline operation (D34, D72) is built right after the redesign: a local SQLite database with background sync, Android first. Writes stay idempotent, and no path may bypass validation, authorization, or audit.
- Public pages (patient link, documents, online booking; D50, D51) are the only unauthenticated routes that touch patient data. They show the minimum, never the medical history, notes, or files.
- Never put credentials, patient records, recordings, or production exports in source control or diagnostic output.
- Working stack: Flutter (web first), Spring Boot (Java), and MySQL, following the owner's experience/preferences and instruction to continue. See ARCHITECTURE and DECISIONS for rationale and unresolved details.
- Hosting starts on free services (Render for the server) and moves to paid hosting before real patient data (D52). The database host and AI provider remain unselected.
- Current operating budget is zero out of pocket. Verify limits, sleep or pause rules, and expiry of any free service before relying on it.
- Deployment and paid-plan changes require their own task; the current backend task is local development/testing.

## Verification and handoff
- Add tests for consequential behavior: isolation, booking collisions, payments, and confirmed AI actions. Avoid tests that merely mirror implementation.
- Verify mobile Safari, Arabic RTL, keyboard interaction, and failure states for affected flows.
- Report what changed, what was actually checked, and unresolved limitations.
- Keep backend/openapi.yaml aligned with implementation; it is the authoritative HTTP contract.
- Backend commands and verification are documented in [backend/README](backend/README.md). Tests require a dedicated MySQL database named clinics_test_*; do not substitute H2 and claim MySQL verification.
- Current implementation priority is the "Current order" in [ROADMAP](docs/ROADMAP.md), set by the owner on 2026-11-30 (D46 to D53) and amended on 2026-12-15 (D65 to D72): the redesign comes first. Build a feature's server side first and its screens only from Figma frames the owner approved (D53). [BACKEND_MILESTONE](docs/BACKEND_MILESTONE.md) and [FIRST_MILESTONE](docs/FIRST_MILESTONE.md) describe earlier work.
- Appointments are arrival times with no fixed duration/end; do not introduce overlap rejection. This replaces earlier proposed duration/overlap rules.
- Do not interpret a microphone test or simulated intent as a functioning AI assistant.
