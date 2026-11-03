# First milestone: Flutter web feasibility prototype

Status: implementation brief ready; application not yet built or tested.
Updated: 2026-11-03.

2026-11-04 update: backend-first implementation now takes priority; see
[BACKEND_MILESTONE](BACKEND_MILESTONE.md). This client brief remains for later.
The owner's arrival-only booking choice supersedes the old exact-time duplicate
warning below: equal arrival times must be allowed in the implemented UI.

## Purpose and boundaries
Validate a simple Arabic booking experience and microphone access on the two
dentists' iPhones before investing in the full Flutter application. This is a
synthetic-data prototype with an in-memory store that resets on reload. It does
not establish offline operation, server persistence, authentication, clinical
readiness, or AI accuracy. Do not provision AWS or integrate paid inference here.

## Task 1: environment and scaffold
- Verify Flutter/Dart, browser tooling, and supported SDK requirements. Pin the actual SDK and lock package dependencies in the scaffold.
- Generate a Flutter web project in mobile; preserve docs and backend. No native platform targets are needed for this milestone.
- Use Flutter's localization support, Arabic locale, RTL, Material components, and a shared small theme. Avoid a custom widget framework or state-management ecosystem at this stage.
- Keep fixtures, in-memory repository, application controller, screens, and microphone adapter separated. Use SDK state primitives for this bounded prototype.
- Add README setup/run/verification commands only after they actually work. Add ignores for generated builds, tools, secrets, and recordings.

Environment observed on 2026-11-03: Maven available in PATH; Flutter, Dart, Java,
and Docker were not found through Get-Command. This does not prove they are not
installed elsewhere. Locate existing installations before proposing installation.
The Java/backend environment is not a prerequisite for this client-only spike.

Follow-up on 2026-11-04: the owner identified an earlier Flutter project at
D:/ProjectFifthYear/YOTA. Its android/local.properties, IntelliJ Dart SDK entry,
and .dart_tool/package_config.json all reference C:/flutter. That directory does
not currently exist. Searches of common installation/development folders and
the user profile found no flutter.bat or Dart SDK executable; some protected
directories were inaccessible. VS Code/Cursor SDK-path settings supplied no
alternative. No existing SDK was located or executed, and no SDK was installed.
Do not mistake historical project configuration for a verified installation.

## Task 2: Today and minimal booking
- Today shows the clinic name, today's synthetic appointments, a clearly labeled add-appointment action, and access to patient search. No clinic switcher.
- Booking offers existing-patient search or new name/phone entry, plus a date/time picker. Keep medical fields out of this step.
- Require nonblank name and phone for a new patient; do not assume a single-country phone format or phone uniqueness. Country-specific normalization is deferred.
- Before saving, show an Arabic summary. Save patient and appointment together in the in-memory adapter; existing-patient bookings reuse the selected patient ID.
- Disable repeated submission while saving. Keep entered data after errors and open the associated patient record from the appointment.
- Seed clearly fictional Arabic patients, including two sharing a name. Show distinguishing phone details; never silently pick or merge a match.
- Use a single arrival time, not a duration/availability engine. Equal arrival times are allowed; never force another time solely because an arrival already exists.
- Use device-local date/time visibly for the synthetic demo. Clinic timezone and server UTC conversion must be specified before persisted bookings.

## Task 3: patient search and summary
Search synthetic patients by name or phone, handle no results, and open a minimal
summary. Do not add treatment plans, financial calculations, or a tooth chart in
this spike. Those require their own product rules and milestones.

## Task 4: microphone feasibility
Provide an explicit Arabic start/stop control. Use a maintained Flutter package
with documented web recording support; inspect browser support and licensing
before selecting and pinning it. Ask for permission only on user action.

Handle allowed, denied, unavailable, recording, stopped, and error states. Keep
any clip ephemeral; do not upload, log, or persist it. Release tracks and playback
resources when leaving the screen. Allow replay/discard of the synthetic test
clip. Require a trusted HTTPS origin for actual iPhone testing; localhost testing
on the development PC does not establish that the iPhone path works.

Recording alone is not transcription or an AI command. If a simulated command
is included to test UX, label it as simulation and record its evidence separately.
Provider evaluation stays in AI_ASSISTANT and follows the recording feasibility
check. Do not replace the requested assistant with a hardcoded parser and call
the capability complete.

## Verification and evidence
1. Run Flutter static analysis and meaningful controller/widget tests for new/existing patient booking, duplicate submission, same-name choice, and retained input after failure.
2. Build the web artifact. Record actual commands, versions, and outcomes.
3. On both pilot iPhones, record device/iOS/Safari versions and origin. Check Arabic text/numbers, RTL, keyboard visibility, date/time picking, scrolling, search, and record navigation.
4. Test microphone grant, denial, stop, replay, cleanup, and retry. Confirm manual booking works without microphone access.
5. Observe each dentist booking a new and an existing patient. Capture completion, confusion, and correction steps; agree numeric targets after this first observation.

Use an evidence table with scenario, environment, expected result, observed
result, and status (not run/pass/fail). Browser simulation is not actual iPhone
evidence. If trusted HTTPS distribution is unavailable, leave those checks not
run and document the exact blocker; do not claim Safari validation.

## Exit and follow-up
Output the runnable prototype, setup instructions, automated check results, and
an honest device-test report. Address usability defects before expanding scope.
Then specify the first persistent Spring Boot/MySQL slice with an OpenAPI
contract, authentication/isolation, booking rules, and database integration tests.
Budget AWS compute using measured app/database memory, not a claim that a small
free-tier instance will necessarily accommodate the final stack.
