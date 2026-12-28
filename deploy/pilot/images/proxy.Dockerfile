# Caddy with the operating system's security updates, and the binary that build-caddy.sh compiled with a current Go
# and patched libraries. curl is removed: the proxy does not use it.
FROM caddy:2
RUN apk upgrade --no-cache && { apk del --no-cache curl || true; }
COPY caddy /usr/bin/caddy
RUN chmod 755 /usr/bin/caddy && setcap cap_net_bind_service=+ep /usr/bin/caddy && caddy version
