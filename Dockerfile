# syntax=docker/dockerfile:1
# One image: the Spring server and the Flutter web client on one origin (docs/HOSTING.md).
# The web client is built beforehand with `flutter build web --release --dart-define=CLINICS_DEMO=false`
# (scripts/Build-Image.ps1 does both steps); it is copied from mobile/build/web-connected.
# The database is not part of the image: set DB_URL, DB_USERNAME and DB_PASSWORD (deploy/image/README.md).
FROM maven:3.9-eclipse-temurin-21 AS server
WORKDIR /src
COPY backend backend
RUN --mount=type=cache,target=/root/.m2 \
    mvn --batch-mode --no-transfer-progress -f backend/pom.xml -DskipTests package \
    && cp backend/target/clinics-backend-*.jar /clinics.jar

FROM eclipse-temurin:21-jre
RUN groupadd --system clinics && useradd --system --gid clinics --home-dir /opt/clinics --shell /usr/sbin/nologin clinics
WORKDIR /opt/clinics
COPY --from=server /clinics.jar clinics.jar
COPY mobile/build/web-connected web
USER clinics
# Behind the host's HTTPS proxy: listen on every address, and keep the session cookie Secure.
ENV SERVER_ADDRESS=0.0.0.0 \
    PORT=8080 \
    SESSION_COOKIE_SECURE=true \
    JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75 -XX:+ExitOnOutOfMemoryError"
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/opt/clinics/clinics.jar", "--spring.web.resources.static-locations=file:/opt/clinics/web/"]
