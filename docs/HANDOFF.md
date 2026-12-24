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

## Not in git (needed for server and release work)

`.local\` (backup key, signing keys, release token), the server SSH key, the pinned host key and the host `.env` are in the
owner's encrypted file `clinics-secrets-*.tar.gz.gpg` (see `deploy/pilot/README.md`, "Second copy of the secrets"). Never
commit any of them. The Flutter SDK and Maven repository under `.tools\` are per computer.
