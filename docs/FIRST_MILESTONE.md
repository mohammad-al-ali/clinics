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

## Verification record

| Check | Status |
| --- | --- |
| Flutter analysis, widget tests, and web build | Passed on the GitLab Linux runner in 3 minutes 31 seconds, based on the owner's screenshot of [flutter_web job 17815935096](https://gitlab.com/muhbackend/clinics/-/jobs/17815935096) for commit `37f45e92`. The job runs Flutter 3.47.5, analysis, three widget tests, and the release web build. Test output goes to the job log. |
| iPhone Safari and both dentist sessions | Pending a test origin reachable by the devices and testing on both iPhones. |

The CI job packages the web build and dependency lockfile. The local Windows SDK
download is still incomplete. See [client setup](../mobile/README.md) for the
local commands.
