# MySQL with the operating system's security updates. MySQL Shell is removed: the server does not use it, and it
# brings its own Python packages with known vulnerabilities. MySQL itself is not changed here.
FROM mysql:8.4
RUN microdnf remove -y mysql-shell \
    && microdnf update -y openssl openssl-libs gnutls sqlite-libs shadow-utils \
    && microdnf clean all
