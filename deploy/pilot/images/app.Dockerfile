# The Java runtime of the pilot server, with the operating system's security updates applied on top (the published
# image is rebuilt less often than the fixes arrive). Built by build.sh.
FROM eclipse-temurin:21-jre
# pebble is Canonical's service manager that comes with the Ubuntu base; the server is started by java, not by it.
RUN apt-get update && apt-get -y upgrade && rm -rf /var/lib/apt/lists/* /usr/bin/pebble
