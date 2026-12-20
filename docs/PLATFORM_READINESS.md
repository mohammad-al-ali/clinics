# Platform readiness: updates, licensing, admin app, offline, and SaaS

Status: **proposal of 2026-12-17.** The owner answered "keep going" on the same day; this is read as approval to start with the recommended defaults (the answers to section 17 were not given one by one, so each is still open and may be changed). Built so far: P1 (Android backup off, obfuscated release build), P2 (the clinic licence on the server), P3a (the administrator's sign-in), and P3b (the administrator's clinic and licence routes); see [Progress](#progress). The admin application exists as source with widget tests (P3c); no APK has been built yet. Everything else here is still a proposal.
It answers the owner's request of 2026-12-17. The owner's 16 deliverables map to sections as follows: assessment 1;
gap analysis 2; architecture and diagrams 3; technology 4; database and API 5 (enforcement 6); threat model 7;
update distribution 8; offline licensing 9; admin app 10; testing 11; cloud migration and sync 12; roadmap 13;
costs 14; risks and alternatives 15; affected files 16; decisions needed 17. Every design below is an
engineering recommendation; the choices that need the owner are collected in [section 17](#17-decisions-the-owner-must-make).
Existing decisions that this builds on: D31, D36, D43, D44, D48, D71, D72, D78. Where this document and a confirmed
decision disagree, the decision wins until the owner changes it.

Facts about the code were read on 2026-12-17. Facts about outside services come from the sources linked in
[References](#references) and were not re-verified beyond what is stated; they must be re-checked before any spending.

## Progress
| Stage | State |
| --- | --- |
| Market-readiness C3, CI registers a release (2026-12-20): P4 server half | `POST /api/app/releases` lets CI add a release as STAGED with the header `X-Release-Token` (no cookie, no CSRF token, in a security chain of its own that matches only that method and path; skipped by the build-header and maintenance filter; 404 unless `CLINICS_RELEASE_TOKEN_SHA256` is set; the server keeps only the SHA-256 of a 256-bit token from `scripts/New-ReleaseToken.ps1`, compared in constant time). It can add staged rows only: the same build with the same SHA-256 is 200 and changes nothing, another SHA-256 is 409, an existing release is never touched, and a created one is audited as `RELEASE_REGISTERED` by the actor `release-token` (no migration needed). Limits: 10 wrong tokens and 30 calls a minute per address, 16 KiB body. Tests on MySQL 8.0 (`ReleaseRegistration*IntegrationTest`, `ReleaseTokenGateTest`). Not run: a real CI job against a deployed server. See [RELEASES](RELEASES.md#registering-a-release-from-ci-stage-c3-2026-12-20-d86-addendum). |
| Market-readiness C2, GitHub pre-release (2026-12-20): CI half of P4 distribution | `android-release.yml` gains the job `github-release`: after `build` it creates the pre-release `clinics-<build>` (`clinics.apk`, `release.json`) in the public `mohammad-al-ali/clinics-releases`, downloads the immutable address without a token and compares the SHA-256, writes the next steps to the job summary, and registers the build with `POST /api/app/releases` when `RELEASE_REGISTER_TOKEN` and `PILOT_HOST` exist (404 or no connection is a warning). The owner then runs the repository's `promote` workflow. The pilot-server job stays as the mirror and the two are independent. `mobile/update-policy.json` is deleted, `CLINICS_UPDATE_URL` and `POLICY_PATH` removed, `version.json` loses `minSupportedVersionCode`. Owner setup: the secret `RELEASES_REPO_TOKEN` (and optionally `RELEASE_REGISTER_TOKEN` with the server variable `CLINICS_RELEASE_TOKEN_SHA256`), see [RELEASES](RELEASES.md#the-github-pre-release-stage-c2-2026-12-20-d86-addendum). **Not run:** only YAML parsing and `bash -n` of the steps; no workflow executed, github.com reachability from Syria unverified. |
| Market-readiness B1, server (2026-12-20): P4 server half | The remote update policy, built to the lead's design (D86 addendum); migration V27. Tables `app_release` (per app and build: status STAGED/PUBLISHED/PAUSED/REVOKED, requirement OPTIONAL/MANDATORY, `mandatory_from`, `rollout_percent`), `app_policy` (`min_build`, maintenance window) and `clinics.last_build`. Public `GET /api/app/policy` (state CURRENT/OPTIONAL/MANDATORY, reason, latest, maintenance; stable install buckets for staged rollout; 60 requests a minute per address). **The server refuses** a build that must update with 426 `UPGRADE_REQUIRED` (before the session is read, every `/api` route except the policy and health) and every caller during maintenance with 503 `MAINTENANCE`; `/admin/api` is never affected; the policy is read from a 30 second memory copy dropped on any admin commit. Never answers MANDATORY when there is nowhere to move to. Admin routes: list with per-build adoption counts, register, publish, pause, resume, revoke, requirement with start time and rollout, minimum build and maintenance; guards against lock-out; step-up on every move that forces an update; `dryRun` with `affectedClinics`/`unknownClinics`; optimistic `version`; every change a chained audit row with before and after. **Differences from the lead's design, found while building:** (1) the refusal also reads an optional `X-Clinics-Install` header, otherwise it could not apply a staged rollout the way the route does; (2) a build below `minBuild` is only forced when an offered build at or above `minBuild` exists (otherwise it would move to a build that is still below the minimum); (3) step-up also covers lifting a mandatory release and resuming one, matching the rule that undoing a revocation needs it. Defaults chosen without the owner: maintenance at most 7 days; mandatory-from up to a day before publishing; 60 policy requests a minute per address; 30 second cache; clinic build written at most hourly. **Verified 2026-12-20:** the full backend suite on a disposable MySQL 8.0 (see the commit message for the count). **Not verified:** nothing sends the headers yet (B2, B3: apps and admin screens); no run behind Caddy (the rate limit uses the client address the proxy reports); two server processes would lag by up to the cache time; a request without `X-Clinics-Build` cannot be refused, so the app-side gate stays for old builds. |
| Market-readiness B3, admin screens (2026-12-20): P4 admin half | A fifth tab «الإصدارات» in `admin/` (one tap from the home bar) over the B1 routes. The list of the doctors' app builds shows version name and build, status, optional or mandatory with «من تاريخ» when a start is set, rollout, and how many clinics last reported that build, with the clinic total and the ones that never reported at the top. A form registers a build (checked client-side: whole build number, https address, 64 hex SHA-256, size, Arabic notes) as STAGED. A build's page offers publish, pause, resume, revoke (asks for a reason), and a page for optional or mandatory with an immediate or timed start and a rollout percentage (a field and quick values). The minimum build and the maintenance window have their own page, with a button to end maintenance at once and a short Arabic line for what each does. **Every guarded move** (mandatory, lifting one, resuming a mandatory release, revoke, minimum build, maintenance start or end) asks the server for a dry run first, shows «يؤثر على N عيادة (+M لم تُبلغ نسخة)» with the effect in plain words, asks for a fresh authenticator code in the same way as the doctor-PIN reset (`step-up`, then the call), and only then sends; STALE_VERSION and a wrong state reload the screen and say so. Dates are a weekday and dd/mm/yyyy, times a 12-hour clock (D68, D76), chosen in a calendar and clock of the admin app's own (`admin/lib/pickers.dart`; the hour and minute are stepped with buttons, not the doctors' app's wheel). The audit page names the new actions; the demo build can try every screen. **Verified 2026-12-20:** `flutter analyze` clean and `admin/test/admin_test.dart` 21 of 21 (10 new) against a stand-in server, including the order dry run, code, write, and a small phone and a tablet in light and dark. **Not verified:** nothing ran against the real server or on a phone; the copy has not been read by the owner; the stand-in server was written from the contract, so a difference in a real answer would not show. |
| Market-readiness A (2026-12-20) | The demo is opt-in (`CLINICS_DEMO=true`; the default is connected, admin demo likewise `ADMIN_DEMO=true`). The test wording «نسخة اختبار. استخدم بيانات وهمية» is removed from every user-facing page except the deliberate demo build. Both apps have an original launcher icon and splash screen (adaptive, monochrome, legacy PNGs, light and dark); the admin app's icon was Flutter's template. The admin APK is built obfuscated, with symbols kept 30 days. **Not verified:** no analyze, test, or build was run; icons not seen on a device; the admin workflow has not run. |
| Market-readiness A, server (2026-12-20) | Built from a read-only audit of licence enforcement; migration V26. (1) **Encoded paths (L1, high):** `/%61pi/patients` bypassed the licence filter and the sign-in lock (the filters tested the raw URI): shown over real HTTP, then fixed with one decoded-path helper and a guard answering 400 `INVALID_PATH`. (2) **L5:** the licence filter skips only an exact list of account routes, no longer all of `/api/auth/*`. (3) **Expired then blocked:** `platform_settings.expired_read_only_days` (`expiredReadOnlyDays` in the admin settings, **default 30 chosen without the owner**, 0 blocks at once) after which an EXPIRED clinic is BLOCK; counted from the end date, or from the day the owner set EXPIRED; an explicit per-clinic enforcement is kept; `GET /api/auth/me` carries `blocksAt`. A clinic registered with no trial (trial days 0) therefore turns from read-only to blocked 30 days after registering if the owner has not activated it. (4) **L3:** `accounts.email_canonical` (unique) so another spelling of a used mailbox (`+tag`, Gmail dots, googlemail) or phone is refused with the same 409 as the identical one, in any licence state; the migration keeps the oldest of existing collisions and never fails on them. (5) **L4:** documented, code unchanged (see `backend/README.md`: the client address is the left element of `X-Forwarded-For`, safe only behind a proxy that replaces it; Caddy's behaviour not run here). (6) **L6, L8:** lifting a REVOKED clinic by activation, code, or licence change needs the step-up; cancelled codes and a doctor's code entry are audited (`ACTIVATION_CODE_CANCELLED`, `LICENSE_ACTIVATED`). (7) New tests: route-by-route enforcement for sync, files, assistant, statistics, staff, audit, tooth chart and money under SUSPENDED, REVOKED, expired-after-grace and zero-grace, a secretary included, plus the read-only period and revival. **Verified 2026-12-20:** `mvn -o verify` on a disposable MySQL 8.0 (742 tests, 0 failures). **Not verified:** the pilot stack behind Caddy; the mobile and admin apps were not touched (the admin app still sends settings without `expiredReadOnlyDays`, which keeps the value, and does not yet show it or `blocksAt`). |
| P1 | Done 2026-12-17: `allowBackup` is off in the manifest, and the release build is obfuscated with its symbol files kept as a CI artifact. The manifest was checked for syntax only; no Android build and no CI run happened (the CI job has never run). |
| P2 | Server built 2026-12-17: migration V19 (`clinic_license`, `license_event`), `licensing` package, `LicenseFilter` after the membership check, `license` in `GET /api/auth/me`, a licence for every new clinic. Defaults chosen without the owner: a clinic created through registration is ACTIVE with no end date; an expired licence is READ_ONLY (D48), a suspended one BLOCK, a revoked one always BLOCK; a clinic with no licence row is blocked. Nothing sets a trial yet: that is the admin app (P3). See the test results in the commit message. |
| P3a | Server built 2026-12-17 (D79): migration V20 (`admin_user`, `admin_recovery_code`, `admin_session`, hash-chained `admin_audit`), package `com.clinics.admin`. Sign-in is a password, then an authenticator code (RFC 6238 on the JDK's HMAC, one use per 30 second step) or a recovery code; the first sign-in only allows setting the authenticator up. Tokens are random, stored as SHA-256, 15 minutes idle and 12 hours at most, with no cookie and no servlet session, on their own security chain; a clinic session and an administrator token cannot stand in for each other. Failures use the existing durable throttle. The authenticator secret is sealed with AES-GCM under `CLINICS_SECRET_KEY`. The first administrator comes from `CLINICS_ADMIN_USERNAME` and `CLINICS_ADMIN_PASSWORD` at start-up, only when there is none. 660 backend tests pass on a disposable MySQL. Not built at that point: P3b and P3c. |
| P3b | Server built 2026-12-19: `AdminClinics` and `/admin/api/clinics` (list, read with the licence history, create a clinic with its doctor and first licence, set the licence). A change applies to the clinic's next request; revoking needs a step-up; each write is a `license_event` by the administrator's id and a chained `admin_audit` row. `/admin/api` is now in `openapi.yaml`. Defaults chosen without the owner: the administrator types the doctor's first PIN; a new clinic starts TRIAL or ACTIVE only; an end date must be in the future; only revoking needs the step-up; the list has no paging (500 at most) and no search; there is no route to edit a clinic's name, reset a doctor's PIN, or delete a clinic. Not built: the global trial cut-off (P4 policy), devices (P6), and the admin APK (P3c, needs a screen design the owner approves, D53). See the test results in the commit message. |
| D81 | Server built 2026-12-19 (migration V22): public registration is open and starts a trial of `platform_settings.trial_days` (14 by default; 0 means the clinic starts EXPIRED), with at most 10 clinics per client address in 24 hours; plans (`subscription_plan`: name, days, price in SYP or USD); direct activation and one-time activation codes (`activation_code`, hashed, bound to one clinic, seven days), each recording a `subscription_payment`; the doctor enters a code at `POST /api/auth/license/activate`; `GET /api/auth/me` carries `supportWhatsapp`. Defaults chosen without the owner: a renewal before the end adds to the days left; a code's payment is recorded when it is entered, not when it is made; stopping a clinic cancels its unused codes; five wrong codes lock a clinic's attempts like failed sign-ins. The overview followed the same day: `GET /admin/api/dashboard` (clinics by state, the ones ending soon with days left, revenue per currency by Damascus calendar month and by plan), `GET /admin/api/payments`, and `daysLeft` on every clinic. The clinic app shows «تطبيقك بحاجة للتنشيط» instead of the app when `license.enforcement` is set, at start-up or when a request is refused for the licence (2026-12-20): the reason, the support number with a WhatsApp button, the code field for the clinic's doctor only, and for a read-only clinic a way on to read its records; built from the existing kit without a Figma frame, on the owner's direct instruction (D53 otherwise). Not built: a notice of the days left while a trial still runs, phone or email verification at registration, and a global trial cut-off. This supersedes the P2 default that a registered clinic is ACTIVE with no end date. |
| P3c | Admin app built 2026-12-20, in `admin/` (a second Flutter app, application id `com.clinics.admin`, Android only, D79): sign-in with the password then the authenticator or a recovery code, and the first-time authenticator setup with its recovery codes; the overview (clinics by state, ending soon, revenue per currency by month and by plan); clinics with search and filter; one clinic with its licence, payments, and history; activate on a plan or make an activation code, with another amount when the owner took one; suspend, lift a suspension, and revoke after a fresh code; plans; settings (trial days, support number); all payments; the audit list. The token is held in memory only and nothing is written to the device. Built from `glass_ui` without a Figma frame, on the owner's direct instruction (D53 otherwise). Defaults chosen without the owner: suspending keeps the end date in the stored licence, and lifting it gives back the rest of the trial (a clinic with no payment) or of the paid period, or EXPIRED when that date has passed; this rule lives in the app, not the server. Checked by 8 widget tests against a stand-in server. Not done: an APK has not been built or installed, nothing ran against the real server or on a phone, there is no CI job, release key, or update path for it, and it cannot create a clinic, reset a doctor's PIN, or show devices. |
| P3d | Corrections built 2026-12-20 (migration V25), on the owner's instruction to build the six gaps found in his review of the admin app: (1) `POST /admin/api/clinics/{id}/extension` adds days to a trial or paid period with no payment; (2) `POST /admin/api/payments/{id}/void` marks a mistaken payment void, so revenue stops counting it, the row stays, and **the licence is not changed**; (3) `PUT /admin/api/clinics/{id}/doctor-pin` replaces a doctor's forgotten PIN, ends his sessions and clears his sign-in lock; (4) a clinic's unused activation codes are listed by their last four characters (`activation_code.code_hint`, new codes only) and one can be cancelled; (5) `POST /admin/api/auth/password` and `/auth/recovery-codes` renew the administrator's own password and recovery codes; (6) the app offers to lift a final revocation by setting the licence to EXPIRED (no server change). The doctor's PIN, the password, and the recovery codes need a step-up. Each has its screen in `admin/` and its audit action. **Data-handling note for the owner:** whoever resets a doctor's PIN can sign in to that clinic and read its patients; the safeguards are the step-up, the audit entry, and the doctor's sessions ending (so he notices). Not built: telling the doctor by message that his PIN was replaced, and forcing him to change it at next sign-in. |

## 0. Summary

1. The product is **server-first**, not an SQLite app that will later get a cloud. The data already lives in MySQL.
   The local SQLite database that is planned (D72, D78) is a cache plus an outbox. So the owner's "migrate the
   existing SQLite data to the cloud" has no equivalent here: the first download of a snapshot replaces it
   ([section 12](#12-cloud-migration-and-synchronization-strategy)).
2. **Nothing in requirements 5 to 9 can work until the server is hosted somewhere reachable from Syria.** The
   licence authority, the update policy, and the admin app all live on that server. Deployment is held by D57.
   This is the first blocker, and it is a decision, not code.
3. The existing updater (D31) already has the right instincts (optional/required, failure never blocks), but it
   reads `version.json` from GitLab Pages, and the policy is a file in the repository, so a change takes a 15 to 25
   minute CI run. The owner's "turn optional into mandatory at any time" needs the policy to move into the server
   database ([section 9](#9-offline-licensing-strategy), [section 8](#8-update-distribution-strategy)).
4. Delta updates are feasible on Android only as a self-built patch applied by the app, then a normal system
   install. The size win is **unknown until measured**: a Flutter app's compiled Dart code is one large file that
   changes a lot with any code change, so a 2 MB patch for a 70 MB app should not be promised. A measurement spike
   comes before any promise ([section 8](#8-update-distribution-strategy)).
5. Protection against cheating is bounded. A server-signed lease, a server-held trial, and a monotonic time check stop
   the casual cases the owner listed (date change, clearing data, reinstalling, editing SQLite, an old backup). They do not stop someone with a rooted phone
   who patches the app ([section 7](#7-security-threat-model)).
6. Most of the sync design the owner asks for already exists and was approved (`OFFLINE_SYNC.md`, D78). This document adds
   the licence lease, devices, tokens, and the update system around it, and does not redesign sync.
7. The plan is 9 independent stages. Stages P1 to P6 are needed before a trial release. The in-app delta patch (P8) and
   the cloud and SaaS items (P9) can wait ([section 13](#13-implementation-roadmap)).

## 1. Current architecture assessment

### What exists (read from the code)
| Area | State today |
| --- | --- |
| Client | One Flutter app (`mobile/`), web and Android arm64. Screens depend on the `ClinicStore` interface; `ApiClinicStore` and `DemoClinicStore` exist; `SyncedClinicStore` is designed, not built. |
| Server | One Spring Boot 4.2 modular monolith (Java 21, Spring JDBC, Flyway V1 to V18, MySQL). Packages: identity, patients, appointments, dental, finance, attachments, audit, statistics, assistant, sync. |
| Tenancy | Shared schema. Every table carries `clinic_id`, with composite keys such as `(clinic_id, id)`. The server resolves exactly one clinic per account (`ClinicContext`). Isolation tests exist (`BackendIntegrationTest`, `StaffAccessIntegrationTest`). |
| Authorization | Permission keys per membership; the clinic's doctor holds all implicitly. `ActiveMembershipFilter` runs on every `/api` request and ends a session of a disabled or re-passworded member. |
| Sessions | Cookie sessions with CSRF, held in **one server's memory**; 30 minute timeout. Restart logs everyone out. Android keeps the cookie in memory. |
| Sign-in protection | Durable lock after 5 failures per identifier and 30 per address (`login_throttle`). No general rate limit. |
| Audit | `audit_events` for clinic operations. No audit of administrative actions (there is no admin yet). |
| Sync | Server half built: client-chosen ids (V17), `sync_log` (V18), `GET /api/sync/snapshot` and `/changes`. Device half not built. No `op` column in `sync_log`, so a deletion cannot be signalled (nothing is deleted today: money uses reversals, and no patient or visit delete exists). |
| Versioning | `version BIGINT` on patients, appointments, medical history for optimistic concurrency. API is `/api/...` without a version prefix; `openapi.yaml` is the contract, and Jackson rejects unknown fields. |
| Updates | CI job `pages` on every push to `main` builds a signed arm64 APK, writes `version.json` (with `sha256`, `sizeBytes`, `minSupportedVersionCode` read from `mobile/update-policy.json`; both the field and the file were removed in C2), and replaces the GitLab Pages site. The app checks it, then opens the APK link **in the browser**. The app does not verify the hash. |
| Subscription, trial, licence | None. `clinics` has `id, doctor_id, name, timezone`. Registration is closed unless `CLINICS_REGISTRATION_ENABLED=true` (matches D48). |
| Admin | None. D44 asks for a separate owner-only app; roadmap item 1.5. |
| Secrets | Environment variables (`DB_PASSWORD`, `ASSISTANT_API_KEY`). Release key in protected CI variables (D31). |
| Observability | `GET /api/health` only. No metrics, no structured logs, no alerts. |
| Hosting | None. D57 holds deployment. A `Dockerfile` is written and has never been built (Docker is not installed on the development machine). |
| CI | Backend tests on a disposable MySQL 8.4, Flutter tests, a manual connected-browser job. The roadmap says CI "has not run yet"; the free GitLab quota is 400 minutes a month and a release takes 15 to 25. |

### Readiness verdict
- **Strong foundation:** tenant isolation, per-request authorization, idempotent client-chosen ids, an audit table,
  Flyway, an API contract with a test, and a server-side change feed. These are exactly what the sync and SaaS
  items need, and none has to be rebuilt.
- **Missing for this request:** every item under licensing, device identity, policy delivery, release management,
  the admin app, and operations (backups, monitoring, hosting). These are additive.
- **Nothing here requires a broad restructuring.** The one structural change is token-based sign-in for the native
  app (sections 4 and 9), added beside the existing cookie sessions, not instead of them.

### Findings in the current code that matter to this plan
| # | Finding | Why it matters |
| --- | --- | --- |
| F1 | A push to `main` publishes to everyone through the one permanent QR code. | Contradicts "never publish an unapproved release". Needs a staging step. |
| F2 | The update policy is a repository file. | A policy change costs a full release run (15 to 25 CI minutes of 400). Cannot be remote. |
| F3 | The app downloads the APK through the browser and never checks `sha256`. | No resume control, no integrity check by the app. |
| F4 | The Android manifest sets no `allowBackup`. The platform default is on. | Android could copy local app data (soon the patient database) to the user's Google backup. Must be switched off before the local database exists. Not verified on a device. |
| F5 | The server never sees the app build. | It cannot refuse an old or revoked build, so the app-side block (D31) is bypassable, as RELEASES.md already notes. |
| F6 | Sessions live in memory. | A restart or a second instance loses sign-ins; admin "revoke sessions" needs a durable mechanism. |
| F7 | `pages` replaces the whole site each time. | Older APKs are gone, so a patch from an older version cannot be generated later. Needs artifact storage. |
| F8 | The release build uses no obfuscation flag. | Cheap deterrent against casual reverse engineering is not used. **Closed 2026-12-20:** both release workflows pass `--obfuscate` and keep the symbols. |
| F9 | `CLINICS_DEMO` builds run with no server. | A demo build must never be distributed as a trial; production builds must be `CLINICS_DEMO=false`. **Closed 2026-12-20:** the default is now connected; the demo needs `CLINICS_DEMO=true`. |
| F10 | Doctor forgotten-PIN recovery does not exist (DECISIONS pending 15). | Requirement 11 asks for secure account recovery. |

## 2. Gap analysis

Legend: **Done** built and tested; **Designed** in an approved document; **Gap** new work in this plan.

| # | Requirement | Status | Where it is handled |
| --- | --- | --- | --- |
| 2 | Delta updates, smallest path, compression, integrity, signing, recovery | Gap (D71 proposed) | Section 8, stages P5, P7, P8 |
| 3 | Resumable, chunked, retrying, verified downloads | Gap | Section 8, stage P7 |
| 4 | CI/CD, versions, patches, signing, manifest, environments | Partial (signed APK + page) | Section 8, stage P5 |
| 5 | Remote update policy | Gap | Section 9, stage P4 |
| 6 | Admin app | Gap (D44 asks) | Section 10, stages P2, P3 |
| 7 | Trial and licences | Gap (D48 asks) | Section 9, stage P2 |
| 8 | Anti-tampering | Gap | Sections 7 and 9, stage P6 |
| 9 | Offline-first | Designed (D78) | `OFFLINE_SYNC.md`; lease in section 9 |
| 10 | SQLite data layer | Mostly designed | Section 12; `ClinicStore` is the abstraction |
| 11 | Cloud sync, migration, recovery | Server half done; device half designed | Section 12 |
| 12 | Cheap sync | Designed | `OFFLINE_SYNC.md` |
| 13 | SaaS readiness | Partial | Section 12 and stage P9 |

Detail for items 10 to 12:
| Item | Status |
| --- | --- |
| Repository / data abstraction | Done on the client (`ClinicStore`); the server's services over Spring JDBC play the same role. |
| Schema versioning, safe migrations | Server done (Flyway V1 to V18, `MigrationIntegrationTest`). Client: designed (drift migrations, section 12). |
| Globally unique ids | Done: UUIDs, and the device chooses them (V17). |
| Record versioning | Done where records are edited; ledger entries are immutable. |
| Change tracking | Done server-side (`sync_log`). |
| Tombstones | Not needed yet; no deletes exist. Add an `op` column to `sync_log` the day a delete feature exists. |
| Transactions | Done (one transaction per operation). |
| Local backup and restore | Different on a cache-style database: the server is the backup. A copy before each local migration is added (section 12). |
| Initial migration to cloud | Moot: the first snapshot is the "migration". |
| Bidirectional, incremental sync, outbox, dedup, idempotency, conflicts, retries | Designed in `OFFLINE_SYNC.md`; ids and feed built. |
| Tenant isolation | Done. |
| Cloud backup and restore, account recovery | Gap (roadmap 1.6, DECISIONS 15). |

## 3. Proposed system architecture

```mermaid
flowchart LR
  subgraph Phone["Doctor's phone / browser"]
    UI["Flutter app<br/>screens + ClinicStore"]
    DB[("Local SQLite<br/>encrypted cache + outbox")]
    UPD["Updater<br/>manifest, downloader, patcher, installer"]
    LIC["Licence guard<br/>lease check, trusted time"]
    KS[["Android Keystore<br/>device key, refresh token"]]
    UI --- DB
    UI --- LIC
    LIC --- KS
    UPD --- KS
  end
  subgraph Server["Spring Boot server (one deployment)"]
    API["Clinic API /api/**"]
    LICS["licensing<br/>lease, devices, tokens"]
    POL["appupdate<br/>releases, policy"]
    ADM["admin API /admin/api/**<br/>separate security chain"]
    DBM[("MySQL<br/>clinic data + control data")]
    API --- DBM
    LICS --- DBM
    POL --- DBM
    ADM --- DBM
  end
  subgraph Files["Artifact storage (static, public, signed)"]
    ART["APKs, patches,<br/>release manifest"]
  end
  subgraph CI["GitLab CI"]
    BUILD["test, build, sign, make patches,<br/>sign manifest, upload"]
  end
  Admin["Admin web app<br/>(owner's phone)"]
  UI -->|HTTPS| API
  LIC -->|lease, policy| LICS
  UPD -->|signed policy| POL
  UPD -->|Range GET| ART
  BUILD --> ART
  BUILD -->|register release: STAGED| ADM
  Admin -->|MFA + step-up| ADM
```

Principles:
1. **The server is the only authority** for who may use the product and which builds may run. The device holds a
   signed, expiring *lease*, never a flag it can edit.
2. **Three separate keys, three separate places**, so one leak does not give everything:
   | Key | Signs | Lives in |
   | --- | --- | --- |
   | Android release key (exists) | The APK; enforced by Android itself | Protected CI variables, owner's offline backup |
   | Update key (new, Ed25519) | The release manifest and patch hashes | Protected CI variables only |
   | Licence key (new, Ed25519) | Leases and the policy document | Server only |
   A stolen server cannot ship a malicious APK (it lacks the first two). A stolen CI variable cannot forge a lease.
   The app embeds the two public keys, each with a key id and room for a second key, so a key can be rotated.
3. **Static files for bytes, the server for decisions.** APKs, patches, and the manifest are static signed files on
   cheap storage. Who may install what, and when, is a small signed JSON from the server. The admin never edits files.
4. **One new module per concern**, all in the existing monolith: `licensing`, `appupdate`, `admin`, `config`. No
   microservice and no plugin system (AGENTS).
5. **Additive only.** The clinic API, the cookie sessions, and the web client keep working unchanged.

## 4. Technology recommendations

| Concern | Recommendation | Why | Alternatives rejected |
| --- | --- | --- | --- |
| Signing and tokens | Ed25519 signatures; compact JWS (EdDSA) for leases and policy | Built into the JDK; small; offline-verifiable; standard format, no home-made crypto | RSA (larger, slower), HMAC (the secret would have to be in the app) |
| Native sign-in | Short-lived access token (15 min) + rotating refresh token, held by the app in Android Keystore-backed storage. The web keeps cookie + CSRF. | Offline-capable device identity, revocable per device, no cookie in memory | Cookie only (cannot be revoked per device, lost on restart) |
| Device binding | A Keystore key pair per install; its public key is registered; refresh and lease requests carry a signature | A stolen refresh token alone is useless; replays fail | Hardware IDs (not available, privacy-hostile) |
| App attestation | **Not Play Integrity.** Check the app's own signing certificate in native code and report it. | Play Integrity needs Google services, a Cloud project and Play distribution; Google's terms exclude Syria (D23). | Play Integrity (blocked by availability and terms) |
| Local database | `drift` over SQLite, SQLCipher on Android (as designed in `OFFLINE_SYNC.md`) | Already approved; typed migrations | `sqflite` (no web) |
| Secure storage | Android Keystore through a maintained Flutter wrapper; chosen at implementation after checking maintenance and licence | Keeps tokens out of plain files | Shared preferences (plain text) |
| Background work | `workmanager` (WorkManager) for sync, lease refresh, and update downloads | Survives app close and reboot; battery-aware constraints | A custom service |
| Download | Own downloader: HTTP `Range`, a journal of verified chunks, WorkManager, exponential backoff with jitter | Per-chunk verification and exact resume; the system `DownloadManager` resumes but cannot verify chunks | `DownloadManager` alone |
| Delta tool | Decide after measuring: `zstd --patch-from`, HDiffPatch, and a file-by-file (decompress before diff) method on two real APKs | Public evidence is vendor-made or not about Flutter APKs ([patch tools](#references)) | Choosing now, by reputation |
| Admin MFA | Authenticator-app codes (TOTP) with recovery codes first; passkeys second | Simple and offline; Spring Security 7 has passkeys but a known serialization problem with persisted sessions was reported ([passkeys](#references)), so verify before relying on it | SMS codes (cost and unreliability in Syria) |
| Admin client (D79) | A separate Android APK: a second Flutter app in the repository, its own application id, a private download link | The owner's decision. Mitigation for a powerful app in an installable file: it holds no secret, keeps its token in memory only, and asks for the password and the authenticator code at each opening. | A web app installed from the browser (the earlier recommendation) |
| Artifact storage | Static object storage with `Range` support and no download fee. Candidate: Cloudflare R2 (10 GB free, no egress fee as of the page read). Fallback: GitLab package registry. | GitLab Pages replaces the site each deploy (F7) and its size cap needs checking. Whether the owner can open an account from Syria is **unverified**. | Keeping history on Pages |
| Rate limiting | A small filter in the app, plus the reverse proxy's limits | Public policy endpoint and token routes need protection | A paid gateway |
| Secrets at rest (assistant key, D43) | Envelope encryption: AES-GCM with a master key from the server's environment; the admin app can set, never read, the secret | D43 asks for runtime-changeable provider settings | Plain text in the database |
| Monitoring | Spring Actuator + Micrometer, internal only; an external uptime check; logs without patient data | Smallest set that finds an outage | A paid APM, which would also receive patient data |
| Crash and failure reports | Own minimal update-failure and error codes, no records | Third-party crash services would receive health data (AGENTS) | Sentry-style SDKs |

Reuse policy: no crypto primitive is written by hand. Library versions, maintenance, and licences are checked
when each stage starts, and downloads are approved first (the machine and the connection are limited).

## 5. Database and API design

All new tables are control data. None holds patient data. IDs are `CHAR(36)` UUIDs as in the existing schema.

```
clinic_license      clinic_id PK/FK, status (TRIAL|ACTIVE|SUSPENDED|EXPIRED|REVOKED), plan,
                    trial_ends_at, valid_until, offline_grace_days NULL (override), enforcement NULL
                    (READ_ONLY|BLOCK, override), version, updated_at
license_event       id, clinic_id, type, from_status, to_status, reason, admin_id, at     (append-only history)
device              id, clinic_id, account_id, public_key, label, platform, status (ACTIVE|REVOKED),
                    first_seen_at, last_seen_at, last_build, key_id
refresh_token       id, device_id, token_hash, family_id, issued_at, expires_at, replaced_by, revoked_at
lease_issue         device_id, lease_seq, issued_at, expires_at         (highest seq per device is current)
app_release         build PK (the version code), version_name, channel (STAGING|PRODUCTION), status
                    (STAGED|PUBLISHED|PAUSED|DEPRECATED|REVOKED), rollout_percent, mandatory_at NULL,
                    notes_ar, released_at, manifest_sha256
app_policy          channel PK, min_build, kill_switch, kill_message, maintenance_until, maintenance_message,
                    trials_end_at NULL (global cut-off), offline_grace_days, version
feature_flag        key, scope (GLOBAL|CLINIC), clinic_id NULL, enabled, value_json
remote_config       key, scope, clinic_id NULL, value_json, updated_by
admin_user          id, username, password_hash, totp_secret_enc, role (SUPER_ADMIN now), status, created_at
admin_audit         seq, admin_id, action, target_type, target_id, before_json, after_json, ip_hash, at,
                    prev_hash, hash                                       (hash chain, append-only)
update_event        id, device_id, from_build, to_build, step, reason_code, bytes, at   (90 day retention)
```
Notes:
- `accounts` gains `session_epoch`. `SessionStamp` already ties a session to a digest; mixing the epoch into it lets the
  admin end every session of an account by bumping one number. No session store is needed for that (F6).
- Admin identities are **not** rows of `accounts`. A clinic account and an administrator are different principals with
  different rules (D61 keeps the twelve-character password rule for super-admin accounts).
- Release facts (artifact files, sizes, hashes, patch edges) live in the signed manifest produced by CI, not in the
  database. The database holds only the *decision* about a release (status, rollout, mandatory time).
- The migrations are numbered from V19 and each is covered by `MigrationIntegrationTest`.

### API (additive; `openapi.yaml` stays the contract)
Public, small, rate limited, cacheable with `ETag`:
| Route | Purpose |
| --- | --- |
| `GET /api/app/policy?build=&channel=&platform=` | A **signed** document: server time, latest build, minimum build, this build's state, optional or mandatory update with `mandatory_at`, maintenance, kill switch with message, offline grace days, the manifest address. Signing means a captive portal or a man in the middle cannot fake "no update" or "all clear". |
Signed-in, per device:
| Route | Purpose |
| --- | --- |
| `POST /api/devices` | Register a device with its public key (after a normal sign-in). |
| `POST /api/auth/token` and `/refresh` | Native sign-in and rotating refresh; reuse of an old refresh token revokes the family. |
| `POST /api/license/lease` | Returns a fresh signed lease; the request carries a device-signed nonce. |
| `GET /api/license/status` | Human-readable licence state for the app's screens. |
Admin (separate base path and security chain, see section 10):
| Route | Purpose |
| --- | --- |
| `/admin/api/clinics`, `/{id}/license` | List; create, activate, extend, suspend, revoke, set trial. |
| `/admin/api/devices`, `/{id}/revoke` | List a clinic's devices; revoke one. |
| `/admin/api/accounts/{id}/sessions/revoke` | End all sessions (epoch bump + refresh tokens). |
| `/admin/api/releases`, `/{build}/publish`, `pause`, `revoke`, `mandatory` | Promote and control a release. |
| `/admin/api/policy`, `/flags`, `/config` | Minimum build, kill switch, maintenance, trial cut-off, flags, config. |
| `/admin/api/audit`, `/stats/versions`, `/stats/updates` | Audit log; versions in use; update outcomes and failure reasons. |

Every request from the app carries `X-Clinics-Build` (and the web client its build). The server then answers
`426 UPGRADE_REQUIRED` with the policy for a revoked or below-minimum build, which closes F5. `/api` stays unversioned;
a `/api/v2` prefix is added only for a change that old clients cannot read, and the minimum-build rule retires old ones.
Because Jackson rejects unknown fields, deploy the server before the apps that send new ones.

## 6. Licence enforcement on the server

Licence enforcement belongs where `ActiveMembershipFilter` already stands: one more filter after it resolves the clinic and
checks the licence state:
| State | Behaviour |
| --- | --- |
| TRIAL, ACTIVE | Normal. |
| EXPIRED, SUSPENDED | Per `enforcement`: **READ_ONLY** (D48's default: reads allowed, writes refused with `LICENSE_READ_ONLY`) or **BLOCK** (everything but sign-out and data export refused). Since 2026-12-20 an EXPIRED clinic is READ_ONLY only for `expiredReadOnlyDays` (the owner's setting, default 30), then BLOCK, unless the clinic has an explicit enforcement; SUSPENDED is BLOCK. |
| REVOKED | BLOCK; every device lease is invalid at its next renewal. |
Data is never deleted by a licence change. Work made under a still-valid lease is accepted even if the licence ended
meanwhile (section 9).

## 7. Security threat model

Assets: patient data; the licence decision; the integrity of what gets installed; the admin's power (kill switch, mass revoke);
the three signing keys.

| # | Threat | Attacker | Mitigation | Residual |
| --- | --- | --- | --- | --- |
| T1 | Change the phone's date to extend a trial or lease | Clinic staff | Trial and expiry are server dates inside a signed lease. The app keeps a high-water mark of the latest trusted time and uses the monotonic clock within a boot. A clock moved backward is detected and forces an online check. | Moving the clock *forward* only shortens the user's own time. On a rooted phone the stored mark can be edited. |
| T2 | Clear app data or reinstall to restart a trial | Clinic staff | The trial belongs to the clinic on the server, not the device. A reinstall must sign in and cannot get a second trial. Clinics are created only by the owner (D48). | None for the trial. The device record count rises; the admin can cap and revoke devices. |
| T3 | Edit the local SQLite file or settings | Clinic staff | The database is encrypted (key wrapped by Keystore and the PIN, D78). The licence is a signature check, not a database value. Edits to cached data are corrected by the next sync; the server validates every replayed write. | Someone who edits their own cached view only affects their own phone until sync, where validation applies. |
| T4 | Restore an old backup or old lease | Clinic staff | Android auto-backup off (F4). Lease carries `lease_seq`; the device keeps the highest seen in Keystore-protected storage; the server refuses an older one. Old data replays idempotently. | Restoring files on a rooted phone. |
| T5 | Go back to an old app version | Clinic staff | Android refuses a lower `versionCode` without uninstalling. The server refuses revoked and below-minimum builds (`426`). The lease carries the minimum build. | An old build used fully offline until its lease ends (bounded by the grace days). |
| T6 | Stay offline on purpose | Clinic staff | The offline window is bounded by the lease (default 7 days, D78; central override). After it the app opens only the "connect to verify" screen. | Up to one lease length of free use. This is the accepted price of offline operation. |
| T7 | Reuse an expired or stolen token | Thief, other clinic | 15 minute access token; rotating refresh with reuse detection; device key signatures; clinic id checked on every request (existing). | Within 15 minutes of theft before revocation. |
| T8 | Repackage or patch the app to skip checks | Skilled attacker | Android signature checks stop a modified APK from *updating* the real app. Obfuscated release builds (F8), runtime check of the signing certificate. Server-side authority means the patched app still cannot read or write server data without a valid account, licence, and device. | A patched copy can show cached data offline, without the lease check. See "Limits". |
| T9 | Tampered update or patch (man in the middle on weak networks) | Network attacker, rogue Wi-Fi | HTTPS; manifest signed by the update key; per-chunk and whole-file SHA-256; Android verifies the APK signature again at install. The policy document is signed too. | None known beyond key theft. |
| T10 | Leak of a signing key | Insider, CI breach | Separate keys; protected variables; a second public key pre-embedded for rotation; APK signature scheme with key rotation lineage prepared. | Losing the APK release key still means reinstall for everyone (D31 warns). |
| T11 | A stolen or phished admin phone | Thief | Strong password, MFA, short sessions, step-up MFA for destructive actions, typed confirmation, a count of affected devices shown first, an audit trail, and an emergency way to revoke admin sessions from the server. | A thief who also holds the unlocked phone and the MFA device. |
| T12 | A mistaken kill switch or mass revoke | The owner | Two-step confirm; the effect is a message and a lock, never a wipe; a global switch can be set to expire; every action is audited and reversible by re-enabling. | A short outage. |
| T13 | Cross-clinic data access | Any signed-in user | Unchanged: clinic id on every record, permission checks, existing isolation tests. New tables follow the same rule and add tests. | None known. |
| T14 | Denial of service on public routes | Anyone | Rate limits; the policy document is small and cacheable; the app never blocks on a failed check. | A large attack on a small host. |
| T15 | Data exposure through telemetry or logs | Insider, provider | Update and error events carry codes and build numbers only. Raw addresses are hashed; 90 day retention. | None known. |

### Limits of protection (stated plainly)
- A phone that is **rooted, or running a modified system, or hosting a patched app**, can be made to show whatever the attacker likes
  on that phone. No client-side defence is unbreakable, and none is promised.
- While a phone is **offline**, the server cannot act. The lease length is the maximum exposure. The owner chooses it.
- What the design does guarantee: the server never grants access on the device's word, a stolen or copied device cannot talk to the
  server after revocation, and the casual methods the owner listed (date, clearing data, reinstalling, SQLite, settings, old backups,
  old versions, staying offline, expired tokens) end at the lease boundary.
- This is a **deterrent plus bounded damage**, which fits a product sold to small clinics. It is not copy protection.

## 8. Update distribution strategy

### The Android facts that shape it (checked 2026-12-17, see references)
- Without Google Play there is no store-managed delta. Google's own results: bsdiff alone cut updates by 47 percent on average,
  and a file-by-file method that decompresses entries first cut more.
- An update installs only if it carries the same signature and a higher `versionCode`. The app's data is kept.
- The app can build the new APK on the phone from the installed APK plus a patch, then give it to the system installer.
  The signature covers the whole file, so the rebuilt APK must be **byte-identical** to the one CI signed; the hash check proves it.
- Installing needs the system's consent. A silent update is possible only under conditions that the platform documents
  (the installing app is the installer, a recent target API, the session asks for no user action). The exact conditions were not
  retrieved. **Plan for one confirmation tap; treat silent install as a bonus to verify on a real phone.**
- Android 11+ restricts the installer: the app must declare `REQUEST_INSTALL_PACKAGES`, and the user allows "install unknown apps"
  once for it.

### How big can a patch be? (an honest answer)
A Flutter release APK is mostly a few large files. The compiled Dart code (`libapp.so`) is regenerated whole whenever the code
changes, and it contains addresses that shift with any edit, so a byte diff is rarely a tiny fraction of it. A text or resource-only
change patches very small; a code change might not. The owner's example (70 MB to 2 MB) is plausible for some releases and
**must not be promised** before measuring. The documented example in RELEASES.md has a 21 MB APK, so the full download is already modest.
The measurement spike (stage P8a) builds two consecutive real release APKs and compares: raw `zstd --patch-from`, HDiffPatch,
and a file-by-file method, with native libraries stored uncompressed in the APK so diffs line up. The result decides the tool
and whether a patch is worth shipping at all (the rule: do not ship a patch that is larger than about 70 percent of the full
compressed APK).

### Release pipeline (replaces the single `pages` job)
```mermaid
flowchart TD
  A["Tag vX.Y.Z (or manual run)"] --> B["Analyze + backend tests + Flutter tests"]
  B --> C["Build signed arm64 APK<br/>build number = pipeline id"]
  C --> D["Make patches from the last N supported builds<br/>skip a patch that is not smaller"]
  D --> E["Hash chunks, build manifest,<br/>sign with the update key"]
  E --> F["Upload to artifact storage"]
  F --> G["Register release as STAGED on STAGING<br/>(admin API, CI token)"]
  G --> H["Staging checks:<br/>install, update from N-1, N-2, rollback refusal"]
  H --> I{"Owner approves<br/>in the admin app"}
  I -->|publish| J["PRODUCTION: PUBLISHED, rollout %"]
  I -->|reject| K["Stays STAGED, never reaches users"]
```
- **Versions:** `versionCode` = the pipeline number (kept; it only grows, as Android needs); `versionName` from the tag. A release
  is never edited; a fix is a new build.
- **Environments:** *development* is local. *Staging* is a second server instance with its own database and address, and an APK
  with a different application id suffix, so it installs beside the real app. *Production* is the real one. The policy has one
  row per channel, so staging decisions never touch production. At zero budget, staging can share the production machine as a second
  container group with its own database user and no real data; this is weaker than a separate host and is stated here as the compromise.
- **Approval:** a tag builds and stages; only the admin app publishes. A push to `main` no longer reaches anyone (closes F1).
- **CI cost:** a release job is 15 to 25 minutes of the 400 free; patches add a few. Releases should be batched; the job already
  fails safely when a variable is missing.
- **Artifacts:** kept in object storage, not on Pages (F7), with every supported build and its patches. The download page and its QR
  stay at the same permanent address (D36) and always offer the production full APK.
- **Changelog:** the release record holds an Arabic note; CI proposes it from the commit titles, the owner edits it before publishing.

### The release manifest (signed, static)
Contains, per build: version, build number, channel, `minSdk`, full-APK size, SHA-256, chunk size and the chunk hash list, and the
list of **edges**: `{from, to, size, sha256, chunk hashes, tool}`. The signed policy points to it. The manifest lists every
artifact; it does not say who may install it. That is the policy's job, so a leaked manifest changes nothing.

### On the phone
1. **Check** (start, return after 6 hours, from المزيد, and when the policy header changes): fetch the signed policy; verify the
   signature; compute this build's state. A failed or unverifiable check never blocks (kept from D31). Only a verified policy can block.
2. **Choose the path.** Treat the full APK and each patch edge as edges in a tiny graph; pick the lowest total bytes from the installed
   build to the target (a direct patch, a chain, or the full file). A chain is allowed only when each intermediate hash verifies.
3. **Download.** WorkManager with a network constraint (a "Wi-Fi only" setting for large files). Fixed-size chunks with `Range`; a journal
   records which chunks verified; a restart, a reboot, or a lost connection resumes at the first missing chunk and never re-downloads a
   verified one. Retries use exponential backoff with jitter, capped, then WorkManager reschedules. The file lives in app storage, not cache.
4. **Verify.** Each chunk against the manifest; then the whole file; the manifest signature was checked first. A mismatch discards only
   the bad chunk, and after repeated failures the update reports a reason code.
5. **Apply** (patch): read the installed APK, write the new APK to a temporary file, verify its SHA-256, delete the temporary file on any error.
6. **Install** through the system installer, with the user's confirmation. The old app keeps working until the install succeeds.
7. **After install:** the new version starts, runs its database migration with a copy of the file kept first (section 12); a failed install
   or migration reports a code and leaves the old data readable.
8. **Show:** the size, the percent, and the remaining bytes, from the manifest. A low-storage check runs before starting.
9. **Failure ladder:** retry; fall back from a patch to the full APK; if installing fails, show the system's reason and keep the app usable
   (unless mandatory). Mandatory and offline: the app opens only the "connect to update" screen. No data is deleted by any step.

Stage P7 delivers steps 1 to 9 with the full APK only; stage P8 adds the patch. If the measurement shows little gain, P8 may never ship, and
the product still has a robust updater.

## 9. Offline licensing strategy

### States of an installation
```mermaid
stateDiagram-v2
  [*] --> Unlicensed: fresh install
  Unlicensed --> Active: online sign-in, device registered, lease issued
  Active --> Active: sync renews the lease (when under half left)
  Active --> LeaseExpired: offline past the lease
  LeaseExpired --> Active: online check succeeds
  Active --> ReadOnly: licence expired or suspended (enforcement READ_ONLY)
  Active --> Blocked: licence revoked, device revoked, build revoked, kill switch
  ReadOnly --> Active: owner extends
  Blocked --> Active: owner restores
```
Local data survives every state. In `LeaseExpired`, `ReadOnly`, and `Blocked` the data is encrypted and unreadable by the app until the
state clears, except export where the owner allows it (decision Q3).

### The lease
A JWS signed with the licence key, containing: clinic, account, device, `status`, `valid_until`, `lease_seq`, `issued_at` (server time),
`expires_at`, `min_build`, `offline_grace_days`, `feature flags`, and a key id. It is renewed on every successful sync when under half
its life remains, so a clinic that uses the internet at all never notices it.
- The default lease is **7 days** (D78). The owner can change the number centrally (per policy, per clinic), between 1 and 30.
- Verifying it needs no network: the embedded public key, the device id, and the time check.
- **Trusted time.** At each successful contact the app stores the server time, the monotonic clock, and the boot counter. Offline, "now" is the stored server time plus the
  monotonic time elapsed in the same boot. After a reboot, now is the largest of the device clock, the last trusted time, and the highest time ever seen. A device
  clock below that mark is treated as tampering and requires an online check.
- **Work under a lease is never lost.** Each queued operation records the `lease_seq` it was made under. The server accepts a replayed
  operation if that lease was valid when it was issued and the operation falls inside its expiry, even if the licence ended after.
  Operations made without a valid lease cannot exist, because the app refuses to edit when the lease is expired. This reconciles "stop the use"
  with "never lose data".

### Trial and expiry
- A trial is a licence status of a clinic, with a server end date (proposal: 30 days; the owner decides).
- **Global cut-off:** `trials_end_at` in the policy. The effective trial end is the earlier of the clinic's own date and the cut-off, so the owner can
  end all trials at once, centrally, "after a month or two".
- Extending one clinic changes only that clinic's `valid_until`. Every change is a `license_event` and an `admin_audit` row.
- Without a valid account or licence the app only shows sign-in; there is no self-registration (D48). A demo build is not a trial (F9).

### Subscription readiness
`clinic_license.plan` and `valid_until` already model a subscription. Billing, invoices, and payment providers are **not** built now. The state machine does not
change when billing is added; only who sets `valid_until` changes (a webhook instead of the owner).

### Revocation
- **Licence:** takes effect at the next policy or lease contact; the server answers writes immediately.
- **Device:** server marks it REVOKED; its refresh token family dies; at its next contact the app deletes the local database. A lost phone is also bounded by the lease and the lock.
- **Build:** `426` from the server, and `min_build` in the lease.
- **Account sessions (web):** bump `session_epoch`.
The effect on a phone that never connects is nil until its lease ends. That is the stated limit.

## 10. Admin app architecture

- **Form (D79):** a separate Android APK, a second Flutter app in the repository with its own application id, reusing the design kit and the API client. It is not on the public download page.
- **Identity:** `admin_user`, separate from clinic accounts; one `SUPER_ADMIN` now (the owner). Roles for support or billing staff are possible later
  and are not built (avoid overengineering).
- **Sign-in:** a long password (the twelve-character rule, D61) + TOTP, recovery codes stored hashed, a lock on failures. Passkeys later.
- **Session:** its own security filter chain under `/admin/**`. No cookie and no servlet session: an opaque bearer token, stored hashed in `admin_session`, 15 minute idle timeout, revocable, and unable to be mistaken for a clinic session.
- **Step-up:** destructive actions (kill switch, revoke a group of versions, revoke a clinic, wipe a device) ask for a fresh code, a typed word, and show the number affected first.
- **Audit:** every write appends a hash-chained `admin_audit` row with who, what, before and after, and when. The chain lets a gap be noticed.
- **Screens (phone first):** clinics (licence, devices, last contact, build in use); releases (promote, pause, revoke, mandatory, schedule); policy (minimum build,
  kill switch, maintenance, trial cut-off, grace days); flags and config; assistant provider settings (D43); audit; version adoption and update outcomes.
- **Limits of the "last contact and build" data:** it is what devices report when they connect; an offline phone appears stale.
- **Bootstrap:** the first admin is created from the server's command line with a one-time token, never from a public endpoint.
- Nothing in the admin app holds a signing key or a database credential.

## 11. Testing strategy

Principles (AGENTS): consequential behaviour, no tests that mirror the code, MySQL for server tests, real SQLite for client tests, a real Android phone for the offline and update stages.

| Layer | Tooling | Covers |
| --- | --- | --- |
| Server integration (MySQL `clinics_test_*`) | Existing suite | Licence state machine, enforcement per state, lease signing and replay refusal, device revoke, refresh rotation and reuse, policy evaluation for every build state, clinic isolation of the new tables, admin MFA and step-up, audit chain continuity |
| Client unit | `flutter test`, a fake clock, a fake HTTP server | Trusted time and rollback detection, lease verify, policy evaluation, path selection, downloader resume, backoff, chunk and whole-file verification |
| Pipeline | Scripts run in CI on tiny fake APK pairs | Patch generation and apply round trip; corrupted and truncated patches; wrong signature; manifest without a valid signature; a patch that is larger than the file is skipped |
| On a real phone | Airplane mode, killing the app, reboot | Download resume across all three; install; failed install; rollback refusal; offline expiry |
| Browser | Existing connected-browser job | Admin web flows and public policy |

Scenarios of requirement 14:
| # | Scenario | How it is tested |
| --- | --- | --- |
| 1 | Internet lost during download | Fake server that cuts the connection at a chosen byte; then a real phone |
| 2 | App closed or phone rebooted during download | Real phone; the journal resumes at the first unverified chunk |
| 3 | Install fails | Installer returns a failure code; the old app and data are intact |
| 4 | Corrupt or modified package | Flip a byte per chunk, per file, per signature; each is refused and reported |
| 5 | Install an old version | Android refuses; server returns `426`; both checked |
| 6 | Optional becomes mandatory | Admin changes policy; the app (online) shows the blocking screen on its next check |
| 7 | Revoke a build or an account | Server and device behaviour for each; the device cannot sync afterward |
| 8 | Trial ends | Server date passes; global cut-off; per-clinic extension |
| 9 | Device date changed | Fake clock moved back and forward, in and out of a reboot |
| 10 | Data deleted and reinstalled | Same clinic cannot restart a trial; device re-registers; snapshot restores data |
| 11 | Lease ends while offline | Locked screen; local data intact; unlocks after contact |
| 12 | Server down | App keeps working inside the lease; sync retries with backoff |
| 13 | Database migration fails | A migration that throws: the pre-migration copy is restored and data readable |
| 14 | Network lost during sync | Existing designed test: crash between "sent" and "recorded" repeats safely |
| 15 | Repeated sync requests | Idempotent ids; the same request twice creates nothing twice |
| 16 | Same record edited on two devices | Three-way merge or notice; never a silent overwrite |
| 17 | Restore on a new device | Snapshot after sign-in; outbox empty; device registered |
| 18 | Another clinic's data | Existing isolation tests extended to every new route |

An update is called done only after it has run on a real Android phone (as `OFFLINE_SYNC.md` already requires for sync).

## 12. Cloud migration and synchronization strategy

The approved design in `OFFLINE_SYNC.md` stands. This section only states how the owner's list maps onto it and adds what is missing.

- **Initial migration.** There is no local clinic data to upload today. The first sign-in on a phone downloads the snapshot (built) and then pulls changes.
  Work created offline *before* its first sync waits in the outbox with its own ids and is replayed in order.
- **Background sync, bidirectional, incremental, queue, retries, dedup, idempotency, conflicts:** as in `OFFLINE_SYNC.md`
  (outbox states, backoff, three-way merge for patients, notices for conflicts, no automatic merge of medical history).
- **Silent running and consent:** sync is silent because it moves the doctor's own clinic's data between the doctor's own device and
  the clinic's server. The privacy notice and terms (roadmap Phase 5; legal review is pending item 16) must say so before real patient data is held.
- **Account ownership and isolation:** `clinic_id` on every record, checked on the server (exists).
- **Secure transfer:** HTTPS only; Android cleartext traffic is disabled in release builds (debug alone allows it today).
- **Local database safety:** a copy of the encrypted file before every local migration; if the migration throws, the copy is restored and the app asks for the other
  update; the copy is deleted after the new version has started successfully. Migrations are additive (expand, then contract in a later release), and each is tested by
  upgrading from the previous two schemas. Android auto-backup stays off (F4) so patient data does not leave through the OS.
- **Compatibility across app versions:** the minimum-build rule keeps the supported window small (proposal: the current build and the two before). The server
  accepts the older requests of that window; a breaking change gets a new path prefix and a new minimum build.
- **Backup is not sync (requirement 12).** Backups are the server's job, separate from sync, and protect against deletion and corruption that sync would copy:
  daily encrypted database dumps off the host, and binary logs if the host allows point-in-time recovery; a per-clinic export; a **timed restore drill**
  before real data (already in Phase 5). Proposal for targets, to be agreed: lose at most 24 hours at first, restore within a working day. The copy is
  encrypted before it leaves the host, and the key is kept apart from the copy.
- **Restore a lost or changed phone:** sign in online, device registered, snapshot, done. The owner can revoke the lost device so it cannot sync and wipes at its next contact.
- **Account recovery (F10):** at this size, **owner-assisted** recovery: the doctor contacts the owner, who verifies identity outside the app, and the admin app issues
  a one-time reset (which bumps `session_epoch` and revokes devices). A text-message or WhatsApp code can be added when a provider exists (pending item 15).
- **Encryption at rest on the server:** disk or volume encryption at the host plus encrypted backups. Field-level encryption of selected columns is not recommended now: it adds key
  management and breaks search and statistics for little gain over the host-level controls. Revisit at hosting selection.
- **SaaS items:**
  | Item | Position |
  | --- | --- |
  | Central authentication | Exists for the web; native tokens added (P6). SSO is not needed. |
  | RBAC | Exists (permission keys). |
  | Multi-tenancy | Exists as shared schema by clinic. An organization level above clinics is added only when one doctor with several clinics is built (D55). |
  | Subscription management | Licence model in P2; billing later. |
  | API versioning | Path prefix on a breaking change; minimum build for the rest. |
  | Rate limiting | P4 for the public and token routes; general limit in P9. |
  | Secret management | Environment now; envelope-encrypted runtime settings for the assistant key (D43); a managed vault is overkill at one host. |
  | Encryption in transit and at rest | TLS; host-level disk encryption; encrypted backups. |
  | Logging and monitoring | Health, metrics, uptime check, no patient data in logs (P9). |
  | Disaster recovery, automated backups | Roadmap 1.6, P9. |
  | Scalability | One instance suffices for the pilot; before a second instance, move sessions to the database (Spring Session JDBC) and take licence and policy caches from the database. |
  | Data privacy | Minimum data in public pages, no records in telemetry, legal review pending. |
- **Never in the user's app:** database credentials, the licence key, the update key, any administrative credential, or the assistant provider key. The app calls the API only.

## 13. Implementation roadmap

Each stage is independent, testable, and ends with what was actually checked. Order follows AGENTS: server first, screens only from approved designs (D53).
Sizes: S, M, L, no dates. Stages P2 to P5 run on the server and the pipeline and do not wait for the device-side sync work.

| Stage | What | Size | Needs | Before trial? |
| --- | --- | --- | --- | --- |
| **P0** | Decide and set up the server host, domain, HTTPS origin, backups of the database, and artifact storage. Re-check every free-tier limit. | M (decisions) | Q1 | **Yes (blocker)** |
| **P1** | Android hygiene: `allowBackup=false`, no cleartext in release, flavors dev/staging/prod with distinct application ids, obfuscation, `X-Clinics-Build` header, a release build never `CLINICS_DEMO`. | S | none | **Yes** |
| **P2** | Licence core on the server: `clinic_license`, `license_event`, states, enforcement filter, trial dates, global cut-off, tests. Set by SQL or a command until the admin app exists. | M | P0 for use | **Yes** |
| **P3** | Admin identity and app v1: `admin_user`, MFA, separate chain, `admin_audit`, clinic and licence screens, bootstrap. Takes over roadmap item 1.5. | L | P2; design approved in Figma/prototype (D53, D59) | **Yes** |
| **P4** | Remote policy: `app_release`, `app_policy`, signed `GET /api/app/policy`, `426`, the client policy gate (optional, mandatory, scheduled, minimum, deprecated, revoked, maintenance, kill switch), admin controls. Replaces `update-policy.json`. | L | P2, P3 | **Yes** |
| **P5** | Release pipeline v2: tags, channels, signed manifest, artifact storage, staging, promotion by the admin, release notes. | L | P0, P4 | **Yes** |
| **P6** | Devices, tokens, lease, trusted time, grace, offline lock, device revoke. Built together with the sync device increments (`OFFLINE_SYNC.md` 3 to 7). | L | P2; sync increments | **Yes** (minimal: lease, device list, revoke) |
| **P7** | In-app updater, full APK: resumable chunked download, journal, backoff, verification, system install, progress UI, failure reasons. | L | P5 | **Yes** |
| **P8a** | Delta measurement spike on two real APKs; a short written result. | S | P5 | Soon after |
| **P8** | Delta patches: generation in CI, edges in the manifest, shortest-path choice, apply on the phone, fallback to full. Only if P8a shows a real gain. | L | P7, P8a | **No** |
| **P9** | Operations and SaaS: monitoring and alerts, general rate limiting, automated backups with restore drills, remote config and flags UI, update telemetry dashboards, passkeys, key rotation drill, sessions in the database, billing, organization level. Cloud-sync hardening beyond the pilot. | L, split later | P0 | **No** |

The sync device increments of `OFFLINE_SYNC.md` continue in their own order. Where roadmap item 1.5 (subscription, super admin, read-only
enforcement, runtime assistant settings, admin app) overlaps P2 to P4, this plan replaces 1.5's outline; item 1.6 (backups, restore, export,
monitoring) is absorbed into P0 and P9. The owner's approval updates ROADMAP and DECISIONS.

## 14. Infrastructure and hosting cost estimates

Everything below is an estimate. Prices come from the sources and dates given and from `HOSTING.md`; none was confirmed for a buyer in Syria.
**Whether the owner can create an account or pay with a card from Syria is unresolved for every provider** (D57). A free service may also stop at any time.

| Item | Pilot (trial) | After first sales | Notes and sources |
| --- | --- | --- | --- |
| Source, CI, release page | USD 0 | USD 0 to a paid tier | GitLab free CI: 400 min a month (RELEASES.md). Pages is used only for the permanent download page. |
| Server (app + admin) | About USD 7 a month | About USD 12 or more | The one concrete quote already on file: Hostinger KVM 1, USD 6.49 a month with 24 months prepaid (about USD 156 up front), renewing at USD 11.99 (`HOSTING.md`, 2026-11-30). Render's terms exclude Syria (D57). Not verified: payment from Syria. |
| Database | Included on the same host | Managed MySQL from about USD 5 a month at the low end | `HOSTING.md`: Aiven's cheapest MySQL is USD 5; no free MySQL tier. A single host with a daily encrypted dump is the cheapest honest start. |
| Artifact storage | USD 0 | A few cents | R2: 10 GB free, no download fee, per Cloudflare's pricing page (read 2026-12-17; the page was a cached copy, re-check). A 21 MB APK and a few patches per release for 10 releases is well under 1 GB. |
| Backups off-site | USD 0 to 2 | USD 2 to 10 | Encrypted dumps of a small clinic database are megabytes; the cost is the provider account, not the volume. |
| Domain | About USD 10 to 15 a year (typical price, not checked) | same | Needed for a stable HTTPS origin and for passkeys later. |
| TLS | USD 0 | USD 0 | Automatic certificates through the reverse proxy already sketched in `deploy/pilot/Caddyfile`. |
| Monitoring | USD 0 | USD 0 to 10 | A free uptime check; metrics inside the server. |
| Assistant model (D23, D43) | Free dev tier, fictional data only | Provider unresolved | Separate decision. |
| Automatic WhatsApp reminders (D47) | n/a | Provider pending | Separate. |
| **Total, indicative** | **About USD 8 a month plus a domain** | **USD 15 to 40 a month** | The pilot figure is the only one that rests on a quote the owner already has. The budget is currently zero out of pocket (AGENTS): even USD 8 needs the owner's decision. |

What stays free regardless: the update pipeline logic, signing, and policy; the owner's phone and the web admin app.

## 15. Risks, limits, and alternatives

| Risk or limit | Effect | Mitigation or alternative |
| --- | --- | --- |
| No host for the server (D57) | Licensing, policy, admin, and every online step cannot start | Decide the host first (Q1). A local server cannot serve real clinics. |
| Free hosts sleep or pause | Slow first request, a policy fetch that times out | The app never blocks on a failed check; the lease covers offline days. Free hosting remains for demos with fictional data only (`HOSTING.md`). |
| Patch size gain unknown | The promised "2 MB" may not happen for code changes | Measure first (P8a). The full resumable updater is the baseline. Alternative: a paid code-push service (Shorebird) would patch Dart code directly; not recommended here, because it adds a third-party dependency, a recurring cost, and unchecked terms for Syria. |
| Silent install not guaranteed | A user still taps once | Design for one confirmation. |
| Release key lost | Nobody can update | Backup (D31). Prepare APK key-rotation lineage, which Android supports, but test it before relying on it. |
| CI minutes (400/month) | Few releases | Batch releases; patches add minutes; self-hosted runner later if needed. |
| Artifact host unavailable from Syria | Updates fail | Choose and verify the host from Syria before P5; the policy can point to a second mirror. |
| Admin phone theft | Kill switch in a thief's hands | MFA, short sessions, step-up, server-side revoke of admin sessions. |
| A bad policy or kill switch | An outage for every clinic | Two-step confirmation, dry-run counts, expiry timers, instant undo, no wipe. |
| Offline lease length | Free use while offline | The owner's chosen number; default 7 days. |
| Web version cannot be hard-locked | A cached web app may run for a while | Same lease rule (D78: the web is offline-capable only on a personal device, opt in). |
| Backup copies leak | Patient data exposed | Encrypt before upload; keys separate. |
| Legal: privacy notice, terms, consent, data location | Real data cannot be admitted | Pending item 16 (legal review); not an engineering task. Research memo and draft texts: [legal/LEGAL_SYRIA.md](legal/LEGAL_SYRIA.md). |
| Overengineering | Delay | The plan adds no organization tier, no microservices, no billing, no vault, and no field-level encryption now. |
| Local database migration bugs | Data unreadable after an update | Copy before migration, upgrade tests from the previous two schemas, additive changes. |

## 16. Files and modules that will be affected

New:
- Backend packages `licensing`, `appupdate`, `admin`, `config`; Flyway migrations from V19; tests for each; `openapi.yaml` additions.
- Admin client target (a second Flutter web target in the repository, sharing `packages/glass_ui`, `kit.dart`, `api.dart` patterns).
- Client `licence/` (lease, trusted time, lock screens) and `updates/` (manifest, policy, downloader, patcher, installer).
- Android platform code for the package installer and Keystore (`MainActivity.kt` or a plugin).
- `scripts/release/` (manifest builder, patch builder, signer, publisher) replacing `build_pages.py`'s role; tests for them.
- `docs/` updates: `RELEASES.md` rewritten, `OFFLINE_SYNC.md` (lease, devices), `ARCHITECTURE.md`, `DECISIONS.md` (new decisions), `ROADMAP.md` (the order), `STAFF_ACCESS.md` (session epoch).

Changed:
| File or module | Change |
| --- | --- |
| `identity/SecurityConfiguration.java`, `SessionStamp.java`, `ActiveMembershipFilter.java`, `AuthController.java` | A second chain for `/admin/**`; session epoch; licence and build filters; `/me` returns the licence summary; native token routes |
| `identity/ClinicContext.java` | Carries the licence state to the filter |
| `assistant/AssistantConfiguration.java` and properties | Provider settings read from the runtime config store (D43) |
| `sync/*` | Replayed operations check the lease sequence; a later `op` column for deletions |
| `src/main/resources/application.yml` | Policy cache, key locations, rate limits |
| `mobile/lib/update.dart` | Replaced by the new `updates/` module; the policy gate is mounted in `main.dart` and `session_gate.dart` |
| `mobile/lib/api.dart` | Build header, token refresh, `426` handling, lease calls |
| `mobile/android/app/src/main/AndroidManifest.xml` | `allowBackup`, `REQUEST_INSTALL_PACKAGES`, foreground data-sync permission for downloads, cleartext off in release |
| `mobile/android/app/build.gradle.kts` | Product flavors, uncompressed native libraries, release hardening |
| `mobile/pubspec.yaml` | Dependencies for the local database, secure storage, background work, crypto (each checked when its stage starts) |
| `.gitlab-ci.yml` | Tag-driven release, patch, publish, and promotion jobs; `pages` kept only for the permanent download page |
| `mobile/update-policy.json` | Retired |
| `Dockerfile`, `deploy/` | Production variables, key paths, staging profile |

## 17. Decisions the owner must make

1. **Q1, hosting (blocker).** Which host runs the server, from where and how it is paid, given D57? Nothing from P2 on can serve a real clinic without it.
2. **Q2, the admin app's form. Decided 2026-12-17 (D79): a separate Android APK.** It needs its own application id, its own release and update path (the updater of P7 serves both apps), and a private download link instead of the public QR. It stores no password and no secret; its session token lives in memory, so every opening asks for the password and the authenticator code. The earlier recommendation (a web app) is superseded.
3. **Q3, what happens when a licence ends.** D48 says read-only. Should a clinic **always** be able to export its own data, even when blocked? (Recommended: yes, read and export,
   no new writes.) And is `BLOCK` ever wanted, or only read-only?
4. **Q4, release approval.** Today a push to `main` publishes to everyone. The plan changes this to tag, stage, then the owner approves in the admin app. Agreed?
5. **Q5, delta updates before or after the trial.** Recommended: ship the resumable full-APK updater (P7) first, then measure (P8a), then build patches only if the gain is real.
6. **Q6, trial length and offline window.** Proposed: a 30 day trial, a 7 day lease (D78), both changeable centrally. Confirm or change.
7. **Q7, the doctor's PIN recovery.** Owner-assisted reset through the admin app now, an automatic code later. Agreed?

Nothing in this plan may start before the owner approves it. When approved, each decision is added to DECISIONS and ROADMAP is amended.

## References
- Android Developers Blog, [reducing the size of app updates](https://android-developers.googleblog.com/2016/12/saving-data-reducing-the-size-of-app-updates-by-65-percent.html?m=1) (read 2026-12-17).
- Android reference, [`PackageInstaller.SessionParams`](https://developer.android.com/reference/android/content/pm/PackageInstaller.SessionParams): the user-action setting; the full conditions were not retrieved.
- Patch tools: [zstd as a patching engine](https://github.com/facebook/zstd/wiki/Zstandard-as-a-patching-engine); [HDiffPatch](https://github.com/sisong/HDiffPatch/blob/master/README.md) (vendor claims); an [academic comparison](https://suntong30.github.io/assets/pdf/INFOCOM24_MDiffPatch.pdf) of delta tools on APKs.
- [GitLab Pages `Range` request support](https://gitlab.com/gitlab-org/gitlab-pages/-/issues/504) and size limits (older documentation says 1 GB for GitLab.com; re-check the live limits).
- [Cloudflare R2 pricing](https://developers.cloudflare.com/r2/pricing) (a cached copy was read; re-check).
- Spring Security [passkeys](https://docs.spring.io/spring-security/reference/7.0/servlet/authentication/passkeys.html), and a [vendor note on session serialization](https://knowledge.broadcom.com/external/article/432996/using-passkey-with-spring-security-autho.html).
- Project documents: `PRODUCT.md`, `DECISIONS.md`, `RELEASES.md`, `OFFLINE_SYNC.md`, `HOSTING.md`, `STAFF_ACCESS.md`, `ROADMAP.md`.
