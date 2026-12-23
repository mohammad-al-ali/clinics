#!/usr/bin/env bash
# Alerts for the pilot host (deploy/pilot/README.md, "Alerts"): a dead man's switch on Healthchecks.io. Runs from
# cron as the deploy user; scripts/Pilot-Alerts.ps1 installs it.
#
#   alive    asks https://PILOT_HOST/api/health the way a user does, then pings the server check (success or /fail)
#   backup   runs backup.sh, pings the backup check (success or /fail) and exits with backup.sh's code
#   test     sends one /fail to the server check, waits, then does "alive"
#
# The two ping addresses are in backup/ping-urls (mode 600): ALIVE_URL=... and BACKUP_URL=... Without that file the
# work is done and nothing is pinged. A ping is a plain GET: no body, no data. The addresses are never printed.
# A ping that fails never changes the result of a check or a backup; it prints "ping NOT accepted".
set -uo pipefail
umask 077

ROOT="${CLINICS_HOME:-$HOME/clinics}"
DIR="$ROOT/backup"
URLS="$DIR/ping-urls"
URL_SHAPE='^https://hc-ping\.com/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
RETRY_SECONDS="${ALERTS_RETRY_SECONDS:-20}"
TEST_SECONDS="${ALERTS_TEST_SECONDS:-30}"

say() { echo "alerts: $(date -u +%Y-%m-%dT%H:%M:%SZ) $*"; }
verbose() { [ -z "${ALERTS_VERBOSE:-}" ] || say "$*"; }

# ping_check KEY SUFFIX LABEL. Returns 1 only when there is an address and the ping was not accepted.
ping_check() {
  local url reply code
  [ -f "$URLS" ] || return 0
  url="$(sed -n "s/^$1=//p" "$URLS" | tr -d '\r')"
  [ -n "$url" ] || return 0
  if ! [[ "$url" =~ $URL_SHAPE ]]; then
    say "$3 check: ping NOT accepted, the stored address has the wrong shape (run Setup again)"
    return 1
  fi
  # The address reaches curl on standard input (printf is a shell builtin), so it is not in the process list.
  reply="$(printf 'url = "%s%s"\n' "$url" "$2" \
    | curl -q -fsS --connect-timeout 10 --max-time 20 --retry 3 --retry-delay 5 --retry-connrefused -K - 2> /dev/null)"
  code=$?
  # An unknown or rate-limited check can answer 200 with a note instead of a plain OK.
  if [ "$code" -ne 0 ] || [[ "$reply" == *"not found"* ]] || [[ "$reply" == *"rate limit"* ]]; then
    say "$3 check: ping NOT accepted (curl exit $code)"
    return 1
  fi
  verbose "$3 check: ${2:-success} ping sent"
}

# Three tries, so a restart of a few seconds (a deployment) does not send an alert.
server_ok() {
  local host="${PILOT_HOST:-}" code="" try
  if [ -z "$host" ] && [ -f "$ROOT/.env" ]; then
    host="$(sed -n 's/^PILOT_HOST=//p' "$ROOT/.env" | head -n 1)"
  fi
  host="$(printf '%s' "$host" | tr -d "\r\"' ")"
  if [ -z "$host" ]; then
    say "server check failed: no PILOT_HOST in $ROOT/.env"
    return 1
  fi
  for try in 1 2 3; do
    code="$(curl -q -s -o /dev/null -w '%{http_code}' --connect-timeout 5 --max-time 10 "https://$host/api/health" 2> /dev/null)"
    if [ "$code" = 200 ]; then
      verbose "server check: health 200"
      return 0
    fi
    [ "$try" -eq 3 ] || sleep "$RETRY_SECONDS"
  done
  say "server check failed: https://$host/api/health answered ${code:-nothing} (000 means no connection)"
  return 1
}

alive() {
  if server_ok; then
    ping_check ALIVE_URL "" server
    return 0
  fi
  ping_check ALIVE_URL /fail server
  return 1
}

backup() {
  local result
  # docker compose exec inside backup.sh reads standard input; give it nothing.
  /bin/bash "$DIR/backup.sh" < /dev/null
  result=$?
  ALERTS_VERBOSE=1
  if [ "$result" -eq 0 ]; then
    ping_check BACKUP_URL "" backup
  else
    ping_check BACKUP_URL /fail backup
  fi
  return "$result"
}

send_test() {
  if [ ! -s "$URLS" ]; then
    say "no ping addresses are stored; run Setup first"
    return 1
  fi
  ALERTS_VERBOSE=1
  ping_check ALIVE_URL /fail server || return 1
  say "failure sent to the server check: an e-mail should arrive. Recovery in $TEST_SECONDS seconds."
  sleep "$TEST_SECONDS"
  alive
}

case "${1:-}" in
  alive) alive ;;
  backup) backup ;;
  test) send_test ;;
  *) echo "usage: alerts.sh alive|backup|test" >&2; exit 64 ;;
esac
