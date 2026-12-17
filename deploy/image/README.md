# The container image

Status: written on 2026-12-17; **not built yet** (Docker is not installed on the development machine, and
no host is chosen, D57). It follows what `deploy/pilot` already does: the server and the Flutter web client
answer on one origin, so the app needs no CORS and the session cookie stays on one host.

## What is in it
- the Spring server (`clinics.jar`, built inside the image from `backend/`);
- the web client built with `CLINICS_DEMO=false` (`mobile/build/web-connected`), served by the server;
- no database, no HTTPS, no credentials. The host provides HTTPS in front of port 8080 and a MySQL 8.4
  database (D12). The Android app is not in the image; it points at the same address (docs/RELEASES.md).

## Build
```powershell
scripts/Build-Image.ps1 -Tag clinics:local
```

## Run
| Variable | Meaning |
| --- | --- |
| `DB_URL` | `jdbc:mysql://HOST:3306/clinics?connectionTimeZone=UTC&forceConnectionTimeZoneToSession=true` plus the TLS options the database host needs |
| `DB_USERNAME`, `DB_PASSWORD` | the application's database account; the schema is created by Flyway at start |
| `PORT` | default 8080 |
| `SESSION_COOKIE_SECURE` | default `true`; keep it, and serve the app only over HTTPS |
| `CLINICS_REGISTRATION_ENABLED` | default `false`. A clinic is created by the super admin, which is not built (increment 1.5). Open it only while the first clinics are created, then close it |
| `ASSISTANT_ENABLED`, `ASSISTANT_API_KEY` | the voice assistant stays off unless both are set; set the key only as a host secret |

Health check: `GET /api/health` answers 200, or 503 when the database is down. It shows nothing else.

## Before real patient data
- HTTPS in front of the container, on a stable address (DECISIONS pending 9).
- Automatic daily database backups kept off the host, and one restore tried (ROADMAP 1.6).
- A host whose terms allow the clinic's location and health data (D52, D57).
