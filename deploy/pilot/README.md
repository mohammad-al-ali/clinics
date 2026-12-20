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
docker compose up -d --wait --wait-timeout 300
```

`.env` is made once and kept next to the database volume between releases (extracting a new release does not
touch it). Never print it or the output of `docker compose config` without `--quiet`; both contain secrets.

`CLINICS_REGISTRATION_ENABLED=true` lets anyone who reaches the address create a clinic (D81), which the pilot
needs to be tested. Set it to `false` in `.env` and run `docker compose up -d` when you are not testing.
To create the first administrator, add `CLINICS_ADMIN_USERNAME` and `CLINICS_ADMIN_PASSWORD` once, restart,
and remove the password from `.env`.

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
