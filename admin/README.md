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
