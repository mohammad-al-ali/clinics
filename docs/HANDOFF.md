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

- Phases 1 to 4 done. Permanent download link serves the doctors' app build 9 (0.1.9).
- Phase 5: `pilot` run 51456909159 green (server and app tests, route isolation test included); secret and dependency
  scans green. The `security` workflow stays **red on the container images** (caddy:2, mysql:8.4, eclipse-temurin:21-jre):
  decide what to update by pulling new images and what the owner accepts in writing (criterion 7).
- **Tomcat 11.0.30 is not deployed.** The server runs 11.0.27 (critical advisories). The deploy needs a fresh backup, a
  restore drill and the owner's approval.
- The pilot instance was **stopped by the owner** in the AWS console to save credits. Nothing works against it, and no
  nightly backup runs, until it is started again. The address is an Elastic IP and does not change.
- Then: phase 6 (load and memory), phase 7 (full pass on a phone). Also open: the app container runs as root.
- D93 (archive/delete patients, delete appointments and visits) is for after the beta starts.

## Not in git (needed for server and release work)

`.local\` (backup key, signing keys, release token), the server SSH key, the pinned host key and the host `.env` are in the
owner's encrypted file `clinics-secrets-*.tar.gz.gpg` (see `deploy/pilot/README.md`, "Second copy of the secrets"). Never
commit any of them. The Flutter SDK and Maven repository under `.tools\` are per computer.
