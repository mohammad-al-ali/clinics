# Incremental roadmap

Status: owner requested backend-first implementation on 2026-11-04. Current
backend scope is [BACKEND_MILESTONE](BACKEND_MILESTONE.md). The owner chose to
continue [backend expansion](BACKEND_EXPANSION.md) while Flutter setup is pending.

## Current order (owner, 2026-11-26)
This order replaces the stages below where they disagree. See D32 to D38.
1. Design options; the owner chooses one (D38).
2. Apply the chosen design and simplify the existing screens.
3. Staff foundation: accounts, memberships with roles, branches in the schema,
   server-side permissions, the secretary account, and durable sessions (D33).
4. Offline foundation: client-generated ids and idempotent writes, a change
   feed, a local database, an outbox, and the installable web app (D34, D35).
5. One permanent QR code for every platform (D36).
6. Features in the order D37 gives. Each starts with an approved specification.

Open before step 4 completes: the stable origin and on-device data protection
(DECISIONS, pending 9 and 10). Deployment stays a separate task.

## 0. Make the next milestone executable
Working stack: Flutter web, Spring Boot, MySQL. Confirm AWS account constraints
and specify booking/patient rules. Produce small implementation tasks with
acceptance criteria and dependencies. Resolve only the high-impact choices
needed for the next stage; record the rest in DECISIONS.

## 1. Validate the core flow with synthetic data
Create an Arabic iPhone-oriented prototype for Today, quick booking, patient
search, and minimal patient record. Acceptance: both dentists can book a new or
existing patient and open the correct record with no coaching; collect findings
before setting quantitative usability targets.

The immediately actionable, synthetic-data client prototype is specified in
[FIRST_MILESTONE](FIRST_MILESTONE.md). It does not require AWS provisioning or
a live AI subscription and does not validate server persistence/security.

## 2. Voice assistant alongside the core
Follow [Voice assistant](AI_ASSISTANT.md). Done: the backend draft API with the
action registry, read-only resolution, and the Gemini adapter. Next: Android
connectivity, the app-wide client on web and Android, then the evaluation gates
with human Syrian and Iraqi recordings and both dentists. Every screen added later
joins the assistant by registering one action and one client destination. Only
the normal Save action writes data.

## 3. Complete basic clinical and financial workflows
Implement tooth-linked visits, simple treatment plans, and patient balances and
payments after defining their rules. Acceptance: correct patient isolation,
history, treatment state changes, and financial arithmetic under meaningful tests.

## 4. Prepare and run the real-data pilot
Resolve identity/security, data terms, hosting availability, backup/restore,
export, cost/expiry controls, and operating continuity. Define pilot duration and
success metrics with the dentists. Admit real data only after those gaps are
resolved; collect usage and willingness-to-pay evidence before expansion.

## Later
Staff, multiple clinics, offline operation, reminders, other specialties, and
native distribution depend on demonstrated demand. Do not implement them early.
