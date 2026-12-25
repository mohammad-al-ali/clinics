# Handoff (2026-12-24)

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
| `feature/device-trust-biometric` | Another session's admin work (D92: several administrators, trusted phones, V31). Not in the beta build, not deployed. Has duplicates of three readiness-log commits |
| `feature/beta-phase3`, `feature/update-installer` | Earlier steps, contained in `feature/beta-phase5` |

## State

- Phases 1 to 5 done (2026-12-24); criteria 1 to 8 passed. Permanent download link serves the doctors' app build 9 (0.1.9).
- `feature/beta-phase5` is deployed (Tomcat 11.0.30, current images). The `security` workflow stays red on the container
  images; the owner accepted those findings for fictional data only. Scan again on 2027-01-07 and before inviting doctors
  (the weekly schedule only works on `main`).
- The pilot instance is running. Stopping it takes the apps down and skips the nightly backup.
- Next: phase 6 (load and memory) then phase 7 (phone pass), see [STAGES_6_7](STAGES_6_7.md); phase 6 waits for the
  owner's go-ahead. Also open: the app container runs as root.
- D93 (archive/delete patients, delete appointments and visits) is for after the beta starts.

## Work of the second session (2026-12-24 and 25): committed, green, not deployed

The owner reviewed the running app and set the next scope by voice (D95, D96). Committed and pushed (a9c3b5f to ed48abd); the `pilot` run 51792101035 is green (server and app tests, analyzer, web
build), its Deploy job skipped. **Not deployed**: the pilot server still runs the build before this work, and V31 and
V32 are not applied there. The owner decided on 2026-12-25 that the doctors' trial gets this work; the deploy needs
the owner's approval, a fresh backup and a restore drill first. Some lines below still say "never run": they describe
the state before that run. Built on
`feature/beta-phase5`'s working tree:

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

Next in D96's order: the procedure price list, then the next-visit prompt. The queue («دور اليوم») is a proposal only.

## Not in git (needed for server and release work)

`.local\` (backup key, signing keys, release token), the server SSH key, the pinned host key and the host `.env` are in the
owner's encrypted file `clinics-secrets-*.tar.gz.gpg` (see `deploy/pilot/README.md`, "Second copy of the secrets"). Never
commit any of them. The JDK, Maven, MySQL, and the Flutter SDK are per computer; on this one they are in `C:\dev-tools` and on the user PATH.
