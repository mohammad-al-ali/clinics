#!/usr/bin/env bash
# Restore drill (ROADMAP 1.6): proves a dump can be read and loaded, and measures how long it takes.
#
# It restores the newest dump (or the file given as the first argument) into a SCRATCH database next to the live
# one, counts the rows of every table in both, prints the timings, and drops the scratch database. It never writes
# to the live database and prints no row content.
#
# The private key is not kept on this host. Feed it on standard input from the machine that holds it
# (scripts/Pilot-Backup.ps1 -Action Drill does this): line 1 is the key's passphrase, the rest is the armored
# private key. Both go to a RAM disk (/dev/shm) that is wiped at exit.
set -euo pipefail
umask 077

ROOT="${CLINICS_HOME:-$HOME/clinics}"
OUT="$ROOT/backup/dumps"
LIVE=clinics
SCRATCH=clinics_restore_drill
[ "$LIVE" != "$SCRATCH" ] || exit 1

dump="${1:-$(ls -1t "$OUT"/clinics-*.sql.gz.gpg 2>/dev/null | head -n 1)}"
[ -n "$dump" ] && [ -f "$dump" ] || { echo "drill: no dump found in $OUT" >&2; exit 1; }

IFS= read -r passphrase
passphrase="${passphrase%$'\r'}"   # a Windows pipe adds a carriage return
work="$(mktemp -d /dev/shm/restore-drill.XXXXXX)"
export GNUPGHOME="$work/gnupg"
mkdir -m 700 "$GNUPGHOME"

# Run SQL from standard input as root inside the database container, against the database named in $1 (or none).
msql() { (cd "$ROOT" && docker compose exec -T db sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" -N -B $0' "${1:---}" 2> /dev/null); }
drop_scratch() { echo "DROP DATABASE IF EXISTS $SCRATCH" | msql || true; }
cleanup() { rm -rf "$work"; drop_scratch; }
trap cleanup EXIT

tr -d '\r' > "$work/key.asc"
printf '%s' "$passphrase" > "$work/pp"
gpg --batch --pinentry-mode loopback --passphrase-file "$work/pp" --import "$work/key.asc" > /dev/null 2>&1 \
  || { echo "drill: the private key or its passphrase was not accepted" >&2; exit 1; }
unset passphrase

now() { date +%s.%N; }
elapsed() { awk -v a="$1" -v b="$2" 'BEGIN { printf "%.1f", b - a }'; }

drop_scratch
echo "CREATE DATABASE $SCRATCH CHARACTER SET utf8mb4" | msql

t0="$(now)"
gpg --batch --pinentry-mode loopback --passphrase-file "$work/pp" --decrypt "$dump" 2> /dev/null | gunzip \
  | (cd "$ROOT" && docker compose exec -T db sh -c 'exec mysql -uroot -p"$MYSQL_ROOT_PASSWORD" "$0"' "$SCRATCH" 2> /dev/null)
t1="$(now)"

# Exact row counts, one line per table: "table count".
counts() {
  local schema="$1" tables sql=""
  tables="$(echo "SELECT table_name FROM information_schema.tables WHERE table_schema='$schema' AND table_type='BASE TABLE' ORDER BY table_name" | msql)"
  while IFS= read -r t; do
    [ -n "$t" ] || continue
    sql+="SELECT '$t', COUNT(*) FROM \`$schema\`.\`$t\`;"$'\n'
  done <<< "$tables"
  printf '%s' "$sql" | msql
}
counts "$SCRATCH" > "$work/restored.txt"
t2="$(now)"
counts "$LIVE" > "$work/live.txt"

tables="$(wc -l < "$work/restored.txt")"
rows="$(awk '{ s += $2 } END { print s + 0 }' "$work/restored.txt")"
different="$(diff <(sort "$work/restored.txt") <(sort "$work/live.txt") | grep -c '^<' || true)"
migrations="$(grep -E '^flyway_schema_history[[:space:]]' "$work/restored.txt" | awk '{ print $2 }')"

echo "drill: dump=$(basename "$dump") bytes=$(stat -c %s "$dump")"
echo "drill: restored tables=$tables rows=$rows flyway_history_rows=${migrations:-0}"
echo "drill: tables whose count differs from the live database=$different (writes since the dump explain a difference)"
echo "drill: decrypt+load seconds=$(elapsed "$t0" "$t1") count seconds=$(elapsed "$t1" "$t2") total seconds=$(elapsed "$t0" "$t2")"
[ "$tables" -gt 0 ] || { echo "drill: FAILED, nothing was restored" >&2; exit 1; }
echo "drill: ok, scratch database dropped"
