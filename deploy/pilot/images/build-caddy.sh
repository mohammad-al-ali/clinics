#!/usr/bin/env bash
# Compiles the proxy's binary into ./caddy (next to this script). Runs in CI: compiling needs more memory than the
# pilot host has. To move to a newer release change the versions here.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
docker run --rm -v "$here:/out" golang:1.27-alpine sh -euc '
  mkdir /src && cd /src
  printf "%s\n" "package main" "import (" \
    "  caddycmd \"github.com/caddyserver/caddy/v2/cmd\"" \
    "  _ \"github.com/caddyserver/caddy/v2/modules/standard\"" \
    ")" "func main() { caddycmd.Main() }" > main.go
  go mod init clinics/caddy
  go get github.com/caddyserver/caddy/v2@v2.11.9 golang.org/x/net@v0.64.0 github.com/klauspost/compress@v1.20.2
  go mod tidy
  CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o /out/caddy .
'
