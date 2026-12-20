#!/usr/bin/env bash
# Encrypted dump of the pilot database (ROADMAP 1.6, D82/D89). Runs on the pilot host from cron as the deploy user.
#
# - The dump is compressed and encrypted with a PUBLIC key (gpg). The matching private key is never on this host,
#   so a copy of a dump taken from the disk, a snapshot or the off-site store cannot be read without it.
# - It keeps the newest KEEP_DAILY dumps plus the newest dump of each of the last KEEP_WEEKLY older weeks.
# - It prints sizes and names only: no row, no password, no key.
# - It does not make the dump safe from losing the host: copy the files off the instance (see README, "Backups").
#
# One-time setup is in deploy/pilot/README.md. Exit codes: 0 ok, 1 failure, 2 not enough free disk, 3 not set up.
set -euo pipefail
umask 077

ROOT="${CLINICS_HOME:-$HOME/clinics}"
DIR="$ROOT/backup"
OUT="$DIR/dumps"
KEYRING="$DIR/gnupg"
KEEP_DAILY="${KEEP_DAILY:-7}"
KEEP_WEEKLY="${KEEP_WEEKLY:-4}"
MIN_FREE_MB="${MIN_FREE_MB:-100}"

[ -s "$DIR/recipient.txt" ] && [ -d "$KEYRING" ] || { echo "backup: not set up (no recipient.txt or keyring under $DIR)" >&2; exit 3; }
mkdir -p "$OUT"
chmod 700 "$DIR" "$OUT" "$KEYRING"

free_mb="$(df -Pm "$OUT" | awk 'NR==2 {print $4}')"
if [ "$free_mb" -lt "$MIN_FREE_MB" ]; then
  echo "backup: only ${free_mb} MB free on the disk, at least ${MIN_FREE_MB} MB are needed" >&2
  exit 2
fi

recipient="$(tr -d ' \r\n' < "$DIR/recipient.txt")"
stamp="$(date -u +%Y%m%dT%H%M%SZ)"
partial="$OUT/.clinics-$stamp.partial"
final="$OUT/clinics-$stamp.sql.gz.gpg"
errors="$DIR/last-dump.err"
started="$(date +%s)"

cleanup() { rm -f "$partial"; }
trap cleanup EXIT

cd "$ROOT"
# The password is read inside the database container from its own environment, never from the host command line.
if ! docker compose exec -T db sh -c 'exec mysqldump -uroot -p"$MYSQL_ROOT_PASSWORD" --single-transaction --quick --routines --triggers --events --no-tablespaces --set-gtid-purged=OFF clinics' 2> "$errors" \
    | gzip -9 \
    | gpg --homedir "$KEYRING" --batch --yes --trust-model always --encrypt --recipient "$recipient" --output "$partial" 2>> "$errors"; then
  echo "backup: the dump failed; first lines of the error file (no data in it):" >&2
  head -n 5 "$errors" >&2
  exit 1
fi

# An empty or truncated file must never replace a good one.
size="$(stat -c %s "$partial")"
# list-packets exits non-zero here because the private key is (on purpose) not on this host, so read its text. It is
# captured first: `grep -q` closing the pipe early would kill gpg with SIGPIPE, which pipefail reports as a failure.
packets="$(gpg --homedir "$KEYRING" --batch --list-packets "$partial" 2>&1 || true)"
if [ "$size" -lt 300 ] || ! grep -q 'pubkey enc packet' <<< "$packets"; then
  echo "backup: the result is not a valid encrypted file (${size} bytes)" >&2
  exit 1
fi
mv -f "$partial" "$final"
trap - EXIT
hash="$(sha256sum "$final" | cut -d' ' -f1)"
printf '%s  %s\n' "$hash" "$(basename "$final")" >> "$DIR/checksums.txt"
elapsed=$(( $(date +%s) - started ))
{
  echo "last_backup_utc=$stamp"
  echo "file=$(basename "$final")"
  echo "bytes=$size"
  echo "sha256=$hash"
  echo "seconds=$elapsed"
} > "$DIR/last-backup.txt"

# Retention: newest KEEP_DAILY, then the newest dump of each of the KEEP_WEEKLY newest older ISO weeks.
mapfile -t files < <(ls -1 "$OUT"/clinics-*.sql.gz.gpg 2>/dev/null | sort -r)
declare -A seen_week=()
weeks_kept=0
index=0
removed=0
for f in "${files[@]}"; do
  index=$((index + 1))
  [ "$index" -le "$KEEP_DAILY" ] && continue
  name="$(basename "$f")"
  day="${name#clinics-}"; day="${day:0:8}"
  week="$(date -u -d "${day:0:4}-${day:4:2}-${day:6:2}" +%G-%V)"
  if [ -z "${seen_week[$week]:-}" ] && [ "$weeks_kept" -lt "$KEEP_WEEKLY" ]; then
    seen_week[$week]=1
    weeks_kept=$((weeks_kept + 1))
    continue
  fi
  rm -f "$f"
  removed=$((removed + 1))
done

echo "backup: ok file=$(basename "$final") bytes=$size seconds=$elapsed removed_old=$removed kept=$(ls -1 "$OUT"/clinics-*.sql.gz.gpg | wc -l)"
