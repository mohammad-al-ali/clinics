# Incremental roadmap

Status: owner requested backend-first implementation on 2026-11-04. Current
backend scope is [BACKEND_MILESTONE](BACKEND_MILESTONE.md). The owner chose to
continue [backend expansion](BACKEND_EXPANSION.md) while Flutter setup is pending.

## Current order (owner, 2026-11-30)
This order replaces every stage below. See D46 to D53. Sizes: S, M, L; no dates.

**Amended 2026-12-15 (D65 to D72).** The order is now: (1) the full redesign of
every existing screen, with translation readiness, from the approved mockups in
`design/mockups` (done: colours, font, shell, الرئيسية, «حسابي», booking and
rescheduling with the app's own calendar and time wheel, sign-in and registration, the
twelve-hour clock of D76, the patient list, the patient record with its tabs and the
new-patient and edit form, the medical history, the visit form, the tooth picker, the
files, the account and payment form, the statistics, staff, more, the update screens and the
assistant's windows, and the clean-up: the trial screens in `mobile/lib/spike` and the
unused glass widgets are removed; `shadcn_ui` is dropped (D77)); (2) the local SQLite database with background sync, and
updating from inside the Android app; (3) increments 1.5 and 1.6; then the
phases below. The design track paragraph below is superseded by D65.

**Amended 2026-12-20 (D83).** After the redesign and the server side of the offline work, the clinical file comes next: tooth chart, diagnosis and treatment plan, prescriptions, invoices, document links, the patient link, and the doctor's dashboard, in the order of [CLINICAL_FILE](CLINICAL_FILE.md). Hosting (D57), off-site backups (1.6), and a closed pilot are still the blockers for real patients.

**Phase 0, operations.** 0.1 record the decisions (done). 0.2 CI runs backend and
Flutter tests on every push (written; it has not run yet). 0.3 Dockerfile, health
endpoint, and a staging deployment: postponed by the owner (D57); development
stays local.

**Design track, alongside Phase 1.** Done: Figma write access, the visual
direction (D54), and the component kit (D58). Next: move the app to
`material_ui`; a shared theme for the kit with the user's brand colour,
persisted; Figma frames for the shell and existing screens; re-skin the app
once; then frames for each feature before its UI. The trial in
`mobile/lib/spike` is removed after the re-skin.

**Phase 1, foundations.** 1.1 accounts, memberships, permissions (L). 1.2 staff
management (M). 1.3 several doctors: moved after the first sale (D56). 1.4 security hardening and closing
public registration (L). 1.5 subscription, super admin, read-only enforcement,
run-time assistant settings, admin app (L + M). 1.6 off-site backups, restore,
export, monitoring (M).

**Phase 2, clinical.** 2.1 procedure price list (M), built (D109, [PRICE_LIST](PRICE_LIST.md)). 2.2 tooth
states and chart API (M). 2.3 interactive 2D chart (L). 2.4 treatment plans (L).
2.5 diagnosis template engine with the dental set (L). 2.6 prescriptions (M).

**Phase 3, money.** 3.1 cancelled: no doctor shares (D56). 3.2 invoices and
receipts with gap-free numbers (M). 3.3 statistics charts (M).
3.4 clinic expenses with their permissions (M, D55): brought forward on 2026-12-29
(D107); the server side and the screens are built. See [EXPENSES](EXPENSES.md).

**Phase 4, sharing and public pages.** 4.1 Syrian phone normalisation and
WhatsApp messages (S). 4.2 tomorrow list with one-tap reminders (M). 4.3
document pages (M). 4.4 secret-link service and public-page protection (L). 4.5
patient link (M). 4.6 document links and QR (S). 4.7 online booking and its
inbox (L). 4.8 automatic reminder scheduler behind a provider adapter (M).

**Phase 5, sellable.** Clinic settings, legal pages and consent, icons, signing,
versioning, web install, the permanent QR (D36), device checks, paid hosting,
and a timed restore drill.

**After the first sale.** Offline operation (D34), the 3D viewer (D40), other
specialties, branches, inventory, and lab orders.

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
