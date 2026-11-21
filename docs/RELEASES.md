# Releases and updates (Android)

Decision D31. Zero cost: GitLab CI and GitLab Pages only. No Google Play, no paid service.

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
