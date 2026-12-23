# Clinics Flutter web client

Arabic RTL Today, same-day arrival booking, and minimal patient records.
Search patients by name or phone; booking can create a new patient or use the
selected record. Use fictional data only. There are two build modes, and the default is the connected one:

- Connected (the default; web and Android): register/login, restore cookie session, list
  arrivals for a selected clinic-local day, book a new/existing patient, add a
  patient, search paged records, read and edit name/phone with version conflict
  protection, the voice assistant, and logout. A build made without any define is this app and fails closed:
  it asks for sign-in and never shows fictional data.
- Demo (opt-in, `--dart-define=CLINICS_DEMO=true`): in-memory fictional records, no sign-in, no API requests,
  resets on reload. It shows a demo notice. Never distribute it as the product.
- Closed beta (`--dart-define=CLINICS_BETA=true`, set by the Android release workflow, D91): the connected app with
  a warning against real patient data on sign-in, home, and the new-patient form. The days left in a trial show in
  any connected build.

The tooth chart (C1) is a tab «الأسنان» of the patient record, for accounts that read visits. It is a prototype
for the owner's review (D59): in the demo, the first patient (`نور سالم`, phone `000-000-0101`) has nine examined teeth;
the connected mode reads `/api/patients/{id}/tooth-chart`. The files are `lib/patients/tooth_chart.dart` (the chart and
its summary), `tooth_sheet.dart` (one tooth), and `tooth_look.dart` (icon and tone of each state).

The diagnosis forms (C2) are a tab «التشخيص» of the record, also a prototype for the owner's review: in the demo, the first
patient has a completed form and a draft with tooth findings; the connected mode reads `/api/diagnosis/templates` and
`/api/patients/{id}/diagnosis-forms`. The files are `lib/diagnosis.dart` (models, the demo copy of the built-in dental set),
`lib/patients/diagnosis.dart` (the list), `diagnosis_form.dart` (the steps on a phone, the sections side by side on a wide
window) and `diagnosis_suggest.dart` (the sheet that proposes chart changes, applied only after a tap). With six tabs a phone
shows two rows of three.

The connected mode uses the existing [HTTP contract](../backend/openapi.yaml).
It keeps the session in the browser's HttpOnly cookie and the CSRF token in
memory; passwords and patient records are not stored in localStorage. It
refreshes CSRF after login and returns to login when the session expires.
Booking retries retain the same UUID/body after an ambiguous failure while the
session remains open. After a reload, check the arrival list before booking again.
The client uses the clinic's IANA timezone, not the phone timezone, for connected
bookings. Ambiguous/nonexistent daylight-saving times require another choice.

From this directory with [Flutter SDK](https://docs.flutter.dev/install/archive)
3.47.5 on PATH:

```powershell
flutter pub get
flutter run -d edge --dart-define=CLINICS_DEMO=true   # the in-memory demo; omit the define for the connected app
```

Use `chrome` instead of `edge` when Chrome is the configured development browser.
To verify the prototype:

```powershell
flutter analyze
flutter test
flutter build web --dart-define=CLINICS_DEMO=true     # a deliberate demo build; tests need no define
```

## Run the connected client locally

Build the client and package the backend:

```powershell
flutter build web --release --dart-define=CLINICS_DEMO=false --output=build/web-connected
```

Then, from the repository root, configure MySQL as described in
[backend setup](../backend/README.md) and run:

```powershell
mvn -f backend/pom.xml package -DskipTests
$webPath = (Resolve-Path mobile/build/web-connected).Path.Replace('\', '/')
$env:SESSION_COOKIE_SECURE = 'false' # Loopback HTTP only.
& "$env:JAVA_HOME/bin/java.exe" -jar backend/target/clinics-backend-0.1.0-SNAPSHOT.jar "--spring.web.resources.static-locations=file:/$webPath/"
```

Open `http://127.0.0.1:8080/`. The backend serves the build from an external
directory, with `/api` on the same origin. The compiled public assets contain no
patient data; API authorization and CSRF remain required. A static S3 upload
alone cannot run the connected backend. Deployment needs a deliberately configured
same-origin HTTPS entry point and a persistent database; AWS provisioning is not
part of this increment. No permissive CORS setting is added.

Android builds keep the session cookie in memory (`SessionCookieClient`), so
closing the app signs the doctor out. iOS is not set up yet. Attachments, dental visits, statistics,
appointment rescheduling/status, and voice drafts are not yet connected in Flutter.
Native iPhone dictation is a separate, unverified experiment.

## Connected Android build

Set the backend origin at build time. Debug builds allow plain HTTP so a phone can
reach a backend on your computer; release builds require HTTPS.

```powershell
# Phone on USB with debugging enabled: forward the phone's port 8080 to this computer,
# so the backend can stay on 127.0.0.1.
adb reverse tcp:8080 tcp:8080
flutter build apk --debug --dart-define=CLINICS_DEMO=false --dart-define=CLINICS_API_BASE=http://127.0.0.1:8080
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

Run the backend with `SESSION_COOKIE_SECURE=false` for plain HTTP. For a phone on
the same Wi-Fi instead of USB, also set `SERVER_ADDRESS=0.0.0.0`, use the computer's
LAN address in `CLINICS_API_BASE`, and allow the port in the firewall only on a
trusted network. The Android emulator reaches the computer at `http://10.0.2.2:8080`.
A build without `CLINICS_API_BASE` shows a missing-server message instead of
signing in. The `android_apk` GitLab job builds the same APK when its `api_base`
input is set, and the in-memory demo (`CLINICS_DEMO=true`) when it is empty. Enter the input in the
GitLab UI when running the manual job: on 2026-11-20 the jobs API ignored an
`inputs` value and the job built the demo.

Updates (stage B2): a native build with `--dart-define=CLINICS_BUILD=<versionCode>` sends
`X-Clinics-Build`, `X-Clinics-App` and `X-Clinics-Install` on every request and asks the server's
`/api/app/policy`; a download link is opened only if its host is the API server's, `github.com`, or listed in
`--dart-define=CLINICS_UPDATE_HOSTS=host1,host2`. Builds without `CLINICS_BUILD` and the web send nothing and
never prompt. See [RELEASES](../docs/RELEASES.md).

## CI verification

`flutter_web` analyzes/tests and builds both modes. `connected_browser` uses the
connected artifact with a disposable MySQL service and the real Spring backend.
It runs Maven verification, then the Chromium scenario in
`scripts/test_connected_browser.py`. Jobs are manual by default to conserve CI
minutes. Play `flutter_web`, then `connected_browser` after the artifact is ready.
If project policy permits pipeline variables, setting both
`CLINICS_RUN_FLUTTER=true` and `CLINICS_RUN_CONNECTED=true` runs the chain
automatically. This project's current policy rejects ad hoc pipeline variable
overrides, so manual Play is the verified route. Never point these tests at an application database.
The browser scenario uses synthetic accounts/patients and developer-only,
seven-day artifacts. Chromium on Linux does not verify iPhone Safari.

See [first milestone](../docs/FIRST_MILESTONE.md) for scope and the device test.

The bundled [Tajawal](https://github.com/google/fonts/tree/main/ofl/tajawal) font
(regular, medium, and bold) is distributed under its [SIL Open Font License](assets/fonts/tajawal/OFL.txt).
Colours, theme, and glass widgets come from the reusable package in
[packages/glass_ui](../packages/glass_ui).

## Voice assistant

Connected builds show a round microphone on every screen once the doctor signs in
and `GET /api/assistant/capabilities` reports the assistant as enabled. The
in-memory demo has no assistant. Press and hold, speak one request, and release; a
short tap starts listening until the next tap, for doctors who cannot hold. The
assistant opens the right screen with suggested fields marked, asks the doctor to
pick when two patients share a name, and never saves. On an open form it fills
only empty or untouched fields and asks before replacing anything the doctor
typed. See [Voice assistant](../docs/AI_ASSISTANT.md) for the server side.

Speech capture:
- Android: the app's own channel (`clinics/speech`, `MainActivity.kt`) uses the
  on-device recognizer when an Arabic model is installed (Android 12+; the
  installed-language check needs Android 13+). Otherwise, and after a `language`
  error, the app records 16 kHz mono PCM with the `record` package, wraps it as WAV
  in memory, and sends it to the server. Nothing is written to disk.
- Web: always records and sends audio. Browsers allow the microphone only on
  HTTPS or `localhost`, so test on `http://127.0.0.1:8080` locally and on an HTTPS
  origin from a phone.

Phone check with fictional data, after starting the backend with the assistant
enabled (see [backend setup](../backend/README.md#voice-assistant)):
1. From the appointment list, hold the microphone and say
   **احجز لمريض جديد اسمه رامي فارس رقمه صفر تسعة أربعة أربعة واحد اتنين تلاتة أربعة خمسة ستة بكرا الساعة عشرة الصبح**.
   The booking form opens with the name, number, tomorrow and 10:00 marked as
   suggested. Nothing appears in the list until you review and save.
2. Book two fictional patients with the same name, then ask to book one of them.
   A list with both phone numbers appears; the choice fills the form.
3. Type a name in the booking form, then dictate a different one. The app asks
   before replacing what you typed.
4. Deny the microphone, switch the backend assistant off, and go offline in turn.
   Each case shows a message and manual entry keeps working.
5. Record the phone model, Android version, whether the on-device path was used,
   and what was heard, for the evaluation notes.
