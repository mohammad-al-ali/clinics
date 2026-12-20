#!/usr/bin/env bash
# Creates the backup key pair ONCE on the machine that will keep the private key (never on the pilot host).
# Usage: new-key.sh <output folder>. Writes backup-public.asc, backup-private.asc, passphrase.txt, fingerprint.txt.
# Prints no secret. Called by scripts/Pilot-Backup.ps1 -Action NewKey.
set -euo pipefail
umask 077
out="${1:?output folder}"
if [ -e "$out/backup-private.asc" ]; then
  echo "A backup key already exists in $out. Creating another would make old dumps unreadable." >&2
  exit 1
fi
mkdir -p "$out"
home="$(mktemp -d)"
trap 'rm -rf "$home"' EXIT
chmod 700 "$home"

passphrase="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)"
[ "${#passphrase}" -ge 20 ] || { echo "could not draw a passphrase" >&2; exit 1; }
cat > "$home/params" <<EOF
Key-Type: eddsa
Key-Curve: ed25519
Subkey-Type: ecdh
Subkey-Curve: cv25519
Name-Real: Clinics pilot backup
Expire-Date: 0
Passphrase: $passphrase
%commit
EOF
gpg --homedir "$home" --batch --gen-key "$home/params" > /dev/null 2>&1
fingerprint="$(gpg --homedir "$home" --with-colons --list-keys 2> /dev/null | awk -F: '/^fpr:/ { print $10; exit }')"
[ -n "$fingerprint" ] || { echo "no key was created" >&2; exit 1; }
gpg --homedir "$home" --armor --export "$fingerprint" > "$out/backup-public.asc" 2> /dev/null
printf '%s' "$passphrase" > "$home/pp"
gpg --homedir "$home" --batch --pinentry-mode loopback --passphrase-file "$home/pp" --armor --export-secret-keys "$fingerprint" > "$out/backup-private.asc" 2> /dev/null
printf '%s' "$passphrase" > "$out/passphrase.txt"
printf '%s' "$fingerprint" > "$out/fingerprint.txt"
gpgconf --homedir "$home" --kill gpg-agent > /dev/null 2>&1 || true
grep -q 'BEGIN PGP PRIVATE KEY BLOCK' "$out/backup-private.asc" && grep -q 'BEGIN PGP PUBLIC KEY BLOCK' "$out/backup-public.asc"
echo "The backup key was created. Nothing secret was shown. Fingerprint (public): $fingerprint"
