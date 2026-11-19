# Clinics synthetic-data HTTPS pilot

This package serves Flutter and the Spring API on a single HTTPS origin. Caddy
publishes ports 80 and 443. Spring and MySQL use private container networks.
MySQL and Caddy certificate state each have a persistent Docker volume.

The proposed target is one eligible Linux EC2 instance. Check the account's
current Free plan status, credits, expiry and eligibility for the instance type,
storage, public IP and expected transfer before launch. Use an existing hostname
and keep deployment within the approved credit allowance. This pilot uses fictional
records only.

## Start on the chosen host

On a Linux host with Docker Engine and the Compose plugin, extract the release
into a dedicated directory. Its root should contain `clinics.jar`, `web/`,
`compose.yaml` and `Caddyfile`. Point the pilot hostname at the instance. Allow
inbound TCP 80 and 443 and restrict any SSH access to the operator's IP range.

From the release directory, create `.env` once. Replace the placeholder with the
pilot hostname. Preserve the file alongside the database volume between releases.

```sh
(
  set -euC
  umask 077
  printf 'PILOT_HOST=%s\nDB_PASSWORD=%s\nMYSQL_ROOT_PASSWORD=%s\n' \
    'pilot.example.com' "$(openssl rand -hex 32)" "$(openssl rand -hex 32)" > .env
)
docker compose config --quiet
docker compose up -d --wait --wait-timeout 180
```

Confirm that HTTP redirects to HTTPS and that the Flutter homepage renders. An
anonymous `GET /api/auth/me` should return 401. After registration and sign-in,
confirm that the session cookie uses `Secure` and `HttpOnly`. Book a synthetic
patient, edit the record, refresh the page, then sign out and refresh again.
Use the same checks on an iPhone before sharing the link with the pilot testers.

Use `docker compose down` to stop the containers while retaining the data volumes.
EC2 and its storage still require separate cleanup when the pilot ends. Verify
that the resources and charges have stopped in the AWS console.
