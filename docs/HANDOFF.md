# Handoff (2026-12-28)

For continuing on another computer. Read `AGENTS.md`, then `docs/LAUNCH_READINESS.md` (the full log).

## Start

```powershell
git clone https://github.com/mohammad-al-ali/clinics.git
cd clinics
git switch feature/beta-phase5
```

The owner is answered in Arabic. Tests run on GitHub only (no local `flutter test`/`analyze` or Maven tests).

## Branches

| Branch | What it holds |
| --- | --- |
| `feature/beta-phase5` | **Continue here.** Beta content, in-app update download, alerts, second-copy script, security workflow and route tests, Tomcat 11.0.30 |
| `feature/device-trust-biometric` | Merged into `main` on 2026-12-30 with the admin app's own update (D92, D108). Left: the Android native side of the fingerprint (increment 3, `ADMIN_ACCESS.md`) |
| `feature/beta-phase3`, `feature/update-installer` | Earlier steps, contained in `feature/beta-phase5` |

## State

- `feature/i18n` (2026-12-28) is merged into `main`, which deploys the web client: every interface text of the doctors' app
  is a translation key, guarded by `mobile/test/i18n_test.dart`. The Arabic is unchanged. What was left on purpose and
  what a second language still needs: [I18N](I18N.md).

- D106 (2026-12-28): open registration, one notice system (`mobile/lib/notices.dart`), the test-version warning only
  during a trial, and «متى نطلب الرمز؟» (migration V36, `/api/auth/remember` and `/api/auth/resume`; the phone keeps the
  token encrypted by `SecretChannel.kt`). Fingerprint unlock is for later.
- Phases 1 to 5 done (2026-12-24); criteria 1 to 8 passed. Permanent download link serves the doctors' app build 9 (0.1.9).
- `feature/beta-phase5` is merged into `main` and deployed from it. The `security` workflow is green since 2026-12-28:
  the pilot runs its own images with the system updates applied (`deploy/pilot/images/`). It also runs weekly.
- The pilot instance is running. Stopping it takes the apps down and skips the nightly backup.
- Next: phase 6 (load and memory) then phase 7 (phone pass), see [STAGES_6_7](STAGES_6_7.md); phase 6 waits for the
  owner's go-ahead. Also open: the app container runs as root.
- D93 (archive/delete patients, delete appointments and visits) is for after the beta starts.

## Work of the second session (2026-12-24 and 25): deployed

The owner reviewed the running app and set the next scope by voice (D95, D96). Deployed to the pilot server on
2026-12-25 by the manual `pilot` run 51810282101 (6bac62e, deploy ticked), on the owner's instruction **without a new
backup or restore drill**. After it: health 200, anonymous `/api/auth/me` 401, app policy 200, and the served web
client contains the new screens' routes. **Not checked:** the Flyway rows on the host (V31, V32), a sign-in, the
monitoring check, and a phone. The Android build was not rebuilt: phones still run the previous APK.

The same day the owner asked for the repository to be **public** (GitHub refused to start workflows on the private one:
billing or spending limit). No key or password was found by a pattern scan of all branches and history first. Lines
below that say "never run" describe the state before the first green run. Built:

- Refunds: the `REFUND` ledger entry, migration `V31`, the permission `FINANCE_REFUND`,
  `POST /api/patients/{id}/refunds`, and «إرجاع مبلغ» behind «تعديل الحساب» in the record's money tab. A discount entry
  was built first and removed the same day on the owner's instruction (D95).
- Paying during the visit: «المدفوع الآن» in the visit form, and «كامل المتبقي» in the payment form (app only).
- Balances: `GET /api/finance/balances` and the screen «المزيد ← الأرصدة».
- Tests were written (`BackendIntegrationTest.refundsHandMoneyBackAndTheClinicSeesWhoOwesWhom`, two rows in
  `RouteTable`) but **never run**: tests run on GitHub only. Checked here by compiling the server with its tests, building
  the web app, and using both features in the browser against a local MySQL with fictional data.
- No Flutter widget test covers the new screens yet.
- Pay by session and the flexible plan (D97): migration `V32` (`planned_visits` on plan items, `plan_item_id` on
  visits), `plannedVisits`/`visitsDone`/`charged`/`nextShare` on plan items, `planItemId` on the visit input, and in
  the app `mobile/lib/patients/plan.dart` («خطة العلاج» in the record's overview) with the session prefill in
  `visits.dart`. Test written, not run: `TreatmentPlanIntegrationTest.theSessionsOfAnItemAreCountedFromItsVisitsAndTheNextShareSpreadsWhatIsLeft`.
  Checked in the browser at phone size with fictional data: a 100 $ treatment over 2 sessions, paid per session, an
  extra session added (share 25 $, cost unchanged), a session with no payment, then everything left paid at once.
  Open: the sync export does not carry `plannedVisits`; closed treatments are only counted, not listed; no widget test.
- First design pass after the owner's review (app only): a one-line beta warning; the home screen lists the day before
  the quick actions and shows the trial line only in its last days; a compact header and one scrolling row of tabs
  in the patient record; the search buttons focus the search field; a cancelled appointment is listed with the
  earlier ones; lists reload after rescheduling. Still open from the review: the home screen as the day's queue, one
  flow from arrival to payment, the tooth chart as the entry point, fewer record tabs, and drafts for long forms.

The price list, procedure quantities, «مراجعة» for a visit (D109, [PRICE_LIST](PRICE_LIST.md)), and the managed lists (D110,
[CLINIC_LISTS](CLINIC_LISTS.md)), the next appointment after a visit, sending documents, and the clinic's letterhead (D111, D112,
[AFTER_VISIT](AFTER_VISIT.md), migration V41) were merged, deployed, and released as Android 0.1.18 on 2026-12-31 (staged until the owner publishes it in the admin app).
`ShareChannel.kt` compiles in the release build but has not been tried on a phone.
Next: offline work in two modes (D113, [OFFLINE_SYNC](OFFLINE_SYNC.md)). Its server side is deployed. Reading offline on Android with the fingerprint and PIN screens (D114) is on the branch `feature/offline-read`: not merged, not released, not tried on a phone. Merge its server part before a phone gets it (`plannedVisits`, `planItemId`, `warningCount` in the sync export, and `newPatient.id` in booking). Writing offline (D115) and offline prescriptions (D116, migration V42) are on the same branch, also unmerged; its undrawn screens wait for the owner. The queue («دور اليوم») is a proposal only.
D98 to D100 (2026-12-27: optional patient fields, male by default, birth-date calendar, searchable lists with added entries, migration V33, and D100: the walk-through fixes) are deployed. So are D101 to D104 (international sign-up, the name «مينا», terms and privacy, shared pick lists;
migrations V34 and V35) and D105 (fixed download links; the admin app at a private one). The doctors' Android app
released is 0.1.18 (0.1.14 is the one offered to phones until it is published).

## Not in git (needed for server and release work)

`.local\` (backup key, signing keys, release token), the server SSH key, the pinned host key and the host `.env` are in the
owner's encrypted file `clinics-secrets-*.tar.gz.gpg` (see `deploy/pilot/README.md`, "Second copy of the secrets"). Never
commit any of them. The JDK, Maven, MySQL, and the Flutter SDK are per computer; on this one they are in `C:\dev-tools` and on the user PATH.
