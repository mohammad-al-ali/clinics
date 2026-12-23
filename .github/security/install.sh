#!/usr/bin/env bash
# Downloads one release file on the CI runner and refuses it unless it matches the SHA-256 pinned in the workflow
# and that same hash is in the publisher's own checksum file.
# Usage: install.sh <release download URL> <file> <sha256> <checksum file> <new directory>
set -euo pipefail
base="$1" asset="$2" sha="$3" sums="$4" dir="$5"
mkdir -p "$dir"
for file in "$asset" "$sums"; do
  curl --fail --silent --show-error --location --proto '=https' --retry 2 --max-time 300 --output "$dir/$file" "$base/$file"
done
printf '%s  %s\n' "$sha" "$dir/$asset" | sha256sum --check --strict
grep -qxF "$sha  $asset" "$dir/$sums" || { echo "The pinned hash of $asset is not in $sums." >&2; exit 1; }
