# Clinics administration app

The owner's Android app (D79, D81): sign in with a password and an authenticator code, then see the clinics,
activate or stop them, issue activation codes, define plans, set the trial length and the support number, and
read the revenue. It talks only to `/admin/api` (see `backend/openapi.yaml`).

- It holds no secret. The session token stays in memory: closing the app signs out. (A trusted phone also keeps a
  fingerprint-protected key in the phone's key store and a record of ids; neither can sign in without the fingerprint.)
- It is not on the public download page; the owner installs the APK from a private link.
- Texts are in `lib/l10n/app_ar.arb` (`flutter gen-l10n`).

```
flutter test
flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define=CLINICS_API_BASE=https://<server>
```

The server needs `CLINICS_SECRET_KEY`, `CLINICS_ADMIN_USERNAME`, and `CLINICS_ADMIN_PASSWORD` (backend/README).

## A clinic made by the owner, and WhatsApp

«عيادة جديدة» at the top of the clinics list makes a clinic for a doctor who did not register himself
(`POST /admin/api/clinics`): clinic name, doctor name, the phone he signs in with, his first eight-digit PIN, and the
trial days (starting from the trial set in the settings). The owner sends the phone and PIN to the doctor himself.
A clinic's page has a button that opens the doctor's WhatsApp chat (`url_launcher`, the same version as the clinic
app); a number written the Syrian local way gets 963.

## Corrections

On a clinic's page: free extension (days added with no payment), a new PIN for a doctor who forgot his (asks for a
fresh authenticator code), the clinic's unused activation codes with a cancel button each, voiding a payment recorded
by mistake (it stays listed, struck through, and leaves revenue; the licence is not changed), and lifting a final
revocation (the clinic becomes expired and needs activating). Under More, «حسابي» changes the owner's password (which
signs him out everywhere) and issues new recovery codes.

## Administrators and trusted phones (D92, a prototype on invented data)

Under More: «المديرون» (add an administrator, who gets a temporary password shown once, disable and enable one) and
«الأجهزة الموثوقة» (the phones that sign in with the fingerprint, and the switch for this phone). After a full sign-in a
phone that has a fingerprint is offered it once («تفعيل البصمة على هذا الهاتف؟»); later sign-ins and sensitive actions
can use the fingerprint instead of the password and the code (`docs/ADMIN_ACCESS.md`). A new administrator replaces the
temporary password at the first sign-in.

The fingerprint key and the small record of the trusted phone (device id, administrator id, username: no secret) are
behind `DeviceKeys` (`lib/device_keys.dart`). `PlatformDeviceKeys` calls the channel `clinics_admin/device_keys`, which
the Android side must implement (increment 3); until it exists the app reports no fingerprint and shows no option. The
review build and the tests use `DemoDeviceKeys`, which keeps everything in memory.

## The app's own update (D108)

After sign-in the app asks `GET /admin/api/app-update` for the newest build. When it is higher than its own, a window
offers it: the APK is downloaded from the private address, checked against its size and SHA-256, and handed to Android's
installer, which asks to confirm (the first time, Android also asks to allow installs from this app). The
`admin-release` workflow gives each build its number (`ADMIN_BUILD`) and, on main, writes the description to
`~/clinics/admin-release/latest.json` on the server. A build made by hand has no number and offers nothing. A phone with
an older app installs the first build that has this from the private link, once.

## Releases and the update policy

The «الإصدارات» tab lists the builds of the doctors' app and decides which update is optional or mandatory (server
rules: `docs/RELEASES.md`, "Update policy"). Anything that can force doctors to update or stop them (mandatory, revoke,
the minimum build, a maintenance window) is counted by the server first (a dry run), explained in plain words, and
sent only with a fresh authenticator code.

## Reviewing the screens without a server

A build made with `--dart-define=ADMIN_DEMO=true` talks to an in-memory stand-in with invented clinics
(`lib/demo.dart`): any name and password, code 123456; an administrator added in the app signs in with the temporary
password it showed, and a pretend fingerprint window stands for the system's. A normal build has no way to switch this on.

```
flutter build web --release --no-web-resources-cdn --dart-define=ADMIN_DEMO=true --output=build/web-demo
python -m http.server 8772 --bind 127.0.0.1 --directory build/web-demo
```

The web platform exists only for this review; the product is the Android app.

## The APK is built on GitHub

`.github/workflows/admin-release.yml` runs on every push that touches `admin/` or `packages/`, and by hand
(Actions, "admin-release", "Run workflow"). It analyses and tests the app, builds a release APK for arm64 phones,
signs it, checks that the signature is the admin key's, and attaches the APK, its SHA-256 and `RELEASE.txt` to the run
as the artifact `clinics-admin-apk` (kept 14 days). Nothing is published: only someone with access to the private
repository can download it.

- **Server address:** repository variable `ADMIN_API_BASE` (`https://host`), or else `https://<PILOT_HOST>`. A native
  build has no other way to find the server.
- **Version:** `versionName` comes from `pubspec.yaml`; `versionCode` is the run number, so a newer build always
  installs over an older one.
- **Signing key:** the admin app's own, not the doctors' app's. Created once with
  `scripts/New-AndroidKeystore.ps1 -App admin -SetGitHubSecrets`, which stores the four `ADMIN_ANDROID_*` secrets.
  Without them the job stops and says which one is missing. **Keep a copy of `.local/android-signing` off the laptop:**
  if the key is lost, the installed app can never be updated, only uninstalled and installed again.
- **Updates:** the app has no in-app update check (and no `version.json`): there is one user and no public host for
  it. To update, download the newer APK from GitHub and install it over the old one.
- **To get the APK on the phone:** `gh run download <run id> --name clinics-admin-apk`, or the run's page in a
  browser signed in to GitHub; compare the file with its `.sha256` before installing. A run on main also publishes it
  at the private address `https://<PILOT_HOST>/download/<ADMIN_DOWNLOAD_KEY>/mina-admin.apk`, the same for every version (D105).
