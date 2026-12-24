# Closed beta: phases 6 and 7

The last two phases before invited dentists get the app (D91). Status and evidence are logged in
[LAUNCH_READINESS](LAUNCH_READINESS.md). Numbers marked **proposed** are not approved yet.

## Before phase 6: close phase 5

**Done 2026-12-24** (deployed, findings accepted), except the optional non-root app container.

1. The owner starts the pilot instance in the AWS console.
2. Fresh backup, pulled to the owner's computer, and a restore drill (`scripts/Pilot-Backup.ps1`).
3. Deploy `feature/beta-phase5` (Tomcat 11.0.30) with the owner's approval; check health, Flyway, sign-in, and that
   the Healthchecks server check is green again.
4. Container images (criterion 7): pull current `caddy:2`, `mysql:8.4`, `eclipse-temurin:21-jre` in the same window,
   rerun the `security` workflow, and write down the findings that remain, with why each is accepted. The owner signs off.
5. Optional in the same deploy: run the app container as a non-root user.

## Phase 6: how many users the server carries (criterion 9)

**Question to answer:** does the 1 GiB `t3.micro` hold the expected clinics, and where does it stop?

Known at idle (2026-12-22): server 198 of 512 MiB, database 94 of 450 MiB, disk 62 %, 2 GiB swap. The limits in
`compose.yaml` are estimates that together exceed 1 GiB.

**Load (proposed):** the owner expects up to 100 users. Assume 25 active at the same moment at peak, one action every
5 to 15 s. Run steps of 10, 25, 50 and 100 active users, 10 minutes each, stopping early on a stop condition.

**Mix (proposed, fictional data only):** mostly reading (patient search, today's appointments, a patient's record),
some writing (new patient, appointment, visit, payment, prescription), and the policy check at app start.

**How**
- A small script in a manual GitHub workflow (tool pinned by version and checksum), so the owner's slow connection
  does not distort the result. It refuses any host but the pilot.
- Test clinics are created through the admin route with names starting `LOAD-`. Each virtual user signs in once and
  keeps its session (failed sign-ins are limited per address).
- Fresh backup first. Afterwards suspend the `LOAD-` clinics, or restore the backup: patients cannot be deleted yet.
  The owner chooses which.
- On the host, record every 10 s: `docker stats`, `free -m`, swap, disk; in the AWS console: CPU credit balance.

**Stop at once if:** swap keeps growing, a container restarts, 5xx answers appear, or health fails.

**Pass at the expected peak (proposed):** 95 % of answers under 1.5 s, no 5xx, no restart, memory and CPU credits not
steadily falling over the step.

**If it fails:** tune the pool and memory settings and repeat; otherwise move to `t3.small` (2 GiB), which costs more
credits and is the owner's decision (D89).

**Also here:** add a healthcheck to the app container; confirm the nightly backup ran from cron and its check stayed
green; time a backup and a restore with the larger data.

**Result to record:** the measured number of active users the host carries, not an assumption.

## Phase 7: full pass on a real phone (criterion 10)

Run on the deployed server with the build from the permanent link, installed fresh. Fictional data only. Record pass or
fail for each line; a failure is fixed and the line repeated.

| # | Who | Do | Expect |
| --- | --- | --- | --- |
| 1 | Owner | Invite a doctor (`New-BetaClinic.ps1 -WithSampleData`) | PIN shown once; sample data present |
| 2 | Doctor | Install from the permanent link and sign in; change the PIN | Beta warning; days left in the trial |
| 3 | Doctor | New patient, then an appointment (also booking a new name) | Both appear today; warning on the form |
| 4 | Doctor | Visit, payment and a reversal | Balance correct in both currencies |
| 5 | Doctor | Tooth chart, a diagnosis form, a treatment plan item | Saved and still there after reopening |
| 6 | Doctor | Prescription for a patient with an allergy, then cancel it with a reason | Warning shown; cancelled, not erased |
| 7 | Doctor | Add a secretary; sign in as the secretary | No money anywhere (D33) |
| 8 | Both | Cut the network during a save | Clear message; no duplicate after retry |
| 9 | Admin | Suspend the clinic | Doctor and secretary are stopped at once |
| 10 | Admin | Extend the licence; also activate by code | Work resumes; data intact |
| 11 | Admin | Publish a newer build as optional | Update card; download resumes after airplane mode and after closing the app |
| 12 | Admin | Release dry run of a mandatory update | Impact count shown; publishing it blocks until updated |
| 13 | Owner | Dark theme, large font, a small phone | Nothing cut off, right-to-left correct |

The admin's own screens: sign-in with the authenticator, clinic list, expiry dates, the audit entries for the steps above.

## Then: the readiness verdict

Ready to distribute only if all ten criteria in [LAUNCH_READINESS](LAUNCH_READINESS.md) pass. Otherwise list what
failed and what it risks. Before the first invitation also check:

- The pilot instance stays running (stopping it takes the apps down).
- AWS credits and plan expiry cover the trial period.
- The Healthchecks checks are not paused.
- The support WhatsApp number in the admin settings is the right one.
- The doctor is told: beta, fictional data only, what to report and to whom.

## Not part of these phases

Real patient data (needs a lawyer on the Syrian law questions in `docs/legal/`), D93 archive and delete, D92
administrators and fingerprint, offline work, invoices, patient link and online booking.
