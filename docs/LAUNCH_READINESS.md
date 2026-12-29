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
- Pilot disk: replaced by an encrypted 12 GiB volume on 2026-12-20; `Encrypted` read back in the console on 2026-12-22 (key `aws/ebs`, AWS-managed).
- Nightly encrypted dump works; a restore drill measured 3 s on 26 rows. The private key lives only on the owner's PC.
- Nothing has been run on a real phone against the real server.

## Phases (ordered by dependency; the owner asked for results after each one before the next starts)

| # | Phase | Covers owner items | Status |
|---|---|---|---|
| 1 | Safe server update: backup verified, restore proven, rollback plan, deploy, verification | 2 | **done** (SERVER evidence) |
| 2 | Access: closed registration with invited doctors, admin account hardening and lock-out | 3, 11 | **done** (SERVER + PHONE evidence); see the log |
| 3 | Beta content: fictional data per trial clinic, warning text, days left in the trial | 4, 6, 7 | **done** 2026-12-24 (SERVER + PHONE evidence); see the log |
| 4 | Backup completion: key and `.env` custody, failure alert; external monitoring and alerts | 5, 8 | **done** 2026-12-24 (SERVER + OWNER evidence); see the log |
| 5 | Security checks: dependencies, secrets, vulnerabilities; isolation, permission and suspension tests for every route including diagnosis and treatment plan | 9, 12 | not started |
| 6 | Memory and load test on the 1 GiB host with realistic fictional data | 10 | not started |
| 7 | Real-phone pass of both apps against the real server, then the readiness verdict | all | not started |

## Critical readiness criteria (all must pass before any doctor gets the build)

1. Server at V30 on the pilot, health 200, Flyway rows all successful, anonymous `/api/auth/me` answers 401, `GET /api/app/policy` answers a valid policy. (SERVER) **PASSED 2026-12-22**
2. A backup taken immediately before the update, pulled off the host, its checksum verified, and a restore drill from that very dump succeeded. A written rollback plan exists. (SERVER) **PASSED 2026-12-22**
3. Registration is closed to the public; only invited doctors can create a clinic. (SERVER) **PASSED 2026-12-23** (closed on the host; a doctor invited by the owner signed in on a phone)
4. The admin account has an enrolled second factor, its bootstrap password is removed from the host's `.env`, and an outsider cannot lock the owner out. (SERVER) **PASSED 2026-12-22**
5. Each trial clinic has ready fictional data; the registration card shows the warning «هذه نسخة تجريبية، يُمنع إدخال بيانات مرضى حقيقيين»; the doctor sees the days left in the trial. (PHONE) **PASSED 2026-12-24** (build 9 on the permanent link; seed each new clinic with `-WithSampleData`)
6. A backup failure and a server outage each send the owner an alert that carries no sensitive data; the private backup key and the `.env` exist in a second place. (SERVER, OWNER) **PASSED 2026-12-24** (server alert tested by e-mail; a missed or failed backup uses the same path, not tried separately)
7. Dependency, secret and vulnerability checks are done and their findings fixed or knowingly accepted. (CI plus READ) **PASSED 2026-12-24** (secrets and dependencies clean; image findings accepted by the owner, see the log; review 2027-01-07)
8. Isolation, permissions and suspension are tested for every route of the contract, diagnosis and treatment plan included. (CI) **PASSED 2026-12-24** (`RouteIsolationIntegrationTest`, `pilot` run 51456909159; a route missing from its table fails the build)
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

## Phase 2: access (closed registration with invited doctors, administrator lock-out)

Evidence: the lock-out tests and the whole suite are **CI-green** (pilot run 51131474531 on fc249b7, 2026-12-22). The first administrator was created and
used on the real host with a real phone (see the log); the lock-out fix and the invite script were not yet tried against the real server.

Built:
- **The owner cannot be locked out by an outsider.** The administrator's username is not a secret and `/admin/api` is public on
  the host. Before, five wrong passwords from any address locked the name for 15 minutes for everybody, the owner included.
  Now the throttle (`LoginThrottle`) keys an administrator's failures by the pair (name, client address): five failures lock
  that name only at that address; the per-address limit (30) still applies to every address; a successful second-factor sign-in
  clears that address's pair. Clinic doctors' keys are unchanged. No migration. Integration tests in
  `AdminAuthIntegrationTest` (a to e: other address not locked, same address locked with 429, the address limit, the doctor
  unchanged, success clears only that address) are written and compile; **not run**. The old test that expected a lock across
  addresses was replaced because it asserted the behaviour the owner rejected.
- **Residual risk (accepted, documented in the code and `backend/README.md`):** a guesser using many addresses is slowed by the
  per-address limit, the 12-character password policy and the mandatory second factor, not stopped. The owner should read the
  administrator audit log (`GET /admin/api/audit`) for sign-ins he did not make.
- **Inviting a doctor without public registration.** `scripts/New-BetaClinic.ps1` signs in as the administrator, makes a random
  8-digit PIN that satisfies `PinPolicy`, calls the existing `POST /admin/api/clinics` (TRIAL licence), prints the clinic, the
  doctor's phone and the PIN once, and signs out. It supports `-WhatIf`. Command lines and the PIN rules are in
  `deploy/pilot/README.md` ("Inviting a doctor (closed beta)"). It was checked by reading and by a PowerShell parse only.

Done since (see the log of 2026-12-22): the first administrator account exists and is enrolled; the bootstrap password was removed from the host.
Historical note, now resolved:
- **There was no administrator account on the pilot.** The owner and the infra session create the first one with the
  bootstrap variables (`CLINICS_ADMIN_USERNAME`, `CLINICS_ADMIN_PASSWORD`, `CLINICS_SECRET_KEY`), then the owner enrols the
  authenticator and keeps the recovery codes. Until then `New-BetaClinic.ps1` cannot be used.
- **Remove `CLINICS_ADMIN_PASSWORD` from the host's `.env`** after the authenticator is enrolled (infra session and owner).
- The server on the pilot does not contain the lock-out change until it is deployed from a commit that has it and CI is green.
- **Nothing here is tested against the real server**: not the lock-out behaviour, not the script, not a doctor signing in with the
  PIN it made. Critical criteria 3 and 4 stay open until those are checked on the host (SERVER) and the CI run is read.

## Log

- 2026-12-22: file created; Phase 1 started (owner approval D91). Nothing deployed yet.
- 2026-12-22, phase 1 done (report of the infra session, SERVER evidence unless marked):
  - Dump `clinics-20261222T093212Z` (6,332 bytes), pulled to the owner's PC, checksum verified. Restore drill from that dump: 30 tables, 26 rows, 0 differences, 3.5 s; the PC-side restore pipeline (decrypt on the PC, stream into the host's MySQL) also worked on a scratch database (30 tables, 24 migration rows, 3 s). Scratch databases dropped.
  - Rollback section added to `deploy/pilot/README.md` (commit f1d9df9). Kept: `clinics.jar.previous`, a new `web.previous` (the pipeline keeps only the jar), the dumps, the old volume `vol-027f5eb96b39d7eb8` and `snap-0db91cf130a231ba4`. Nothing deleted.
  - Host `.env`: `CLINICS_REGISTRATION_ENABLED` changed from true to **false**; the release-token hash is present. Pilot workflow run 51023476824 (0abe06f, deploy=true): Build and Deploy succeeded; downtime about 10 to 15 s.
  - Flyway: V26 to V30 applied in about 0.6 s, 29 history rows all `success`. The app started in 9.2 s with 0 ERROR or WARN lines in its log. Health 200, anonymous `/api/auth/me` 401, `GET /api/app/policy` for DOCTOR build 3 answered JSON 200.
  - Memory at idle after the deploy: app 176 MiB of 512, database 80 of 450, proxy 26 of 96; disk 62 %. This is idle, not a load test (phase 6).
  - Build `clinics-3` registered on the server: 201 STAGED, policy still `latest=null` (not published). The public asset size matches 20,262,526 bytes.
  - A final dump (9,849 bytes) was taken and pulled.
  - Every doctor and admin session was ended by the restart (sessions are in memory).
  - **Open (OWNER):** read back `encrypted=true` of `vol-0f36ad68944f1cf72` in the AWS console (steps in the report to the owner). Old volume and snapshots stay until the owner approves deleting them.
  - Not tested yet: any sign-in from a phone or from the admin app against this deployed server (phase 7); the invite flow (phase 2).
- 2026-12-22: the open owner item of phase 1 is closed. The AWS console shows `vol-0f36ad68944f1cf72` as Encrypted (AWS-managed key `aws/ebs`, no monthly key fee), status check OK, initialization completed (read by the infra session in the owner's logged-in console, nothing changed). The old unencrypted volume and its snapshot are still kept until the owner approves deleting them.
- 2026-12-22: on the owner's explicit yes in the infra session's chat, the old unencrypted volume `vol-027f5eb96b39d7eb8` (it was Available, no attachment) and its snapshot `snap-0db91cf130a231ba4` were **deleted** in the AWS console. Remaining: `vol-0f36ad68944f1cf72` (12 GiB, encrypted) and the encrypted source snapshot `snap-0b2bdc6e3c3c2257e`. Rolling back to the old disk is no longer possible: the encrypted dumps on the owner's PC (10 at that time) are the way back, so the backup key custody of phase 4 matters more. The pilot README's rollback section was updated accordingly.
- 2026-12-22, phase 2 (partly): GitHub run 51131474531 on fc249b7 is **green** (including the five lock-out tests and the full suite). The infra session created the first administrator `kara` with `scripts/Pilot-Admin.ps1` (the password only in a hidden local prompt). On the owner's phone the admin APK (`clinics-admin-apk`, run 50624580194) signed in, enrolment gave the key as copyable text, the authenticator was added, 8 recovery codes were issued (the owner says he saved them off the phone), and he signed out and in again with the 6-digit code: success. Admin audit rows 2 to 6 (ADMIN_CREATED, ADMIN_MFA_ENROLLED, ADMIN_LOGIN, ADMIN_LOGOUT, ADMIN_LOGIN) are in order; `admin_user`: 1 enrolled, 8 of 8 recovery codes unused. Then `-Action Disable` removed `CLINICS_ADMIN_PASSWORD` from the host `.env` (the username stays, harmless), recreated the app (health 200 on three checks); registration is still closed. The `.env` backup that held the password was deleted. This is the **first real run of the admin app on the real server (PHONE + SERVER evidence)**; the owner reported nothing odd. He asked whether the second factor could be switched off for development: no switch exists and none is planned (the owner's account must stay protected).
- **Still open in phase 2:** (1) deploy the lock-out fix to the pilot (fresh dump first); (2) sign in once more after the Disable restart (the owner, asked by the infra session); (3) run `New-BetaClinic.ps1` once for a fictional clinic and sign in as that doctor on the phone; (4) check on the host that an outsider's failures from another address do not lock the owner.
- 2026-12-22: the owner signed in again with the password and an authenticator code **after** the bootstrap password was removed and the app restarted: it works (SERVER + PHONE, reported by the infra session). Open item (2) of phase 2 is closed; items (1) deploy of the lock-out fix, (3) the invite script on a fictional clinic and (4) the outsider lock-out check on the host remain.
- 2026-12-22, phase 2 deploy (infra session report, SERVER evidence): `fc249b7` deployed by the manual `pilot` run 51138155793 after a fresh dump (pulled, 11 on the owner's PC) and a restore drill from it (40 tables, 59 rows, 0 differing). Health 200; Flyway 29 rows all success (no new migration in the commit); anonymous `/api/auth/me` 401; policy JSON 200; app up in 7.1 s with 0 ERROR or WARN; registration still false; the release-token hash present; the bootstrap admin password absent; memory app 198 of 512 MiB, database 94 of 450, disk 62 %. Downtime about 7 to 10 s. Lock-out check from the host's own address with a made-up administrator name: 8 wrong attempts gave 401 five times, then 429 three times; a different made-up name at the same address still got 401. No second source address was available, so "the owner at another address is not locked" is covered by the CI tests only, until the owner signs in from his phone once. A final dump (12 on the owner's PC) was pulled.
- 2026-12-22, lock-out check with the real administrator name (infra session, after the owner's yes in its chat): from the host's own address, wrong passwords for `kara`: the first five refused as usual, the sixth and seventh answered 429 (the right password was never typed; the lock expires after about 15 minutes). **Not yet recorded:** the owner signing in from his phone while that lock was active, which is what proves another address is not affected. If he signed in only after it expired, the check has to be repeated.
- 2026-12-23: the first run of `New-BetaClinic.ps1` on the owner's PC signed in to the real server (name, password, code accepted) and then failed on a script bug (the trial length assigned to a validated parameter). Fixed in commit 3766011; the owner has not re-run it yet.
- 2026-12-23: the owner confirms that he signed in from his phone successfully **while the lock on `kara` from the host's address was active**. With the host-side result (429 on the sixth and seventh wrong passwords), criterion 4 is passed: the lock is per name and address, so an outsider's failures do not lock the owner. **Phase 2 has one item left:** a successful run of the invite script (or the admin app's new screen, once verified) and a sign-in as that doctor on a phone.
- 2026-12-23, **phase 2 done**: the owner ran `scripts/New-BetaClinic.ps1` against the pilot and then signed in to the doctors' app on his phone as the invited fictional doctor (phone and the PIN the script printed): success (PHONE + SERVER evidence, reported by the owner). This is also the **first sign-in of the doctors' app (`clinics-3`) against the real server from a real phone**. The rest of that app's flows are not yet tried (phase 7). The fictional clinic stays on the pilot.
- 2026-12-23, phase 3 (branch `feature/beta-phase3`): **written and green on GitHub, not yet on a server or a phone.** Done: the beta warning on sign-in, home, new patient (also from booking) and the pilot web build; days left in the trial on home and account; `scripts/Add-BetaSampleData.ps1` and `New-BetaClinic.ps1 -WithSampleData`. CI evidence: `pilot` run 51341105021 (850 server tests, 291 Flutter tests, analyzer clean, deploy skipped); `android-release` run 51341104993 built and signed versionCode 5, not published. The server code is unchanged since `fc249b7`. **Not tested:** both scripts' sample-data path against any server (parsed only); the warning and the countdown on a real phone. **Remaining:** run the sample data once on the fictional clinic; install build 5 on a phone and check both; then publish and promote it (owner's approval). Screen change not approved as a Figma frame (D53): the owner sees it on the phone.
- 2026-12-23: D93 (archive and delete) is scheduled after the beta starts; it adds no beta criterion.
- 2026-12-23, phase 3 sample data (SERVER evidence, the owner's run on his PC): `Add-BetaSampleData.ps1` against the pilot, signed in as the fictional doctor, succeeded on the first run: 12 patients, 4 medical histories, 10 appointments, 4 visits, 6 teeth, 4 charges, 3 payments, 2 prescriptions created, and the allergy warning was raised on one. A second run (no duplicates) was not tried. **Remaining:** build 5 on a phone (warning, countdown, the sample data visible), then publish and promote with the owner's approval.
- 2026-12-23, phase 3 on a phone (PHONE evidence, reported by the owner): build 5 of the doctors' app installed on his phone; the beta warning, the days left in the trial and the sample patients and appointments all showed. **Remaining:** publish and promote a build from `feature/beta-phase3` (owner's approval).
- 2026-12-23, D94 in-app update download with resume (branch `feature/update-installer`): **written and green on GitHub, not tried on a phone.** `pilot` run 51418611257 green; `android-release` run 51418633050 analysed, passed 298 Flutter tests, compiled the Kotlin and signed versionCode 7 (nothing published). The first run failed on one widget test of the new screens (fake clock; test fixed). **Remaining:** install build 7; publish a newer build as a pre-release and offer it from the admin app; on the phone check the permission step, install with data kept, resume after airplane mode, app swiped away and restart, the mandatory screen, and the screens themselves (D53). Only then promote a build to the permanent link.
- 2026-12-23: the owner installed build 7 over the app on his phone (PHONE, reported by the owner). The in-app update itself is not tried yet: it needs a newer build published.
- 2026-12-24, D94 test release (owner approved): `android-release` run 51435162683 built 0.1.9 (versionCode 9), created the public pre-release `clinics-9` and registered it on the server as STAGED (offered to nobody). The permanent download link still serves `clinics-3`. **Next:** the owner publishes build 9 as optional from the admin app, then updates from build 7 on his phone with the connection cut once.
- 2026-12-24, D94 on a phone (PHONE evidence, reported by the owner): build 9 was published as optional from the admin app, build 7 downloaded it inside the app, continued after the connection was cut, and installed it. **Not yet tried on a phone:** the mandatory screen, resume after the app is swiped away or the phone restarts, and a download over a Syrian connection if this one was not. **Next:** promote `clinics-9` to the permanent link (owner's approval).
- 2026-12-24, **phase 3 done**: with the owner's approval, `clinics-9` was promoted to the permanent link (`promote` run 51447464900). Checked without a login: the link serves build 9, version 0.1.9, 20,344,642 bytes. The server's update policy was not changed by this step.
- 2026-12-24, phase 4 started: `deploy/pilot/backup/alerts.sh` and `scripts/Pilot-Alerts.ps1` written (commit 122290b; checked with the parsers and a local dry run with stubs only). **Not installed on the server.** Service: Healthchecks.io free plan (the owner asked for a free one). **Remaining:** the owner creates the account and the two checks, runs Setup then Test and sees both e-mails; then the second copy of the backup key and `.env`.
- 2026-12-24, alerts installed (SERVER evidence, the owner's run of `Pilot-Alerts.ps1 -Action Setup`; his screenshot shows both checks green, pinged seconds before, with e-mail attached and periods 5 min/10 min and 1 day/2 h). The backup check's first ping follows a real backup taken by Setup. **Remaining:** the Test action with both e-mails seen; the first cron run of the nightly backup line; the second copy of the backup key and `.env`.
- 2026-12-24, alert test (SERVER evidence, owner): `Pilot-Alerts.ps1 -Action Test` ran; his screenshot shows the "UP | clinics-server" e-mail received at 01:12, downtime 30 seconds, ping from the pilot's address. The alert path works end to end.
- 2026-12-24, second copy (the owner's run of `Pilot-SecondCopy.ps1`, terminal output): one encrypted file holding both signing keys, the dump key and passphrase, the release token, the SSH key and the host `.env`, opened again by the script to list its 14 files. Moved to the Downloads folder on the same computer. **Remaining:** the owner copies it off the computer; then criterion 6 is met (the first cron run of the nightly backup is still to be seen).
- 2026-12-24, **phase 4 done**: the owner confirms the encrypted copy is stored off the computer. Still to watch: the first cron run of the nightly backup (the backup check turns red if it does not happen).
- 2026-12-24, phase 5 started (branch `feature/beta-phase5`).
- 2026-12-24, **deployed** with the owner's approval (`pilot` run 51587975807 from `feature/beta-phase5`). Before: backup `clinics-20261224T124320Z` pulled and drilled (40 tables, 378 rows, 0 differing). After (SERVER): health 200, anonymous `/api/auth/me` 401, policy 200, web 200, Tomcat 11.0.30, 29 migrations validated (none new), 0 ERROR or WARN, MySQL 8.4.13, memory app 171/512 MiB, database 117/450, proxy 15/96, disk 62 %; `clinics.jar.previous` and `web.previous` kept.
- 2026-12-24, scans after the deploy (`security` run 51590908211): secrets and dependencies clean; the images job stays red with the newest published images. **Proposed for acceptance, owner not yet answered:**
  - `mysql:8.4` (2 critical, 19 high): the database is on an internal network with no published port; the critical ones are Python packages of the MySQL shell tools, which the server does not use.
  - `eclipse-temurin:21-jre` (10 high): operating-system and Go-tool packages in the image; the server runs only Java, reachable only through the proxy.
  - `caddy:2` (1 critical, 41 high), the one facing the internet: the critical (zlib) and most of the rest are Alpine packages; Caddy is a Go binary that does not load them. The 8 high findings in its Go libraries **do** concern it, have fixed library versions, and wait for a new Caddy image.
  - Condition: pull the images again at every deploy (now automatic) and rerun the scan weekly and before inviting doctors; review on 2027-01-07.
- 2026-12-24, **the owner accepted** (in chat, after a plain-language explanation) continuing the doctors' trial on the current server with the remaining `caddy:2`, `mysql:8.4` and `eclipse-temurin:21-jre` findings, with fictional data only, and a new scan on 2027-01-07. This does not cover real patient data. **Phase 5 done.**
- 2026-12-25: `6bac62e` (refunds, balances, pay by session, plan sessions; V31, V32) deployed by the manual `pilot` run 51810282101, **without a fresh backup or restore drill** (owner's instruction). Health 200, `/api/auth/me` 401, policy 200. Not checked: Flyway rows on the host, sign-in, monitoring, phone. Criterion 10 (phone pass) must cover the new features. The repository was made public the same day.
