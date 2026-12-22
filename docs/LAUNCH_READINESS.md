# Launch readiness: closed Private Beta (fictional data only)

Owner approval: 2026-12-22 (D91). Goal: a closed, safe beta for a few invited Syrian dentists, **fictional patients only**.
No new features beyond what the owner listed, no change to the cloud storage architecture. This file is updated after
every phase: what was done, what was actually tested and where, and what remains. CI is not a substitute for a test on
the real server and a real phone; each phase says which kind of evidence it has.

Evidence kinds: **CI** (GitHub run, a stand-in environment), **SERVER** (checked on the pilot host), **PHONE** (checked on a
real phone by a person), **READ** (code reading only), **OWNER** (an action only the owner can do).

## Starting point (audit of 2026-12-22, commit 0abe06f)

- CI is green at 0abe06f (pilot run 50678193637: 846 server tests, 283 Flutter tests, analyzer clean). Its Deploy job was skipped.
- The pilot server runs an older build (last deploy 024d363; Flyway at V25). V26 to V30 are not applied there.
- The public release `clinics-3` is promoted. Its APK calls `https://3-66-126-226.sslip.io`.
- Pilot disk: replaced by an encrypted 12 GiB volume on 2026-12-20. `encrypted=true` is not yet read back from the console (OWNER).
- Nightly encrypted dump works; a restore drill measured 3 s on 26 rows. The private key lives only on the owner's PC.
- Nothing has been run on a real phone against the real server.

## Phases (ordered by dependency; the owner asked for results after each one before the next starts)

| # | Phase | Covers owner items | Status |
|---|---|---|---|
| 1 | Safe server update: backup verified, restore proven, rollback plan, deploy, verification | 2 | in progress |
| 2 | Access: closed registration with invited doctors, admin account hardening and lock-out | 3, 11 | not started |
| 3 | Beta content: fictional data per trial clinic, warning text, days left in the trial | 4, 6, 7 | not started |
| 4 | Backup completion: key and `.env` custody, failure alert; external monitoring and alerts | 5, 8 | not started |
| 5 | Security checks: dependencies, secrets, vulnerabilities; isolation, permission and suspension tests for every route including diagnosis and treatment plan | 9, 12 | not started |
| 6 | Memory and load test on the 1 GiB host with realistic fictional data | 10 | not started |
| 7 | Real-phone pass of both apps against the real server, then the readiness verdict | all | not started |

## Critical readiness criteria (all must pass before any doctor gets the build)

1. Server at V30 on the pilot, health 200, Flyway rows all successful, anonymous `/api/auth/me` answers 401, `GET /api/app/policy` answers a valid policy. (SERVER)
2. A backup taken immediately before the update, pulled off the host, its checksum verified, and a restore drill from that very dump succeeded. A written rollback plan exists. (SERVER)
3. Registration is closed to the public; only invited doctors can create a clinic. (SERVER)
4. The admin account has an enrolled second factor, its bootstrap password is removed from the host's `.env`, and an outsider cannot lock the owner out. (SERVER)
5. Each trial clinic has ready fictional data; the registration card shows the warning «هذه نسخة تجريبية، يُمنع إدخال بيانات مرضى حقيقيين»; the doctor sees the days left in the trial. (PHONE)
6. A backup failure and a server outage each send the owner an alert that carries no sensitive data; the private backup key and the `.env` exist in a second place. (SERVER, OWNER)
7. Dependency, secret and vulnerability checks are done and their findings fixed or knowingly accepted. (CI plus READ)
8. Isolation, permissions and suspension are tested for every route of the contract, diagnosis and treatment plan included. (CI)
9. Memory under a realistic load is measured on the host; the number of users the 1 GiB host carries is stated from that measurement, not assumed. (SERVER)
10. Both apps pass a manual run on a real phone against the real server: register or invited sign-up, patient, appointment, visit, payment, tooth chart, diagnosis, prescription, a secretary without finance permission, admin suspend, extend, activate by code, release dry run. (PHONE)

## Phase 1: safe server update

Order (nothing is skipped; any failure stops the phase and is reported):

1. Fresh encrypted dump on the host, pulled to the owner's PC, checksum verified.
2. Restore drill **from that dump**, on the host into a scratch database (row counts match live, scratch removed).
3. Written rollback plan (below), including where the previous jar and the old volume are, and the exact restore command.
4. Deploy 0abe06f by the manual `pilot` workflow with deploy ticked. Registration stays closed on the host (`CLINICS_REGISTRATION_ENABLED=false`), which is also the safe default (Phase 2 decides how doctors get in).
5. Verify on the host: health 200 over https, Flyway V26 to V30 all `success`, anonymous `/api/auth/me` is 401, `GET /api/app/policy` for build 3 answers, nothing sensitive in the logs.
6. Register build 3 (`clinics-3`) with the release token; confirm it is STAGED and not published.
7. A final dump after the update.

Rollback plan: before the deploy the jar `clinics.jar.previous` is kept by the pipeline; the database goes back from the dump of step 1
(Flyway has no undo, so a failed migration is repaired by restoring that dump into the database and starting the previous jar). The
unencrypted snapshot `snap-0db91cf130a231ba4` and the detached old volume `vol-027f5eb96b39d7eb8` stay until the owner approves deleting them.

Status log of Phase 1 is below and is filled as each step finishes.

## Log

- 2026-12-22: file created; Phase 1 started (owner approval D91). Nothing deployed yet.
