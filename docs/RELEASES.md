# Releases and updates (Android)

Decision D31. Zero cost: GitLab CI and GitLab Pages only. No Google Play, no paid service.

> **Update (D85, 2026-12-20): the doctors' app is now released by GitHub Actions**, workflow
> `.github/workflows/android-release.yml`, and published on the pilot server. The GitLab `pages` job below was never
> run and is not used. The rest (version.json, optional and required updates, the signing key) still holds.

## The GitHub release (D85)
- **Start it by hand:** GitHub › Actions › android-release › Run workflow. It is not run on every push: a release takes
  15 to 25 minutes of the free Actions allowance of a private repository.
- **Job `build`:** stops with a clear message unless the four secrets `ANDROID_KEYSTORE_BASE64`,
  `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` and the variable `PILOT_HOST` exist. Then
  `flutter analyze`, `flutter test`, and a signed arm64 release APK with `--dart-define=CLINICS_DEMO=false`,
  `CLINICS_API_BASE=https://<PILOT_HOST>` (native builds have no same-origin fallback) and
  `CLINICS_UPDATE_URL=https://<PILOT_HOST>/download`. `versionCode` is the run number. Afterwards `apksigner` checks the
  signature (a debug key is refused) and `aapt2` checks the package name and version code. The key and its properties
  file exist only inside that step. The symbols of the obfuscated build are kept as an artifact for 30 days.
- **Job `publish`:** needs the `pilot` environment and the SSH secrets of the pilot pipeline, never the signing key. It
  refuses a `versionCode` that is not above the published one (so re-run a failed publish as a **new** run), copies the
  four files to `~/clinics/download` on the server (the APK first, `version.json` last), then downloads the public
  address without a login and compares the sha256.
- **Public address for doctors:** `https://<PILOT_HOST>/download/` (the QR on that page holds it). Caddy serves the
  folder read-only (deploy/pilot). The address changes if the pilot host name changes, and then a new APK is needed.
- **Only fictional data.** The APK talks to the pilot server (D52, D82). Real patients need paid hosting first.
- **Keys:** one key per app (`scripts/New-AndroidKeystore.ps1 -App clinics`). The admin app has its own secrets and
  workflow. The key files are in `.local\android-signing`; copy that folder off this computer, because a lost key
  means every doctor must uninstall and reinstall.
- **Checked:** the first run is the check; see the report that came with it.

## What the owner gets
- One QR code that never changes: [docs/qr/clinics-download.png](qr/clinics-download.png) (SVG beside it). It holds the address `https://muhbackend.gitlab.io/clinics/`.
- That address is a download page that always offers the newest APK. Print the QR once; later releases need no new code.
- Every push to the default branch (`main`) builds, signs, and publishes a new release. Nothing else is needed.
- In the app, المزيد › «الإصدار … ›» checks for a newer build and installs it. A card also appears on start when one exists.

## How a release is made
CI job `pages` (stage `deploy`) runs on every push to the default branch:
1. Checks that the four signing variables exist; otherwise it stops with a clear message (below).
2. Runs `flutter analyze` and `flutter test`. A failing test publishes nothing.
3. Builds a release APK for arm64 phones, signed with the release key, with `versionCode` = the pipeline number. That number only ever grows, which Android requires for updates.
4. `scripts/release/build_pages.py` writes `public/`: `clinics.apk`, `version.json`, the download page, and the QR of the page address. GitLab Pages publishes it, replacing the previous site. So there is only ever one link and it always holds the latest.

The pipeline minutes of the free GitLab plan are limited (400 a month on GitLab.com at the time of writing). A release job takes about 15 to 25 minutes, so about 15 to 25 pushes a month. Merge in batches rather than pushing every small commit to `main`, or tell me if the limit becomes a problem.

## One-time setup the owner does
1. **Create the signing key**: run `.\scripts\New-AndroidKeystore.ps1`. It writes the key and four values to `.local\android-signing` (git-ignored) and prints no secret.
2. **Back it up** outside this computer. Android only installs an update signed by the same key. If the key is lost, nobody can update: everyone must uninstall and reinstall.
3. **Add four CI variables** in GitLab › Settings › CI/CD › Variables, with Protected on (Masked where GitLab allows it): `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`. Values are in `gitlab-variables.txt`.
4. **Turn on Pages and make it public**: Settings › General › Visibility › Pages: «Everyone». Without this the link asks for a GitLab login and doctors cannot open it. Only the APK, `version.json`, and the page are published, not the repository.
5. **Optional, the server address**: add a CI variable `CLINICS_API_BASE` (for example `https://api.example.com`) so the APK connects to a server. Left empty, the APK is the in-memory demo with no assistant. The server itself is a separate deployment task.
6. **Merge the feature branch into `main`**. The job runs only on `main`.

## version.json (the contract)
Published at `<site>/version.json`. The app reads it; a person or tool can too.

```json
{
  "schema": 1,
  "versionName": "0.1.0",
  "versionCode": 57,
  "minSupportedVersionCode": 40,
  "apkUrl": "https://muhbackend.gitlab.io/clinics/clinics.apk",
  "sha256": "…",
  "sizeBytes": 21345678,
  "releasedAt": "2026-11-21T11:20:16Z",
  "notes": "the commit title"
}
```
- `versionCode` is the build number and decides what is newer. `versionName` is only for display.
- `minSupportedVersionCode` makes an update **required** (below).
- The app ignores a document that is incomplete, not `schema` 1, or whose `apkUrl` is not `https` on the same host as `version.json`. A tampered document therefore cannot send a doctor to another site.
- `sha256` lets anyone verify the downloaded file; the download page shows it too.

## Optional and required updates
| Case | Rule | What the doctor sees |
| --- | --- | --- |
| Current | build ≥ `versionCode` | «أنت على أحدث إصدار» in المزيد |
| Optional | `minSupportedVersionCode` ≤ build < `versionCode` | A card at the top: «يتوفر إصدار جديد» with «تحديث» and «لاحقًا». «لاحقًا» hides it until the app restarts. المزيد always offers the update |
| Required | build < `minSupportedVersionCode` | A full screen «تحديث مطلوب» with «تحديث الآن» and «ثبّتُّ التحديث، تحقق مجددًا». It cannot be dismissed |

**Making an update required is a deliberate edit** of `mobile/update-policy.json`:
```json
{ "minSupportedVersionCode": 57 }
```
Set it to the build number of the release that must be installed. Do it only when an older build can no longer work, for example when the server changes in a way old apps cannot read. Everything else stays optional automatically. The job refuses a value above its own build number, so a typo cannot lock everyone out.

**Best practices followed**
- Required is rare and explicit; optional is the default and never nags (one card, postponable).
- A failed check never blocks: without a connection, or when the page is down, the doctor keeps working. Only a document that was read can block.
- A required screen is rechecked every time the app returns, so installing the fix unblocks it at once.
- Ordinary checks run on start and when the app returns after 6 hours or more, and on demand from المزيد. The request is cache-busted and times out after 8 seconds.
- Local builds (build 0, and the web) never check or prompt.
- Updates are signed with one stable key, and `versionCode` only grows, so Android installs them over the old app and keeps its data.
- The blocking screen says the data is on the server and will not be lost.

**Limits to know**
- Without Google Play the app cannot install itself silently. «تحديث» opens the APK in the browser; the doctor taps the downloaded file and Android asks to confirm. The first install also asks to allow installs from the browser.
- A required update blocks the app screen, but the server is the real gate. When the server needs it, it should refuse requests from builds below a minimum, and that check belongs with the server deployment task.
- arm64 phones only (nearly all current Android phones). A 32-bit phone needs another build.

## Checked
Unit and widget tests cover reading and rejecting `version.json`, current/optional/required, a failed check not blocking, a required state clearing after a fix, the cache-busting request, the optional card and its postponing, and the required screen. `build_pages.py` was run with a stand-in APK to check `version.json`, the page, and its escaping. The CI job itself has not run: it needs the signing variables and a push to `main`.
