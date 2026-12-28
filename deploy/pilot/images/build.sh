#!/usr/bin/env bash
# Builds the three images that compose.yaml runs, from the newest base images. Needs ./caddy (build-caddy.sh).
# --no-cache: a cached layer would keep yesterday's packages.
set -euo pipefail
cd "$(dirname "$0")"
[ -f caddy ] || { echo "The caddy binary is missing (build-caddy.sh)." >&2; exit 1; }
for name in proxy app db; do
  docker build --pull --no-cache --quiet -f "$name.Dockerfile" -t "clinics-$name:pilot" .
done
