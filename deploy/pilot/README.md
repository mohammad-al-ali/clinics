# Clinics synthetic-data HTTPS pilot

This package serves Flutter and the Spring API on a single HTTPS origin. Caddy publishes ports 80 and 443.
Spring and MySQL use private container networks and publish nothing. MySQL and Caddy certificate state each
have a persistent Docker volume.

**Fictional records only.** The host is a free-plan AWS account (D82). The plan ends after six months or when
the credits run out, it has no backups worth the name, and it is not a place for real patients (D52).

The target is one Ubuntu EC2 instance (`t3.micro`, 1 GiB, 8 GiB disk, Frankfurt) with an Elastic IP. Before
launch, check the account's current plan, credits and expiry. The Elastic IP and the disk are billed from the
credits even while the instance is stopped.

## 1. Build the release on the development machine

```powershell
scripts/Package-Pilot.ps1 -BuildServer   # Maven, offline, tests skipped; heavy
scripts/Package-Pilot.ps1 -BuildWeb      # Flutter web, CLINICS_DEMO=false; heavy
scripts/Package-Pilot.ps1                # collects the archive; refuses a build older than its sources
```

Run the two builds one at a time on a small laptop. The result is `build/pilot/clinics-pilot-release.tgz` (about
43 MB: the web client bundles its own CanvasKit) with a `.sha256` file, and a `RELEASE.txt` inside that records
the commit and whether the working tree was dirty. It contains no secrets; `.env` is made on the server.

## Pipeline (GitHub Actions)

`.github/workflows/pilot.yml` does steps 1 and 3 from GitHub's servers, in two stages, so the laptop builds nothing.

| Stage | When | What |
|---|---|---|
| **Build** | every push touching `backend/`, `mobile/`, `packages/` or `deploy/pilot/`; or by hand | server tests on a disposable MySQL, `flutter analyze` and `flutter test`, the web build, one archive with its SHA-256 as a 7-day artifact |
| **Deploy** | a push to the branch named by the variable `DEPLOY_BRANCH` (default `main`), or a manual run with "deploy" ticked | checks the hash, uploads over SSH, replaces the jar and web files, restarts the server, then waits for `/api/health` to answer 200 |

The server's `.env` and the database volume are never touched by the pipeline. Create `.env` once (section 3).
A failed deployment keeps the previous jar next to the new one as `~/clinics/clinics.jar.previous`.

**One-time setup** (repository Settings, Secrets and variables, Actions; and Environments, `pilot`):

| Kind | Name | Value |
|---|---|---|
| Secret | `DEPLOY_SSH_KEY` | a private key made only for deployment (`ssh-keygen -t ed25519 -f deploy_key -N ""`); its `.pub` line goes into `~/.ssh/authorized_keys` on the server. Not the AWS key pair. |
| Secret | `DEPLOY_KNOWN_HOSTS` | the output of `ssh-keyscan -t ed25519 <elastic-ip>`, checked against the host key the server shows (the pipeline refuses an unknown or changed host) |
| Variable | `DEPLOY_HOST` | the Elastic IP |
| Variable | `PILOT_HOST` | the HTTPS name, for example `3-66-126-226.sslip.io` |
| Variable | `DEPLOY_USER` | optional, default `ubuntu` |
| Variable | `DEPLOY_BRANCH` | optional, default `main` |

Notes:
- The security group allows SSH from anywhere (the owner's address changes), so GitHub's runners can reach it. The
  only protection is the key; the deployment key can run commands on the server, so keep it in the `pilot`
  environment and add a required reviewer there if you want a click before every deployment.
- Private repositories on a free GitHub account have a monthly allowance of Actions minutes. A run is roughly
  10 to 20 minutes (Flutter is downloaded each time); check Settings, Billing before relying on it.
  GitHub charges nothing unless a payment method and a spending limit are set up.
- Actions are pinned to a commit and only GitHub's own actions are used. To update one, look up the new commit.
- Verified on 2026-12-20: a manual run (Build, then Deploy) from `feature/voice-assistant` succeeded, `/api/health` answered 200 over HTTPS with a Let's Encrypt certificate for the `sslip.io` name, and Docker 29 and Compose 2.40 installed from Ubuntu 26.04's own packages. Right after start the three containers used about 260 MiB and the host had 430 MiB of swap in use; a load test was not done, so 1 GiB is plausible, not proven.
- The secrets above were added as repository secrets, not environment secrets, which the workflow also accepts.

## 2. Prepare the host once

Replace `<elastic-ip>` and the key path. The key file never goes into the repository.

```powershell
scp -i C:\Users\<you>\.ssh\<key>.pem .\build\pilot\clinics-pilot-release.tgz ubuntu@<elastic-ip>:~/
ssh -i C:\Users\<you>\.ssh\<key>.pem ubuntu@<elastic-ip>
```

On the host. A 1 GiB machine needs swap; the package names below were not tried on Ubuntu 26.04.

```sh
sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile && sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
sudo apt-get update && sudo apt-get install -y docker.io docker-compose-v2
sudo usermod -aG docker "$USER"    # then log out and in again
```

## 3. Start the stack

The security group made at launch allows TCP 80, 443 and 22 from anywhere; SSH is protected only by the key
(the owner's address changes, so it is not restricted to one IP). Point a hostname at the Elastic IP: `<ip with dashes>.sslip.io` (for 3.66.126.226, `3-66-126-226.sslip.io`) is a free
wildcard-DNS service run by a third party whose terms were not read; use a domain you own for anything longer.

```sh
rm -rf ~/clinics/web && mkdir -p ~/clinics && tar -xzf ~/clinics-pilot-release.tgz -C ~/clinics && cd ~/clinics
(
  set -euC
  umask 077
  printf 'PILOT_HOST=%s\nDB_PASSWORD=%s\nMYSQL_ROOT_PASSWORD=%s\nCLINICS_SECRET_KEY=%s\nCLINICS_REGISTRATION_ENABLED=true\n' \
    '<ip with dashes>.sslip.io' "$(openssl rand -hex 32)" "$(openssl rand -hex 32)" "$(openssl rand -base64 32)" > .env
)
docker compose config --quiet
bash images/build.sh
docker compose up -d --wait --wait-timeout 300
```

The three images are built on the host (`images/`): the published Caddy, Java and MySQL images with the operating system's
security updates, and a Caddy binary that the pipeline compiles with current libraries (the release archive carries it).
Every deployment rebuilds them from the newest base images before it changes anything, and the `security` workflow builds
and scans the same ones weekly.

`.env` is made once and kept next to the database volume between releases (extracting a new release does not
touch it). Never print it or the output of `docker compose config` without `--quiet`; both contain secrets.

`CLINICS_REGISTRATION_ENABLED=true` lets anyone who reaches the address create a clinic (D81), which the pilot
needs to be tested. It is set in `compose.yaml` (D106); the value in `.env` is no longer read.
To create the first administrator, add `CLINICS_ADMIN_USERNAME` and `CLINICS_ADMIN_PASSWORD` once, restart,
and remove the password from `.env`.
`scripts/Pilot-Admin.ps1` does this without the password appearing anywhere (`-Action Enable`, then `-Action Disable`).
Done on 2026-12-22: the first administrator was created and enrolled, and the bootstrap password was removed from the host `.env`.

## 4. Check it

```sh
curl -fsS https://<host>/api/health                                   # 200
curl -s -o /dev/null -w '%{http_code}\n' http://<host>/                # redirect to https
curl -s -o /dev/null -w '%{http_code}\n' https://<host>/api/auth/me    # 401 when anonymous
docker stats --no-stream; free -m                                     # memory
```

Then open the host in a browser, register a synthetic clinic and patient, edit the record, refresh, sign out and
refresh again, and confirm the session cookie is `Secure` and `HttpOnly`. Repeat on an iPhone and an Android
phone. The Flutter app's server address is `https://<host>`.

## Download page for the Android app (D85)

Caddy serves `~/clinics/download` read-only at `https://<host>/download/`, with no login: the APK, `version.json`,
the page, and its QR, put there by the `android-release` workflow (docs/RELEASES.md). Nothing else is reachable.
Create the folder once as the deploy user **before** starting the proxy with this configuration, or Docker makes it as
root and the workflow cannot write to it:

```sh
mkdir -p ~/clinics/download
```

A release archive does not touch this folder. Check it with `curl -sI https://<host>/download/version.json` (200 once
a release was published, 404 before).

## Backups (fictional data only until the owner says otherwise)

Verified on 2026-12-20 on the pilot host (database of 30 tables and 26 rows, so the timings say little about real data).

- **What:** `deploy/pilot/backup/backup.sh` runs nightly at 02:30 UTC from cron as the deploy user. It dumps the `clinics`
  database with `mysqldump --single-transaction`, compresses it, and encrypts it with a **public** gpg key. The private
  key is not on the host (checked after setup: zero secret keys in the host keyring), so a dump taken from the disk,
  a snapshot or an off-site copy is unreadable without it. The password is read inside the database container.
- **Retention:** the newest 7 dumps plus the newest dump of each of the 4 older weeks. A dump is refused if the disk has
  under 100 MB free, and a bad file never replaces a good one.
- **Off the instance:** `scripts/Pilot-Backup.ps1 -Action Pull` copies new dumps to `.local\backups` on the owner's computer
  and checks each against the host's checksum list. That costs nothing but is still one computer: copy `.local\backups`
  and, separately, `.local\backup-key` somewhere outside it. The key and the dumps together open everything; apart they do not.
  S3 would need an IAM user and a bucket in the AWS account: not created, it needs the owner's approval and its cost is unverified.
- **Restore drill:** `scripts/Pilot-Backup.ps1 -Action Drill` restores the newest dump into a scratch database
  `clinics_restore_drill` on the host, counts every table's rows, compares them with the live database, prints the timings
  and drops the scratch database. The private key and its passphrase travel over the SSH connection into a RAM disk that is
  wiped at exit. Measured once: decrypt and load 2.5 s, counting 0.4 s, total 3.0 s, 0 tables differing. Repeat it after every
  change to the scripts, and with realistic data before real patients (time grows with size).

One-time setup, from the owner's computer (the SSH key is the deployment key, the pinned host key file is the one made in
"Prepare the host"):

```powershell
scripts/Pilot-Backup.ps1 -Action NewKey                       # private key + passphrase in .local\backup-key (git-ignored)
scripts/Pilot-Backup.ps1 -Action Setup  -SshKey $env:USERPROFILE\.ssh\clinics_deploy
scripts/Pilot-Backup.ps1 -Action Run    -SshKey $env:USERPROFILE\.ssh\clinics_deploy   # first backup now
scripts/Pilot-Backup.ps1 -Action Drill  -SshKey $env:USERPROFILE\.ssh\clinics_deploy
```

Not covered: loss of the private key (no dump can then be read), loss of the host between a backup and the last write
(up to a day), point-in-time recovery, and the dump files sitting on an unencrypted disk (they are encrypted themselves).
**The 8 GiB disk was 96% full on 2026-12-20** (the OS, Docker's images and the 2 GiB swap file): a larger volume
or a smaller swap file is needed before the data grows.

## Alerts

The owner gets an e-mail when the pilot stops answering or the nightly backup fails. It uses the free plan of
[Healthchecks.io](https://healthchecks.io), a dead man's switch: the host pings a secret URL, and the service sends the
e-mail when a failure ping arrives or the pings stop. A ping is a plain request with no body and no data; the service sees
the host's address and the time.

Create two checks there, with the e-mail integration enabled on both:

| Check | Pinged by | Period | Grace |
|---|---|---|---|
| Server | `alerts.sh alive`, every 5 minutes, after `https://<PILOT_HOST>/api/health` answered 200 | 5 minutes | 10 minutes |
| Backup | `alerts.sh backup`, the nightly 02:30 UTC line that runs `backup.sh` | 1 day | 2 hours |

Then, from the owner's computer (after the backup setup above):

```powershell
scripts/Pilot-Alerts.ps1 -Action Setup  -SshKey $env:USERPROFILE\.ssh\clinics_deploy   # asks for the two ping URLs, hidden
scripts/Pilot-Alerts.ps1 -Action Test   -SshKey $env:USERPROFILE\.ssh\clinics_deploy   # a "DOWN" e-mail, then "UP"
scripts/Pilot-Alerts.ps1 -Action Status -SshKey $env:USERPROFILE\.ssh\clinics_deploy
scripts/Pilot-Alerts.ps1 -Action Remove -SshKey $env:USERPROFILE\.ssh\clinics_deploy
```

The URLs are secrets (anyone holding one can fake or hide an alert). They are typed at a hidden prompt, travel over SSH on
standard input and are kept only in `~/clinics/backup/ping-urls` (mode 600) on the host. Setup takes one backup, so the
first ping of the backup check is a real result. A later `Pilot-Backup.ps1 -Action Setup` keeps the alerting line.

**What an alert means, and first steps** (run `-Action Status` first):

- **Server, failure:** the host is running but health did not answer 200 in three tries. On the host:
  `cd ~/clinics && docker compose ps`, `docker compose logs --tail 100 app proxy db`, `free -m`, `df -h /`. Read logs on the
  host; do not paste them elsewhere without checking them for private data. A long deployment or restart can cause one.
- **Server, no ping:** the host, its network or cron is down. Check the instance's state and the plan's credits in the AWS
  console, then try `https://<host>/api/health` and SSH.
- **Backup, failure or no ping:** read the end of `~/clinics/backup/backup.log` (exit 2: under 100 MB free; exit 3: not set
  up). Fix the cause, then `scripts/Pilot-Backup.ps1 -Action Run`. A manual run does not ping, so the check stays red until
  the next nightly run or another `Pilot-Alerts.ps1 -Action Setup`.

**Limits.** The server check runs **on** the host: it detects a dead host or a broken stack, but not every problem of the
network outside it (a user's provider, a block, some DNS faults). It does not watch disk space, memory or certificate
expiry until they break a request or a backup. A successful backup ping says a valid encrypted file was made, not that it
was pulled off the host or can be restored. An alert that is not read helps nobody, and free-plan terms can change: check
them before relying on the service.

## Second copy of the secrets

`scripts/Pilot-SecondCopy.ps1` puts the dump key and its passphrase, the Android signing keys, the release token, the server SSH
key and the host `.env` into one file encrypted with a passphrase the owner chooses (gpg, AES-256), then opens it again to
check it. Copy the file off the owner's computer and keep the passphrase apart from it (on paper). Run it again after any of
those secrets changes. The dumps themselves are in `.local\backups` and are copied separately (they are already encrypted).
To open the file (Git Bash): `gpg --decrypt <file> | tar -xzf -`.

## Rollback of a deployment (fictional data only until the owner says otherwise)

Kept before the 2026-12-22 deployment of 0abe06f, nothing deleted: `~/clinics/clinics.jar.previous` (the jar that ran before),
`~/clinics/web.previous` (the web folder that ran before; the pipeline keeps only the jar, so this copy is made by hand before a
deployment that changes the web client), the dumps in `~/clinics/backup/dumps` and `.local\backups` on the owner's computer,
and, until 2026-12-22, the old unencrypted root volume `vol-027f5eb96b39d7eb8` and its snapshot `snap-0db91cf130a231ba4`. Both were deleted on 2026-12-22 on the owner's decision once the encrypted 12 GiB volume `vol-0f36ad68944f1cf72` (Encrypted, key `aws/ebs`) had been verified; the encrypted snapshot `snap-0b2bdc6e3c3c2257e` (the volume's source) remains. Rolling back to the old disk is therefore no longer possible: the dumps are the way back.

**Server only (no database change needed, for example a failed start or a bad screen).** On the host:

```bash
cd ~/clinics && docker compose stop app
cp -f clinics.jar.previous clinics.jar && rm -rf web && cp -a web.previous web
docker compose up -d --force-recreate --no-deps --wait app
```

**Database as well (a migration failed or damaged data).** A newer jar adds tables the dump does not know, so the database is
dropped and recreated, not loaded over. Stop the server first, restore the previous jar and web as above (without the last
line), then run this in Git Bash on the owner's computer from the repository root. It needs the private key and passphrase in
`.local\backup-key`; neither is ever copied to the host. Replace `<dump>` with a file from `.local\backups`:

```bash
SSH="ssh -i $USERPROFILE/.ssh/clinics_deploy -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=build/known_hosts_pilot ubuntu@3.66.126.226"
export GNUPGHOME="$(mktemp -d)"
gpg --batch --pinentry-mode loopback --passphrase-file .local/backup-key/passphrase.txt --import .local/backup-key/backup-private.asc
$SSH 'cd ~/clinics && docker compose exec -T db sh -c "mysql -uroot -p\"\$MYSQL_ROOT_PASSWORD\" -e \"DROP DATABASE clinics; CREATE DATABASE clinics CHARACTER SET utf8mb4\""' </dev/null
gpg --batch --pinentry-mode loopback --passphrase-file .local/backup-key/passphrase.txt --decrypt .local/backups/<dump> | gunzip \
  | $SSH 'cd ~/clinics && docker compose exec -T db sh -c "exec mysql -uroot -p\"\$MYSQL_ROOT_PASSWORD\" clinics"'
rm -rf "$GNUPGHOME"
```

Then `docker compose up -d --wait app` on the host. Check `/api/health` and the row count of `flyway_schema_history`
(24 before the 2026-12-22 deployment). The same pipeline was run on 2026-12-22 against a scratch database: 30 tables and
24 migration rows restored in 3 s, then the scratch database was dropped. Everything written after the dump is lost, so take a
fresh dump first whenever the database still works. The encrypted snapshot is a one-off copy of the disk from 2026-12-20; it keeps costing a little each month until the owner deletes it.

## Inviting a doctor (closed beta)

Registration is open since D106 (`deploy/pilot/compose.yaml`), so this section applies only if it is closed again: then a doctor gets in when the owner creates
the clinic and the doctor's account himself, through the tested administrator route `POST /admin/api/clinics` (no step-up
is required for it; it records `CLINIC_CREATED` in the administrator audit). The admin app has no screen for it yet, so
`scripts/New-BetaClinic.ps1` does it from the owner's Windows computer (Windows PowerShell 5.1, no modules).

**Needs:** the administrator account with its authenticator already enrolled (created once with the bootstrap variables; see
the first administrator in `backend/README.md`). The owner has run the invitation script against the pilot
(`docs/LAUNCH_READINESS.md`); the sample-data option described below has **not been run against any server**.

```powershell
$env:CLINICS_PILOT_HOST = 'https://<host>'      # or pass -Server each time; anything that is not https is refused
.\scripts\New-BetaClinic.ps1 -ClinicName 'عيادة التجربة' -DoctorName 'د. اسم تجريبي' -Phone '+963900000000'
.\scripts\New-BetaClinic.ps1 -Server https://<host> -ClinicName '...' -DoctorName '...' -Phone '+9639XXXXXXXX' -Email 'a@b.test' -TrialDays 30
.\scripts\New-BetaClinic.ps1 -ClinicName '...' -DoctorName '...' -Phone '+9639XXXXXXXX' -WhatIf   # prints the plan, calls nothing
```

It asks for the administrator username, the password (hidden) and the current authenticator code (six digits, or a recovery
code). Without `-TrialDays` it reads the platform's trial length from `GET /admin/api/settings` and refuses to continue when
that is 0 (pass `-TrialDays`). Only fictional data goes into a beta clinic.

PIN rules:
- The script makes a random 8-digit PIN that the server's `PinPolicy` accepts, and prints it **once**, with the clinic name and
  the doctor's phone. Nothing else sensitive is printed; the password, the code, the tokens and the PIN are never written to a
  file, a command line or a log.
- Send the PIN to the doctor privately (a direct message to that doctor, not a group, not an email subject) and tell the doctor to
  change it after signing in. If the screen was lost before the PIN was sent, do not guess: reset it with
  `PUT /admin/api/clinics/{id}/doctor-pin` (needs a step-up) and send the new one.
- A phone number already used by another account answers 409; a locked address answers 429 with the seconds to wait.

### Fictional sample data

`scripts/Add-BetaSampleData.ps1` signs in **as the doctor** (session cookie and CSRF token, like the app) and adds a small
fictional set: 12 patients (names ending in «تجريبي», phones `+963900000xxx`), 4 medical histories (one penicillin allergy),
10 appointments today and over the next 5 days, 4 visits, 6 teeth, 4 charges, 3 payments and 2 prescriptions (one raises the
allergy warning).

```powershell
# Invite and fill in one go (the new PIN is printed first and passed on in memory)
.\scripts\New-BetaClinic.ps1 -ClinicName '...' -DoctorName '...' -Phone '+9639XXXXXXXX' -WithSampleData

# Or fill an existing clinic later (asks for the doctor's PIN, hidden)
.\scripts\Add-BetaSampleData.ps1 -Phone '+9639XXXXXXXX'
.\scripts\Add-BetaSampleData.ps1 -Server https://<host> -Phone '+9639XXXXXXXX' -WhatIf   # prints the plan, calls nothing
```

- **The data stays:** the API has no route that deletes a patient. Use it only for a clinic meant for fictional data, never one
  where a doctor will keep real records.
- Running it again adds only what is missing and changes nothing that is there; dates stay those of the first run.
- It stops at the first unexpected answer and names the step. It needs a licence that allows writing, the doctor's account
  (not a staff member's) and a clinic time zone it knows (`Asia/Damascus` and other all-year UTC+3 zones).
- With `-WithSampleData`, exit code 2 means the clinic was created but the sample data is incomplete: run
  `Add-BetaSampleData.ps1` with the printed PIN.
- The script holds Arabic text; keep it saved as UTF-8 with a byte order mark.

## Memory

The limits in `compose.yaml` (server 512 MB with a 256 MB heap, MySQL 450 MB with a 128 MB buffer pool and
no performance schema, proxy 96 MB) are estimates made without running the stack, and together they exceed 1 GiB
on purpose, with 2 GiB of swap behind them. Read `docker stats` and `free -m` after the first registration. If
containers restart with out-of-memory exits or the machine swaps constantly, stop the instance and change its type
to `t3.small` (2 GiB), then raise `mem_limit` and `-Xmx` together.

## Stop, start, end

- **Stop** the instance in the console to stop the compute charge. The Elastic IP, the disk and the data stay, and
  the address does not change. Containers come back by themselves (`restart: unless-stopped`); run the checks again.
- **Release** the Elastic IP and **terminate** the instance when the pilot ends; terminating deletes the data.
  Confirm in the console that the resources and the charges have stopped.
- `docker compose down` stops the containers and keeps the volumes; it does not stop the billing.
