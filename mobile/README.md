# Clinics Flutter web client

Arabic RTL Today, same-day arrival booking, and minimal patient records.
Search patients by name or phone; booking can create a new patient or use the
selected record. Use fictional data only. There are two explicit build modes:

- Default demo: in-memory records, no API requests, resets on reload.
- Connected web: register/login, restore cookie session, list arrivals for a
  selected clinic-local day, book a new/existing patient, search paged records,
  read and edit name/phone with version conflict protection, and logout.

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
flutter run -d edge
```

Use `chrome` instead of `edge` when Chrome is the configured development browser.
To verify the prototype:

```powershell
flutter analyze
flutter test
flutter build web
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
input is set, and the in-memory demo when it is empty.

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

The bundled [Noto Sans Arabic](https://github.com/google/fonts/tree/main/ofl/notosansarabic)
font is distributed under its [SIL Open Font License](assets/fonts/OFL.txt).

## Android voice test

Use the native Android debug APK from the `android_apk` GitLab job. This
build uses fictional, in-memory records. The microphone requires Android 12+
and the installed Android on-device recognition service to accept `ar-SA`.
The app uses the [on-device SpeechRecognizer](https://developer.android.com/reference/android/speech/SpeechRecognizer#createOnDeviceSpeechRecognizer(android.content.Context))
and parses explicitly labeled fields locally. The recognizer can end a phrase
after silence. Each capture is limited to 15 seconds.

1. Install the APK, open **موعد جديد**, and keep **مريض جديد** selected.
2. Hold **اضغط مطوّلًا للإملاء**. Allow the microphone on first use, then hold
   again. Say **الاسم لينا حسن، رقم الهاتف صفر تسعة أربعة أربعة واحد اثنين ثلاثة أربعة خمسة ستة**
   and release. Verify that the two editable fields show `لينا حسن` and `0944123456`.
3. Enter a different name manually and dictate both fields again. Verify that
   the manual name stays intact. Check that cancel, microphone denial, and
   unavailable recognition leave manual entry usable.
4. Repeat in airplane mode. Record the Samsung model, Android version, language
   availability, and the exact fictional fields recognized. Verify the form
   changes only after release and that saving still requires the booking action.

With USB debugging enabled and the phone authorized, install with
`adb install -r app-debug.apk`. Automated tests use an injected transcript to
verify form behavior. Microphone and language availability require the phone.
