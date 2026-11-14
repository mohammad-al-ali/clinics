# First Flutter milestone: Today to patient record

The backend-first slice is implemented locally. The client has an in-memory
demo and an explicit connected mode. Both are restricted to fictional records
until deployment and clinical readiness work is completed.

1. Open Today with the clinic name already visible. Show only today's arrivals.
2. Book from the same flow: search by name/phone and select an existing patient,
   or enter a new patient's name and phone. Review and save one arrival time.
3. Open the patient record from the resulting appointment or from patient search.

The default demo uses in-memory data and resets on reload. The connected mode
uses cookie sessions/CSRF and persists bookings/patient edits in MySQL. Its
login/signup, patient search/read/edit and day-based arrival list reuse the API.
Keep model and store separate from widgets. Use device-local time for the demo,
clinic-local time for connected bookings, and allow equal arrival times.
Microphone, attachments, clinical views, and cloud distribution remain separate
increments. See [client setup](../mobile/README.md) for the exact build modes.
The microphone feasibility work remains in [AI_ASSISTANT](AI_ASSISTANT.md).

## Interface direction

Design the page as a clinic arrival ledger: a right-aligned clinic header and
date, one clear booking action, then a simple list with time in a fixed column.
The order on a phone is header → date → booking action → arrival list. At wider
widths center the ledger as a single readable column. Bundle Noto Sans Arabic
and use Flutter's Material localization. Palette: ink #142C33, petrol
#124A54, light paper #F2F7F8, white #FFFFFF, and rule #D4E2E4.
The fixed time column carries the visual emphasis because this is an arrival
list; keep navigation and patient details quiet. No decorative statistics.

## Acceptance and evidence

Use analysis, widget tests, and a web build. Cover new patient booking, equal
arrival times, duplicate names, and opening the correct record. On each pilot
iPhone, verify RTL, keyboard input, time picking, scrolling, and empty/error
states. Each dentist should book a new patient and open the record without
coaching. Record device, browser, and observed issues. Windows browser checks
do not count as iPhone Safari verification.

## iPhone handoff checklist

Use a Safari-reachable HTTPS test URL that serves the connected build and API
on the same origin. Give each dentist a separate test clinic and use fictional
details only. Ask each dentist to complete the flow without coaching:

1. Register and sign in with their test account.
2. Book a new patient from Today, choose one arrival time, then review and save.
3. Open the record, edit the name, and reload. Confirm the updated name still
   appears and search finds the same record by phone.
4. Sign out and reload. Confirm that the clinic data is no longer visible.

Record the iOS version and whether the keyboard, RTL layout, time picker, and
error messages were usable. Capture only fictional data when reporting issues.

## Verification record

| Check | Status |
| --- | --- |
| Flutter analysis, tests, and both web builds | Passed in [flutter_web job 17840575132](https://gitlab.com/muhbackend/clinics/-/jobs/17840575132) for commit `2fb360e`. Eight tests passed: five API-client tests and three widget tests. The job built both demo and connected release artifacts. |
| Backend verification in browser CI | 22 Maven tests passed against disposable MySQL 8.4 in [connected_browser job 18030828406](https://gitlab.com/muhbackend/clinics/-/jobs/18030828406). Its subsequent browser scenario did not pass. |
| Connected browser journey | Chromium observed registration, sign-in, appointment creation, patient edit, persistence after reload, and a rendered phone search result in [job 18032495405](https://gitlab.com/muhbackend/clinics/-/jobs/18032495405). The generated accessibility locator for the search result failed despite the result appearing in the screenshot. Full automated pass and logout remain to be verified. |
| iPhone Safari and both dentist sessions | Pending a test origin reachable by the devices and testing on both iPhones. |

The CI job packages the web build and dependency lockfile. The local Windows SDK
download is still incomplete. See [client setup](../mobile/README.md) for the
local commands.
