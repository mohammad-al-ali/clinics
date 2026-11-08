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

The connected build currently targets browsers only. Android/iOS builds need
deliberate native cookie/session transport. Attachments, dental visits, statistics,
appointment rescheduling/status, and voice drafts are not yet connected in Flutter.
Native iPhone dictation is a separate, unverified experiment.

## CI verification

`flutter_web` analyzes/tests and builds both modes. `connected_browser` uses the
connected artifact with a disposable MySQL service and the real Spring backend.
It runs Maven verification, then the Chromium scenario in
`scripts/test_connected_browser.py`. Jobs are manual by default to conserve CI
minutes. Set both `CLINICS_RUN_FLUTTER=true` and `CLINICS_RUN_CONNECTED=true` to
run the chain automatically. Never point these tests at an application database.
The browser scenario uses synthetic accounts/patients and developer-only,
seven-day artifacts. Chromium on Linux does not verify iPhone Safari.

See [first milestone](../docs/FIRST_MILESTONE.md) for scope and the device test.

The bundled [Noto Sans Arabic](https://github.com/google/fonts/tree/main/ofl/notosansarabic)
font is distributed under its [SIL Open Font License](assets/fonts/OFL.txt).
