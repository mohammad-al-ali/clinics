# Clinics

An incremental dental clinic management product for an initial two-dentist pilot
in Iraq and Syria. Arabic-first and optimized for iPhone use.

## Current state
Backend-first implementation: accounts, doctor isolation, minimal patients, and
arrival bookings. See [backend setup](backend/README.md) and
[verification record](docs/BACKEND_MILESTONE.md). The [Flutter web prototype](mobile/README.md)
has a default in-memory demo and an explicit connected web mode for account,
patient search/edit, and arrival booking using the backend session/CSRF API.
Deployment and AI integration are pending.
The GitLab origin is https://gitlab.com/muhbackend/clinics.git.

Working stack: Flutter web, Java/Spring Boot, MySQL. AWS hosting is selected;
specific services and AI providers remain pending. Native distribution is deferred.

## Start here
- [Agent instructions](AGENTS.md)
- [Product and pilot](docs/PRODUCT.md)
- [Decision register and documentation map](docs/DECISIONS.md)
- [Architecture](docs/ARCHITECTURE.md)
- [First implementation milestone](docs/FIRST_MILESTONE.md)
- [Current backend milestone](docs/BACKEND_MILESTONE.md)

Backend setup/build/test instructions are in backend/README.md. Do not put
patient data or credentials here.
