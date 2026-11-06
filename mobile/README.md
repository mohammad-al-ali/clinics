# Clinics Flutter web prototype

Arabic RTL Today, same-day arrival booking, and minimal patient records.
Search patients by name or phone; booking can create a new patient or use the
selected record. The demo has no API connection and resets on page reload.
Use fictional data only.

From this directory with [Flutter SDK](https://docs.flutter.dev/install/archive)
3.47.5 on PATH:

```powershell
flutter pub get
flutter run -d edge
```

Use `chrome` instead of `edge` when Chrome is the configured development browser.
To verify the prototype:

```powershell
flutter analyze
flutter test
flutter build web
```

See [first milestone](../docs/FIRST_MILESTONE.md) for scope and the device test.

The bundled [Noto Sans Arabic](https://github.com/google/fonts/tree/main/ofl/notosansarabic)
font is distributed under its [SIL Open Font License](assets/fonts/OFL.txt).
