# Clinics administration app

The owner's Android app (D79, D81): sign in with a password and an authenticator code, then see the clinics,
activate or stop them, issue activation codes, define plans, set the trial length and the support number, and
read the revenue. It talks only to `/admin/api` (see `backend/openapi.yaml`).

- It holds no secret. The session token stays in memory: closing the app signs out.
- It is not on the public download page; the owner installs the APK from a private link.
- Texts are in `lib/l10n/app_ar.arb` (`flutter gen-l10n`).

```
flutter test
flutter build apk --release --obfuscate --split-debug-info=build/symbols --dart-define=CLINICS_API_BASE=https://<server>
```

The server needs `CLINICS_SECRET_KEY`, `CLINICS_ADMIN_USERNAME`, and `CLINICS_ADMIN_PASSWORD` (backend/README).

## Reviewing the screens without a server

A build made with `--dart-define=ADMIN_DEMO=true` talks to an in-memory stand-in with invented clinics
(`lib/demo.dart`): any name and password, code 123456. A normal build has no way to switch this on.

```
flutter build web --release --no-web-resources-cdn --dart-define=ADMIN_DEMO=true --output=build/web-demo
python -m http.server 8772 --bind 127.0.0.1 --directory build/web-demo
```

The web platform exists only for this review; the product is the Android app.
